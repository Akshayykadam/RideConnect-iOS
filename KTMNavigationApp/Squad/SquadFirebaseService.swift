import Foundation
import Combine
import os.log

// MARK: - Thread-Safe Firebase Auth Session Actor

actor FirebaseAuthSession {
    private let apiKey: String
    private var cachedIdToken: String?
    private var cachedRefreshToken: String?
    private var tokenExpiry: Date?
    private var authenticatedUid: String?
    private let logger = Logger(subsystem: "com.ktmnav.ios", category: "FirebaseAuthSession")
    
    init(apiKey: String) {
        self.apiKey = apiKey
        let defaults = UserDefaults.standard
        self.cachedRefreshToken = defaults.string(forKey: "firebase_auth_refresh_token")
        self.authenticatedUid = defaults.string(forKey: "firebase_auth_uid")
    }
    
    func getCachedUid() -> String? {
        authenticatedUid
    }
    
    func ensureAuthToken() async throws -> (token: String, uid: String) {
        if let token = cachedIdToken, let uid = authenticatedUid, let expiry = tokenExpiry, expiry > Date().addingTimeInterval(120) {
            return (token, uid)
        }
        
        // 1. Try Refresh Token Exchange if available
        if let refreshToken = cachedRefreshToken, !refreshToken.isEmpty {
            do {
                return try await refreshIdToken(refreshToken: refreshToken)
            } catch {
                logger.warning("[SQUAD-AUTH] Refresh token failed, falling back to anonymous sign-in: \(error.localizedDescription)")
            }
        }
        
        // 2. Perform Anonymous Sign In
        return try await signInAnonymously()
    }
    
    private func signInAnonymously() async throws -> (token: String, uid: String) {
        guard let url = URL(string: "https://identitytoolkit.googleapis.com/v1/accounts:signUp?key=\(apiKey)") else {
            throw URLError(.badURL)
        }
        
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let payload: [String: Any] = ["returnSecureToken": true]
        request.httpBody = try JSONSerialization.data(withJSONObject: payload)
        
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse, (200...299).contains(httpResponse.statusCode) else {
            logger.error("[SQUAD-AUTH] Anonymous sign-in failed with response: \(String(data: data, encoding: .utf8) ?? "")")
            throw URLError(.userAuthenticationRequired)
        }
        
        guard let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let idToken = json["idToken"] as? String,
              let refreshToken = json["refreshToken"] as? String,
              let localId = json["localId"] as? String else {
            throw URLError(.cannotParseResponse)
        }
        
        let expiresIn = Double(json["expiresIn"] as? String ?? "3600") ?? 3600
        
        self.cachedIdToken = idToken
        self.cachedRefreshToken = refreshToken
        self.authenticatedUid = localId
        self.tokenExpiry = Date().addingTimeInterval(expiresIn)
        
        let defaults = UserDefaults.standard
        defaults.set(refreshToken, forKey: "firebase_auth_refresh_token")
        defaults.set(localId, forKey: "firebase_auth_uid")
        
        logger.info("[SQUAD-AUTH] Successfully signed in anonymously as UID: \(localId)")
        return (idToken, localId)
    }
    
    private func refreshIdToken(refreshToken: String) async throws -> (token: String, uid: String) {
        guard let url = URL(string: "https://securetoken.googleapis.com/v1/token?key=\(apiKey)") else {
            throw URLError(.badURL)
        }
        
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        let bodyString = "grant_type=refresh_token&refresh_token=\(refreshToken)"
        request.httpBody = bodyString.data(using: .utf8)
        
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse, (200...299).contains(httpResponse.statusCode) else {
            throw URLError(.userAuthenticationRequired)
        }
        
        guard let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let idToken = json["id_token"] as? String ?? json["idToken"] as? String,
              let newRefreshToken = json["refresh_token"] as? String ?? json["refreshToken"] as? String else {
            throw URLError(.cannotParseResponse)
        }
        
        let expiresIn = Double(json["expires_in"] as? String ?? json["expiresIn"] as? String ?? "3600") ?? 3600
        let userId = json["user_id"] as? String ?? json["userId"] as? String ?? self.authenticatedUid ?? ""
        
        self.cachedIdToken = idToken
        self.cachedRefreshToken = newRefreshToken
        self.authenticatedUid = userId
        self.tokenExpiry = Date().addingTimeInterval(expiresIn)
        
        UserDefaults.standard.set(newRefreshToken, forKey: "firebase_auth_refresh_token")
        UserDefaults.standard.set(userId, forKey: "firebase_auth_uid")
        
        logger.info("[SQUAD-AUTH] Successfully refreshed Firebase ID Token")
        return (idToken, userId)
    }
}

