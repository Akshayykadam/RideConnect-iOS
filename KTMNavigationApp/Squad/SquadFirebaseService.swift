import Foundation
import Combine
import os.log

/// High-performance native Swift Firebase Realtime Database client with Server-Sent Events (SSE) streaming.
public final class SquadFirebaseService: NSObject, @unchecked Sendable {
    public static let shared = SquadFirebaseService()
    
    private let baseURL: String
    private let logger = Logger(subsystem: "com.ktmnav.ios", category: "SquadFirebaseService")
    
    private var eventStreamTask: URLSessionDataTask?
    private var streamSession: URLSession?
    private var streamBuffer = ""
    private var activeSquadCode: String?
    
    public var onSquadDataUpdated: ((SquadInfo?) -> Void)?
    public var onStreamError: ((Error) -> Void)?
    
    private var isStreaming = false
    private var reconnectAttempts = 0
    private let maxReconnectAttempts = 5
    
    private override init() {
        if let path = Bundle.main.path(forResource: "GoogleService-Info", ofType: "plist"),
           let dict = NSDictionary(contentsOfFile: path) as? [String: Any],
           let dbUrl = dict["DATABASE_URL"] as? String, !dbUrl.isEmpty {
            self.baseURL = dbUrl.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        } else {
            self.baseURL = "https://rideconnect-for-ktm-default-rtdb.asia-southeast1.firebasedatabase.app"
        }
        super.init()
    }
    
    // MARK: - Squad Realtime Streaming (SSE)
    
    public func startListening(to squadCode: String) {
        stopListening()
        activeSquadCode = squadCode
        isStreaming = true
        reconnectAttempts = 0
        connectEventSource(for: squadCode)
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
    
    private func connectEventSource(for squadCode: String) {
        guard let url = URL(string: "\(baseURL)/squads/\(squadCode).json") else { return }
        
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
    }
    
    // MARK: - REST API Operations
    
    public func fetchSquad(code: String) async throws -> SquadInfo? {
        guard let url = URL(string: "\(baseURL)/squads/\(code).json") else {
            throw URLError(.badURL)
        }
        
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
        guard let url = URL(string: "\(baseURL)/squads/\(code).json") else {
            throw URLError(.badURL)
        }
        
        var request = URLRequest(url: url)
        request.httpMethod = "PUT"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: data)
        
        let (_, response) = try await URLSession.shared.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse, (200...299).contains(httpResponse.statusCode) else {
            throw URLError(.badServerResponse)
        }
    }
    
    public func updateMember(code: String, userId: String, member: SquadMember) async throws {
        guard let url = URL(string: "\(baseURL)/squads/\(code)/members/\(userId).json") else {
            throw URLError(.badURL)
        }
        
        var request = URLRequest(url: url)
        request.httpMethod = "PUT"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(member)
        
        let (_, response) = try await URLSession.shared.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse, (200...299).contains(httpResponse.statusCode) else {
            throw URLError(.badServerResponse)
        }
    }
    
    public func patchMemberFields(code: String, userId: String, fields: [String: Any]) async throws {
        guard let url = URL(string: "\(baseURL)/squads/\(code)/members/\(userId).json") else {
            throw URLError(.badURL)
        }
        
        var request = URLRequest(url: url)
        request.httpMethod = "PATCH"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: fields)
        
        let (_, response) = try await URLSession.shared.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse, (200...299).contains(httpResponse.statusCode) else {
            throw URLError(.badServerResponse)
        }
    }
    
    public func removeMember(code: String, userId: String) async throws {
        guard let url = URL(string: "\(baseURL)/squads/\(code)/members/\(userId).json") else {
            throw URLError(.badURL)
        }
        
        var request = URLRequest(url: url)
        request.httpMethod = "DELETE"
        
        let (_, response) = try await URLSession.shared.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse, (200...299).contains(httpResponse.statusCode) else {
            throw URLError(.badServerResponse)
        }
    }
    
    public func pushAlert(code: String, alert: SquadAlert) async throws {
        guard let url = URL(string: "\(baseURL)/squads/\(code)/alerts.json") else {
            throw URLError(.badURL)
        }
        
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(alert)
        
        let (_, response) = try await URLSession.shared.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse, (200...299).contains(httpResponse.statusCode) else {
            throw URLError(.badServerResponse)
        }
    }
    
    public func setDestination(code: String, destination: SquadDestination) async throws {
        guard let url = URL(string: "\(baseURL)/squads/\(code)/destination.json") else {
            throw URLError(.badURL)
        }
        
        var request = URLRequest(url: url)
        request.httpMethod = "PUT"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(destination)
        
        let (_, response) = try await URLSession.shared.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse, (200...299).contains(httpResponse.statusCode) else {
            throw URLError(.badServerResponse)
        }
    }
    
    public func setSquadStatus(code: String, status: SquadStatus) async throws {
        guard let url = URL(string: "\(baseURL)/squads/\(code)/status.json") else {
            throw URLError(.badURL)
        }
        
        var request = URLRequest(url: url)
        request.httpMethod = "PUT"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = "\"\(status.rawValue)\"".data(using: .utf8)
        
        let (_, response) = try await URLSession.shared.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse, (200...299).contains(httpResponse.statusCode) else {
            throw URLError(.badServerResponse)
        }
    }
    
    public func setSweeper(code: String, memberId: String) async throws {
        guard let url = URL(string: "\(baseURL)/squads/\(code).json") else {
            throw URLError(.badURL)
        }
        
        var request = URLRequest(url: url)
        request.httpMethod = "PATCH"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let patchData: [String: Any] = [
            "sweeperId": memberId,
            "members/\(memberId)/role": SquadRole.sweeper.rawValue
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: patchData)
        
        let (_, response) = try await URLSession.shared.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse, (200...299).contains(httpResponse.statusCode) else {
            throw URLError(.badServerResponse)
        }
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
                    self.connectEventSource(for: code)
                }
            }
        }
    }
}