// MARK: - Squad Firebase Realtime Service

public final class SquadFirebaseService: NSObject, @unchecked Sendable {
    public static let shared = SquadFirebaseService()
    
    private let baseURL: String
    private let authSession: FirebaseAuthSession
    private let logger = Logger(subsystem: "com.ktmnav.ios", category: "SquadFirebaseService")
    
    private var eventStreamTask: URLSessionDataTask?
    private var streamSession: URLSession?
    private var streamBuffer = ""
    private var activeSquadCode: String?
    
    public var onSquadDataUpdated: ((SquadInfo?) -> Void)?
    public var onStreamError: ((Error) -> Void)?
    public var onUserIdAuthenticated: ((String) -> Void)?
    
    private var isStreaming = false
    private var reconnectAttempts = 0
    private let maxReconnectAttempts = 5
    
    private override init() {
        let dbUrl: String
        let apiKey: String
        
        if let path = Bundle.main.path(forResource: "GoogleService-Info", ofType: "plist"),
           let dict = NSDictionary(contentsOfFile: path) as? [String: Any] {
            
            let plistDbUrl = dict["DATABASE_URL"] as? String ?? ""
            dbUrl = !plistDbUrl.isEmpty ? plistDbUrl.trimmingCharacters(in: CharacterSet(charactersIn: "/")) : "https://rideconnect-for-ktm-default-rtdb.asia-southeast1.firebasedatabase.app"
            apiKey = dict["API_KEY"] as? String ?? "AIzaSyBJmI0am72tQMUGmTGKesomLv9VutLB-Ws"
        } else {
            dbUrl = "https://rideconnect-for-ktm-default-rtdb.asia-southeast1.firebasedatabase.app"
            apiKey = "AIzaSyBJmI0am72tQMUGmTGKesomLv9VutLB-Ws"
        }
        
        self.baseURL = dbUrl
        self.authSession = FirebaseAuthSession(apiKey: apiKey)
        super.init()
    }
    
    // MARK: - Auth Helpers
    
    public func ensureAuthToken() async throws -> String {
        let (token, uid) = try await authSession.ensureAuthToken()
        DispatchQueue.main.async { [weak self] in
            self?.onUserIdAuthenticated?(uid)
        }
        return token
    }
    
    private func buildUrl(path: String) async throws -> URL {
        let token = try await ensureAuthToken()
        let urlString = "\(baseURL)/\(path).json?auth=\(token)"
        guard let url = URL(string: urlString) else {
            throw URLError(.badURL)
        }
        return url
    }
    
    // MARK: - Squad Realtime Streaming (SSE)
    
    public func startListening(to squadCode: String) {
        stopListening()
        activeSquadCode = squadCode
        isStreaming = true
        reconnectAttempts = 0
        
        Task {
            await connectEventSource(for: squadCode)
        }
    }
    
    public func stopListening() {
        isStreaming = false
        activeSquadCode = nil
        eventStreamTask?.cancel()
        eventStreamTask = nil
        streamSession?.invalidateAndCancel()
        streamSession = nil
        streamBuffer = ""
    }
    
    private func connectEventSource(for squadCode: String) async {
        do {
            let url = try await buildUrl(path: "squads/\(squadCode)")
            
            var request = URLRequest(url: url)
            request.setValue("text/event-stream", forHTTPHeaderField: "Accept")
            request.setValue("no-cache", forHTTPHeaderField: "Cache-Control")
            request.timeoutInterval = 3600 // Keep alive
            
            let config = URLSessionConfiguration.default
            config.timeoutIntervalForRequest = 60
            config.timeoutIntervalForResource = 3600
            
            let session = URLSession(configuration: config, delegate: self, delegateQueue: nil)
            self.streamSession = session
            
            let task = session.dataTask(with: request)
            self.eventStreamTask = task
            task.resume()
            logger.info("[SQUAD-FIREBASE] Connected live stream to squad: \(squadCode)")
        } catch {
            logger.error("[SQUAD-FIREBASE] Failed to initiate SSE stream: \(error.localizedDescription)")
        }
    }
    
    // MARK: - REST API Operations
    
    public func fetchSquad(code: String) async throws -> SquadInfo? {
        let url = try await buildUrl(path: "squads/\(code)")
        
        let (data, response) = try await URLSession.shared.data(from: url)
        guard let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode == 200 else {
            return nil
        }
        
        if data.isEmpty || String(data: data, encoding: .utf8) == "null" {
            return nil
        }
        
        return parseSquadJson(data: data, code: code)
    }
    
    public func saveSquad(code: String, data: [String: Any]) async throws {
        let url = try await buildUrl(path: "squads/\(code)")
        
        var request = URLRequest(url: url)
        request.httpMethod = "PUT"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: data)
        
        let (respData, response) = try await URLSession.shared.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse, (200...299).contains(httpResponse.statusCode) else {
            logger.error("[SQUAD-FIREBASE] saveSquad failed: \(String(data: respData, encoding: .utf8) ?? "")")
            throw URLError(.badServerResponse)
        }
    }
    
    public func updateMember(code: String, userId: String, member: SquadMember) async throws {
        let url = try await buildUrl(path: "squads/\(code)/members/\(userId)")
        
        var request = URLRequest(url: url)
        request.httpMethod = "PUT"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(member)
        
        let (respData, response) = try await URLSession.shared.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse, (200...299).contains(httpResponse.statusCode) else {
            logger.error("[SQUAD-FIREBASE] updateMember failed: \(String(data: respData, encoding: .utf8) ?? "")")
            throw URLError(.badServerResponse)
        }
    }
    
    public func patchMemberFields(code: String, userId: String, fields: [String: Any]) async throws {
        let url = try await buildUrl(path: "squads/\(code)/members/\(userId)")
        
        var request = URLRequest(url: url)
        request.httpMethod = "PATCH"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: fields)
        
        let (respData, response) = try await URLSession.shared.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse, (200...299).contains(httpResponse.statusCode) else {
            logger.error("[SQUAD-FIREBASE] patchMemberFields failed: \(String(data: respData, encoding: .utf8) ?? "")")
            throw URLError(.badServerResponse)
        }
    }
    
    public func removeMember(code: String, userId: String) async throws {
        let url = try await buildUrl(path: "squads/\(code)/members/\(userId)")
        
        var request = URLRequest(url: url)
        request.httpMethod = "DELETE"
        
        let (respData, response) = try await URLSession.shared.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse, (200...299).contains(httpResponse.statusCode) else {
            logger.error("[SQUAD-FIREBASE] removeMember failed: \(String(data: respData, encoding: .utf8) ?? "")")
            throw URLError(.badServerResponse)
        }
    }
    
    public func pushAlert(code: String, alert: SquadAlert) async throws {
        let url = try await buildUrl(path: "squads/\(code)/alerts")
        
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(alert)
        
        let (respData, response) = try await URLSession.shared.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse, (200...299).contains(httpResponse.statusCode) else {
            logger.error("[SQUAD-FIREBASE] pushAlert failed: \(String(data: respData, encoding: .utf8) ?? "")")
            throw URLError(.badServerResponse)
        }
    }
    
    public func setDestination(code: String, destination: SquadDestination) async throws {
        let url = try await buildUrl(path: "squads/\(code)/destination")
        
        var request = URLRequest(url: url)
        request.httpMethod = "PUT"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(destination)
        
        let (respData, response) = try await URLSession.shared.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse, (200...299).contains(httpResponse.statusCode) else {
            logger.error("[SQUAD-FIREBASE] setDestination failed: \(String(data: respData, encoding: .utf8) ?? "")")
            throw URLError(.badServerResponse)
        }
    }
    
    public func setSquadStatus(code: String, status: SquadStatus) async throws {
        let url = try await buildUrl(path: "squads/\(code)/status")
        
        var request = URLRequest(url: url)
        request.httpMethod = "PUT"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = "\"\(status.rawValue)\"".data(using: .utf8)
        
        let (respData, response) = try await URLSession.shared.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse, (200...299).contains(httpResponse.statusCode) else {
            logger.error("[SQUAD-FIREBASE] setSquadStatus failed: \(String(data: respData, encoding: .utf8) ?? "")")
            throw URLError(.badServerResponse)
        }
    }
    
    public func setSweeper(code: String, memberId: String) async throws {
        let url = try await buildUrl(path: "squads/\(code)")
        
        var request = URLRequest(url: url)
        request.httpMethod = "PATCH"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let patchData: [String: Any] = [
            "sweeperId": memberId,
            "members/\(memberId)/role": SquadRole.sweeper.rawValue
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: patchData)
        
        let (respData, response) = try await URLSession.shared.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse, (200...299).contains(httpResponse.statusCode) else {
            logger.error("[SQUAD-FIREBASE] setSweeper failed: \(String(data: respData, encoding: .utf8) ?? "")")
            throw URLError(.badServerResponse)
        }
    }
    
    public func transferLeadership(code: String, oldLeaderId: String, newLeaderId: String) async throws {
        let url = try await buildUrl(path: "squads/\(code)")
        var request = URLRequest(url: url)
        request.httpMethod = "PATCH"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let patchData: [String: Any] = [
            "leaderId": newLeaderId,
            "members/\(oldLeaderId)/role": SquadRole.rider.rawValue,
            "members/\(newLeaderId)/role": SquadRole.leader.rawValue
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: patchData)
        
        let (respData, response) = try await URLSession.shared.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse, (200...299).contains(httpResponse.statusCode) else {
            logger.error("[SQUAD-FIREBASE] transferLeadership failed: \(String(data: respData, encoding: .utf8) ?? "")")
            throw URLError(.badServerResponse)
        }
    }
    
    public func clearDestination(code: String) async throws {
        let url = try await buildUrl(path: "squads/\(code)/destination")
        var request = URLRequest(url: url)
        request.httpMethod = "DELETE"
        _ = try await URLSession.shared.data(for: request)
    }
    
    // MARK: - JSON Parsing
    
    public func parseSquadJson(data: Data, code: String) -> SquadInfo? {
        guard let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            return nil
        }
        return parseSquadDictionary(json: json, code: code)
    }
    
    public func parseSquadDictionary(json: [String: Any], code: String) -> SquadInfo {
        let name = json["name"] as? String ?? "KTM Squad"
        let leaderId = json["leaderId"] as? String ?? ""
        let sweeperId = json["sweeperId"] as? String
        let statusStr = json["status"] as? String ?? SquadStatus.active.rawValue
        let status = SquadStatus(rawValue: statusStr) ?? .active
        let createdAt = (json["createdAt"] as? NSNumber)?.int64Value ?? 0
        
        var destination: SquadDestination? = nil
        if let destDict = json["destination"] as? [String: Any] {
            let lat = (destDict["latitude"] as? NSNumber)?.doubleValue ?? (destDict["lat"] as? NSNumber)?.doubleValue ?? 0.0
            let lng = (destDict["longitude"] as? NSNumber)?.doubleValue ?? (destDict["lng"] as? NSNumber)?.doubleValue ?? 0.0
            let destName = destDict["name"] as? String ?? ""
            if lat != 0.0 || lng != 0.0 {
                destination = SquadDestination(latitude: lat, longitude: lng, name: destName)
            }
        }
        
        var members: [SquadMember] = []
        if let membersDict = json["members"] as? [String: [String: Any]] {
            for (mId, mDict) in membersDict {
                let member = SquadMember(
                    id: mDict["id"] as? String ?? mId,
                    name: mDict["name"] as? String ?? "Rider",
                    bikeModel: mDict["bikeModel"] as? String ?? "KTM",
                    color: mDict["color"] as? String ?? "#FF6600",
                    role: mDict["role"] as? String ?? SquadRole.rider.rawValue,
                    lat: (mDict["lat"] as? NSNumber)?.doubleValue ?? (mDict["latitude"] as? NSNumber)?.doubleValue ?? 0.0,
                    lng: (mDict["lng"] as? NSNumber)?.doubleValue ?? (mDict["longitude"] as? NSNumber)?.doubleValue ?? 0.0,
                    speed: (mDict["speed"] as? NSNumber)?.floatValue ?? 0.0,
                    heading: (mDict["heading"] as? NSNumber)?.floatValue ?? 0.0,
                    altitude: (mDict["altitude"] as? NSNumber)?.doubleValue ?? 0.0,
                    gear: (mDict["gear"] as? NSNumber)?.intValue ?? -1,
                    rpm: (mDict["rpm"] as? NSNumber)?.intValue ?? 0,
                    status: mDict["status"] as? String ?? RiderStatus.riding.rawValue,
                    batteryLevel: (mDict["batteryLevel"] as? NSNumber)?.intValue ?? 100,
                    lastUpdate: (mDict["lastUpdate"] as? NSNumber)?.int64Value ?? 0,
                    joinedAt: (mDict["joinedAt"] as? NSNumber)?.int64Value ?? 0
                )
                members.append(member)
            }
        }
        
        var alerts: [SquadAlert] = []
        if let alertsDict = json["alerts"] as? [String: [String: Any]] {
            for (aId, aDict) in alertsDict {
                let alert = SquadAlert(
                    id: aDict["id"] as? String ?? aId,
                    type: aDict["type"] as? String ?? SquadAlertType.regroup.rawValue,
                    message: aDict["message"] as? String ?? "",
                    senderId: aDict["senderId"] as? String ?? "",
                    senderName: aDict["senderName"] as? String ?? "",
                    timestamp: (aDict["timestamp"] as? NSNumber)?.int64Value ?? 0
                )
                alerts.append(alert)
            }
        }
        
        return SquadInfo(
            code: code,
            name: name,
            leaderId: leaderId,
            sweeperId: sweeperId,
            status: status,
            createdAt: createdAt,
            destination: destination,
            members: members,
            alerts: alerts.sorted { $0.timestamp > $1.timestamp }
        )
    }
}

// MARK: - URLSessionDataDelegate for SSE Streaming

extension SquadFirebaseService: URLSessionDataDelegate {
    public func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        guard let text = String(data: data, encoding: .utf8) else { return }
        streamBuffer.append(text)
        
        // Parse SSE chunks (separated by double newline "\n\n")
        while let delimiterRange = streamBuffer.range(of: "\n\n") {
            let messageBlock = String(streamBuffer[..<delimiterRange.lowerBound])
            streamBuffer.removeSubrange(..<delimiterRange.upperBound)
            processSSEBlock(messageBlock)
        }
    }
    
    private func processSSEBlock(_ block: String) {
        let lines = block.components(separatedBy: .newlines)
        var eventType = ""
        var eventData = ""
        
        for line in lines {
            if line.hasPrefix("event: ") {
                eventType = String(line.dropFirst(7)).trimmingCharacters(in: .whitespaces)
            } else if line.hasPrefix("data: ") {
                eventData = String(line.dropFirst(6))
            }
        }
        
        guard !eventData.isEmpty, let code = activeSquadCode else { return }
        
        if eventType == "put" || eventType == "patch" || eventType.isEmpty {
            if let jsonData = eventData.data(using: .utf8),
               let eventObj = (try? JSONSerialization.jsonObject(with: jsonData)) as? [String: Any] {
                
                let path = eventObj["path"] as? String ?? "/"
                let rawData = eventObj["data"]
                
                if path == "/" {
                    if let squadDict = rawData as? [String: Any] {
                        let squad = parseSquadDictionary(json: squadDict, code: code)
                        DispatchQueue.main.async { [weak self] in
                            self?.onSquadDataUpdated?(squad)
                        }
                    } else if rawData == nil || (rawData is NSNull) {
                        DispatchQueue.main.async { [weak self] in
                            self?.onSquadDataUpdated?(nil)
                        }
                    }
                } else {
                    // Refetch complete squad on partial path change
                    Task {
                        if let squad = try? await self.fetchSquad(code: code) {
                            DispatchQueue.main.async { [weak self] in
                                self?.onSquadDataUpdated?(squad)
                            }
                        }
                    }
                }
            }
        } else if eventType == "cancel" {
            logger.warning("[SQUAD-FIREBASE] SSE Stream cancelled by server")
            DispatchQueue.main.async { [weak self] in
                self?.onSquadDataUpdated?(nil)
            }
        }
    }
    
    public func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        guard isStreaming, let code = activeSquadCode else { return }
        
        if let error = error as NSError?, error.code != NSURLErrorCancelled {
            logger.warning("[SQUAD-FIREBASE] SSE Stream disconnected: \(error.localizedDescription)")
            if reconnectAttempts < maxReconnectAttempts {
                reconnectAttempts += 1
                let delay = Double(reconnectAttempts) * 2.0
                DispatchQueue.global().asyncAfter(deadline: .now() + delay) { [weak self] in
                    guard let self = self, self.isStreaming, self.activeSquadCode == code else { return }
                    Task {
                        await self.connectEventSource(for: code)
                    }
                }
            }
        }
    }
}
