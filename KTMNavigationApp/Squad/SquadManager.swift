import Foundation
import Combine
import CoreLocation
import UIKit
import os.log

public final class SquadManager: ObservableObject, @unchecked Sendable {
    public static let shared = SquadManager()
    
    @Published public private(set) var currentSquad: SquadInfo?
    @Published public private(set) var isInSquad: Bool = false
    @Published public private(set) var squadMembers: [SquadMember] = []
    @Published public private(set) var squadAlerts: [SquadAlert] = []
    @Published public private(set) var stragglerAlert: String? = nil
    
    public private(set) var myUserId: String = ""
    
    private var lastBroadcastTime: Int64 = 0
    private var lastBroadcastLat: Double = 0.0
    private var lastBroadcastLng: Double = 0.0
    private var lastProcessedAlertTimestamp: Int64 = Int64(Date().timeIntervalSince1970 * 1000)
    
    private let firebaseService = SquadFirebaseService.shared
    private let userDefaults = UserDefaults.standard
    private let logger = Logger(subsystem: "com.ktmnav.ios", category: "SquadManager")
    
    private init() {
        self.myUserId = getOrCreateUserId()
        
        firebaseService.onSquadDataUpdated = { [weak self] squad in
            guard let self = self else { return }
            self.handleSquadUpdate(squad)
        }
        
        firebaseService.onUserIdAuthenticated = { [weak self] uid in
            guard let self = self else { return }
            self.myUserId = uid
            self.userDefaults.set(uid, forKey: "squad_user_id")
        }
        
        Task {
            _ = try? await self.firebaseService.ensureAuthToken()
        }
    }
    
    // MARK: - User Identity & Profile Preferences
    
    private func getOrCreateUserId() -> String {
        if let authUid = userDefaults.string(forKey: "firebase_auth_uid"), !authUid.isEmpty {
            return authUid
        }
        if let savedId = userDefaults.string(forKey: "squad_user_id"), !savedId.isEmpty {
            return savedId
        }
        let newId = "rider_\(UUID().uuidString.prefix(8).lowercased())"
        userDefaults.set(newId, forKey: "squad_user_id")
        return newId
    }
    
    public func getDisplayName() -> String {
        userDefaults.string(forKey: "squad_display_name") ?? ""
    }
    
    public func setDisplayName(_ name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        userDefaults.set(trimmed, forKey: "squad_display_name")
        if isInSquad, let code = currentSquad?.code {
            Task {
                try? await firebaseService.patchMemberFields(code: code, userId: myUserId, fields: ["name": trimmed])
            }
        }
    }
    
    public func getBikeModel() -> String {
        if let saved = userDefaults.string(forKey: "squad_bike_model"), !saved.isEmpty {
            return saved
        }
        let resolved = "KTM 390 Adventure"
        userDefaults.set(resolved, forKey: "squad_bike_model")
        return resolved
    }
    
    public func setBikeModel(_ model: String) {
        let trimmed = model.trimmingCharacters(in: .whitespacesAndNewlines)
        userDefaults.set(trimmed, forKey: "squad_bike_model")
        if isInSquad, let code = currentSquad?.code {
            Task {
                try? await firebaseService.patchMemberFields(code: code, userId: myUserId, fields: ["bikeModel": trimmed])
            }
        }
    }
    
    public func getRiderColor() -> String {
        userDefaults.string(forKey: "squad_rider_color") ?? "#FF6600"
    }
    
    public func setRiderColor(_ colorHex: String) {
        userDefaults.set(colorHex, forKey: "squad_rider_color")
        if isInSquad, let code = currentSquad?.code {
            Task {
                try? await firebaseService.patchMemberFields(code: code, userId: myUserId, fields: ["color": colorHex])
            }
        }
    }
    
    // MARK: - Squad Actions
    
    /// Creates a new squad ride session and sets current user as LEADER.
    public func createSquad(squadName: String) async throws -> String {
        _ = try await firebaseService.ensureAuthToken()
        if let authUid = userDefaults.string(forKey: "firebase_auth_uid"), !authUid.isEmpty {
            self.myUserId = authUid
        }
        
        let code = SquadCodeGenerator.generateCode()
        let name = squadName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "KTM Squad Ride" : squadName.trimmingCharacters(in: .whitespacesAndNewlines)
        
        let currentCoord = DeviceSensorProvider.shared.location?.coordinate
        let myLat = currentCoord?.latitude ?? (lastBroadcastLat != 0.0 ? lastBroadcastLat : 18.5204)
        let myLng = currentCoord?.longitude ?? (lastBroadcastLng != 0.0 ? lastBroadcastLng : 73.8567)
        self.lastBroadcastLat = myLat
        self.lastBroadcastLng = myLng
        let nowMs = Int64(Date().timeIntervalSince1970 * 1000)
        
        let initialMember = SquadMember(
            id: myUserId,
            name: getDisplayName(),
            bikeModel: getBikeModel(),
            color: getRiderColor(),
            role: SquadRole.leader.rawValue,
            lat: myLat,
            lng: myLng,
            speed: 0.0,
            heading: 0.0,
            altitude: 0.0,
            status: RiderStatus.riding.rawValue,
            batteryLevel: getBatteryLevel(),
            lastUpdate: nowMs,
            joinedAt: nowMs
        )
        
        let initialData: [String: Any] = [
            "name": name,
            "leaderId": myUserId,
            "sweeperId": "",
            "status": SquadStatus.active.rawValue,
            "createdAt": nowMs,
            "members": [
                myUserId: [
                    "id": initialMember.id,
                    "name": initialMember.name,
                    "bikeModel": initialMember.bikeModel,
                    "color": initialMember.color,
                    "role": initialMember.role,
                    "lat": initialMember.lat,
                    "lng": initialMember.lng,
                    "speed": initialMember.speed,
                    "heading": initialMember.heading,
                    "altitude": initialMember.altitude,
                    "gear": initialMember.gear,
                    "rpm": initialMember.rpm,
                    "status": initialMember.status,
                    "batteryLevel": initialMember.batteryLevel,
                    "lastUpdate": initialMember.lastUpdate,
                    "joinedAt": initialMember.joinedAt
                ]
            ]
        ]
        
        try await firebaseService.saveSquad(code: code, data: initialData)
        
        let squad = SquadInfo(
            code: code,
            name: name,
            leaderId: myUserId,
            status: .active,
            createdAt: nowMs,
            members: [initialMember],
            alerts: []
        )
        
        await MainActor.run {
            self.currentSquad = squad
            self.isInSquad = true
            self.squadMembers = [initialMember]
            self.squadAlerts = []
            DeviceSensorProvider.shared.refreshTrackingState()
        }
        
        self.lastProcessedAlertTimestamp = nowMs
        firebaseService.startListening(to: code)
        SquadSoundManager.shared.play(
            .connected,
            announcement: "Squad created. Code is \(code.replacingOccurrences(of: "-", with: " "))"
        )
        logger.info("[SQUAD] Created squad: \(code) (\(name))")
        return code
    }
    
    /// Joins an existing squad by code.
    public func joinSquad(code: String, customName: String? = nil, customBike: String? = nil) async throws {
        _ = try await firebaseService.ensureAuthToken()
        if let authUid = userDefaults.string(forKey: "firebase_auth_uid"), !authUid.isEmpty {
            self.myUserId = authUid
        }
        
        let normalizedCode = SquadCodeGenerator.normalize(code)
        guard SquadCodeGenerator.isValid(normalizedCode) else {
            throw NSError(domain: "SquadManager", code: 400, userInfo: [NSLocalizedDescriptionKey: "Invalid squad code format"])
        }
        
        guard let squad = try await firebaseService.fetchSquad(code: normalizedCode) else {
            throw NSError(domain: "SquadManager", code: 404, userInfo: [NSLocalizedDescriptionKey: "Squad \(normalizedCode) not found"])
        }
        
        if squad.status == .ended {
            throw NSError(domain: "SquadManager", code: 410, userInfo: [NSLocalizedDescriptionKey: "This squad ride has ended"])
        }
        
        if let name = customName, !name.isEmpty { setDisplayName(name) }
        if let bike = customBike, !bike.isEmpty { setBikeModel(bike) }
        
        let currentCoord = DeviceSensorProvider.shared.location?.coordinate
        let myLat = currentCoord?.latitude ?? (lastBroadcastLat != 0.0 ? lastBroadcastLat : 18.5204)
        let myLng = currentCoord?.longitude ?? (lastBroadcastLng != 0.0 ? lastBroadcastLng : 73.8567)
        self.lastBroadcastLat = myLat
        self.lastBroadcastLng = myLng
        let nowMs = Int64(Date().timeIntervalSince1970 * 1000)
        let member = SquadMember(
            id: myUserId,
            name: getDisplayName(),
            bikeModel: getBikeModel(),
            color: getRiderColor(),
            role: SquadRole.rider.rawValue,
            lat: myLat,
            lng: myLng,
            status: RiderStatus.riding.rawValue,
            batteryLevel: getBatteryLevel(),
            lastUpdate: nowMs,
            joinedAt: nowMs
        )
        
        try await firebaseService.updateMember(code: normalizedCode, userId: myUserId, member: member)
        
        // Push joined alert
        let alert = SquadAlert(
            id: UUID().uuidString,
            type: SquadAlertType.riderJoined.rawValue,
            message: "\(getDisplayName()) joined the squad",
            senderId: myUserId,
            senderName: getDisplayName(),
            timestamp: nowMs
        )
        try? await firebaseService.pushAlert(code: normalizedCode, alert: alert)
        
        await MainActor.run {
            self.currentSquad = squad
            self.isInSquad = true
            DeviceSensorProvider.shared.refreshTrackingState()
        }
        
        self.lastProcessedAlertTimestamp = nowMs
        firebaseService.startListening(to: normalizedCode)
        SquadSoundManager.shared.play(
            .connected,
            announcement: "Joined \(squad.name)"
        )
        logger.info("[SQUAD] Joined squad: \(normalizedCode)")
    }
    
    /// Leaves the currently active squad session.
    public func leaveSquad() async {
        guard let squad = currentSquad else { return }
        let code = squad.code
        
        try? await firebaseService.removeMember(code: code, userId: myUserId)
        
        if squad.members.count > 1 {
            let alert = SquadAlert(
                id: UUID().uuidString,
                type: SquadAlertType.riderLeft.rawValue,
                message: "\(getDisplayName()) left the squad",
                senderId: myUserId,
                senderName: getDisplayName(),
                timestamp: Int64(Date().timeIntervalSince1970 * 1000)
            )
            try? await firebaseService.pushAlert(code: code, alert: alert)
        }
        
        firebaseService.stopListening()
        
        await MainActor.run {
            self.currentSquad = nil
            self.isInSquad = false
            self.squadMembers = []
            self.squadAlerts = []
            DeviceSensorProvider.shared.refreshTrackingState()
        }
        
        SquadSoundManager.shared.play(
            .disconnected,
            announcement: "Left squad ride"
        )
        logger.info("[SQUAD] Left squad: \(code)")
    }
    
    /// Ends the squad ride (Leader only).
    public func endSquad() async {
        guard let squad = currentSquad else { return }
        guard squad.isLeader(myUserId) else {
            await leaveSquad()
            return
        }
        
        let code = squad.code
        try? await firebaseService.setSquadStatus(code: code, status: .ended)
        firebaseService.stopListening()
        
        await MainActor.run {
            self.currentSquad = nil
            self.isInSquad = false
            self.squadMembers = []
            self.squadAlerts = []
            DeviceSensorProvider.shared.refreshTrackingState()
        }
        
        SquadSoundManager.shared.play(
            .disconnected,
            announcement: "Squad ride finished"
        )
        logger.info("[SQUAD] Ended squad ride: \(code)")
    }
    
    // MARK: - Location & Telemetry Broadcasting
    
    public func onLocationUpdate(
        latitude: Double,
        longitude: Double,
        speedKmh: Float,
        heading: Float,
        altitude: Double = 0.0
    ) {
        lastBroadcastLat = latitude
        lastBroadcastLng = longitude
        
        guard isInSquad, let squad = currentSquad, squad.status != .ended else { return }
        
        let nowMs = Int64(Date().timeIntervalSince1970 * 1000)
        let throttleMs: Int64 = speedKmh > 40 ? 3000 : (speedKmh > 10 ? 5000 : 10000)
        
        guard (nowMs - lastBroadcastTime) >= throttleMs else { return }
        
        lastBroadcastTime = nowMs
        
        let riderStatus: RiderStatus = speedKmh < 2.0 ? .stopped : .riding
        
        let updates: [String: Any] = [
            "lat": latitude,
            "lng": longitude,
            "speed": speedKmh,
            "heading": heading,
            "altitude": altitude,
            "status": riderStatus.rawValue,
            "batteryLevel": getBatteryLevel(),
            "lastUpdate": nowMs
        ]
        
        Task {
            try? await firebaseService.patchMemberFields(code: squad.code, userId: myUserId, fields: updates)
        }
    }
    
    // MARK: - Destination Sync & Alerts
    
    public func syncDestination(latitude: Double, longitude: Double, name: String) {
        guard let squad = currentSquad, squad.isLeader(myUserId) else { return }
        let dest = SquadDestination(latitude: latitude, longitude: longitude, name: name)
        
        Task {
            try? await firebaseService.setDestination(code: squad.code, destination: dest)
            sendAlert(type: .routeChanged, message: "Leader set destination: \(name)")
        }
    }
    
    public func sendAlert(type: SquadAlertType, message: String) {
        guard let squad = currentSquad else { return }
        let alert = SquadAlert(
            id: UUID().uuidString,
            type: type.rawValue,
            message: message,
            senderId: myUserId,
            senderName: getDisplayName(),
            timestamp: Int64(Date().timeIntervalSince1970 * 1000)
        )
        Task {
            try? await firebaseService.pushAlert(code: squad.code, alert: alert)
        }
    }
    
    public func triggerSOS() {
        guard let squad = currentSquad else { return }
        Task {
            try? await firebaseService.patchMemberFields(code: squad.code, userId: myUserId, fields: ["status": RiderStatus.sos.rawValue])
            sendAlert(type: .sos, message: "🚨 SOS: \(getDisplayName()) needs help!")
        }
        SquadSoundManager.shared.play(
            .sos,
            announcement: "Emergency SOS triggered for your squad"
        )
    }
    
    public func cancelSOS() {
        guard let squad = currentSquad else { return }
        Task {
            try? await firebaseService.patchMemberFields(code: squad.code, userId: myUserId, fields: ["status": RiderStatus.riding.rawValue])
            sendAlert(type: .regroup, message: "SOS cleared by \(getDisplayName())")
        }
    }
    
    public func dismissStragglerAlert() {
        DispatchQueue.main.async {
            self.stragglerAlert = nil
        }
    }
    
    public func assignSweeper(memberId: String) {
        guard let squad = currentSquad, squad.isLeader(myUserId) else { return }
        Task {
            try? await firebaseService.setSweeper(code: squad.code, memberId: memberId)
            let memberName = squad.members.first(where: { $0.id == memberId })?.name ?? "Rider"
            SquadSoundManager.shared.play(.roleChanged, announcement: "\(memberName) assigned as Sweeper")
        }
    }
    
    public func toggleSweeper(memberId: String) {
        guard let squad = currentSquad, squad.isLeader(myUserId) else { return }
        let isSweeper = squad.sweeperId == memberId
        let newSweeper = isSweeper ? "" : memberId
        Task {
            try? await firebaseService.setSweeper(code: squad.code, memberId: newSweeper)
            let memberName = squad.members.first(where: { $0.id == memberId })?.name ?? "Rider"
            let desc = isSweeper ? "removed from Sweeper" : "assigned as Sweeper"
            SquadSoundManager.shared.play(.roleChanged, announcement: "\(memberName) \(desc)")
        }
    }
    
    public func transferLeadership(newLeaderId: String) {
        guard let squad = currentSquad, squad.isLeader(myUserId) else { return }
        Task {
            try? await firebaseService.transferLeadership(code: squad.code, oldLeaderId: myUserId, newLeaderId: newLeaderId)
            let newLeaderName = squad.members.first(where: { $0.id == newLeaderId })?.name ?? "rider"
            sendAlert(type: .routeChanged, message: "Leadership transferred to \(newLeaderName)")
            SquadSoundManager.shared.play(.roleChanged, announcement: "Leadership transferred to \(newLeaderName)")
        }
    }
    
    public func removeMember(memberId: String) {
        guard let squad = currentSquad, squad.isLeader(myUserId), memberId != myUserId else { return }
        Task {
            try? await firebaseService.removeMember(code: squad.code, userId: memberId)
        }
    }
    
    public func clearDestination() {
        guard let squad = currentSquad, squad.isLeader(myUserId) else { return }
        Task {
            try? await firebaseService.clearDestination(code: squad.code)
        }
    }
    
    private func checkStragglers(_ members: [SquadMember]) {
        guard let squad = currentSquad, squad.isLeader(myUserId) else { return }
        let nowMs = Int64(Date().timeIntervalSince1970 * 1000)
        for member in members where member.id != myUserId {
            if let dist = distanceToMemberMeters(member) {
                // If a rider is > 1.5 km behind or stopped while rest are moving
                if dist > 1500 && (nowMs - member.lastUpdate) < 120_000 {
                    let formatted = dist >= 1000 ? String(format: "%.1f km", dist / 1000.0) : "\(Int(dist)) m"
                    DispatchQueue.main.async {
                        self.stragglerAlert = "⚠️ Rider \(member.name) is \(formatted) behind!"
                    }
                    SquadSoundManager.shared.play(
                        .gapWarning,
                        announcement: "Rider \(member.name) is \(formatted) behind the squad"
                    )
                    return
                }
            }
        }
    }
    
    // MARK: - Inbound Squad Data Handling
    
    private func handleSquadUpdate(_ updatedSquad: SquadInfo?) {
        guard let squad = updatedSquad else {
            DispatchQueue.main.async {
                self.currentSquad = nil
                self.isInSquad = false
                self.squadMembers = []
                self.squadAlerts = []
                DeviceSensorProvider.shared.refreshTrackingState()
            }
            return
        }
        
        if squad.status == .ended {
            firebaseService.stopListening()
            DispatchQueue.main.async {
                self.currentSquad = nil
                self.isInSquad = false
                self.squadMembers = []
                self.squadAlerts = []
                DeviceSensorProvider.shared.refreshTrackingState()
            }
            SquadSoundManager.shared.play(
                .disconnected,
                announcement: "Squad ride ended"
            )
            return
        }
        
        let prevSquad = self.currentSquad
        
        DispatchQueue.main.async {
            self.currentSquad = squad
            self.isInSquad = true
            self.squadMembers = squad.members
            self.squadAlerts = squad.alerts
        }
        
        // Process Leader destination sync for non-leaders
        if let dest = squad.destination, dest.latitude != 0, dest.longitude != 0 {
            if !squad.isLeader(myUserId) {
                let prevDest = prevSquad?.destination
                if prevDest?.latitude != dest.latitude || prevDest?.longitude != dest.longitude {
                    logger.info("[SQUAD] Leader updated destination: \(dest.name)")
                    SquadSoundManager.shared.play(
                        .routeChanged,
                        announcement: "Route updated to \(dest.name)"
                    )
                    NotificationCenter.default.post(
                        name: Notification.Name("SquadDestinationUpdatedNotification"),
                        object: nil,
                        userInfo: [
                            "latitude": dest.latitude,
                            "longitude": dest.longitude,
                            "name": dest.name
                        ]
                    )
                }
            }
        }
        
        // Process new incoming alerts
        processIncomingAlerts(squad.alerts)
        
        // Straggler detection for Leader
        checkStragglers(squad.members)
    }
    
    private func processIncomingAlerts(_ alerts: [SquadAlert]) {
        let recentAlerts = alerts
            .filter { $0.timestamp > lastProcessedAlertTimestamp && $0.senderId != myUserId }
            .sorted(by: { $0.timestamp < $1.timestamp })
        guard !recentAlerts.isEmpty else { return }
        
        for alert in recentAlerts {
            lastProcessedAlertTimestamp = max(lastProcessedAlertTimestamp, alert.timestamp)
            logger.info("[SQUAD-ALERT] Received alert: \(alert.type) - \(alert.message)")
            
            // 1. Play dedicated sound chime & announcement
            let soundEvent: SquadSoundEvent
            switch alert.getAlertType() {
            case .sos: soundEvent = .sos
            case .riderJoined: soundEvent = .riderJoined
            case .riderLeft: soundEvent = .riderLeft
            case .regroup: soundEvent = .regroup
            case .routeChanged: soundEvent = .routeChanged
            case .gapWarning, .riderStopped: soundEvent = .gapWarning
            }
            
            let sender = alert.senderName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Rider" : alert.senderName.trimmingCharacters(in: .whitespacesAndNewlines)
            let announcementText: String
            let rawMsg = alert.message.trimmingCharacters(in: .whitespacesAndNewlines)
            if !rawMsg.isEmpty {
                announcementText = rawMsg
            } else {
                switch alert.getAlertType() {
                case .sos: announcementText = "Emergency SOS from \(sender)"
                case .riderJoined: announcementText = "\(sender) joined the squad"
                case .riderLeft: announcementText = "\(sender) left the squad"
                case .regroup: announcementText = "Regroup requested by \(sender)"
                case .routeChanged: announcementText = "Squad route updated"
                case .gapWarning, .riderStopped: announcementText = "Rider alert from \(sender)"
                }
            }
            
            SquadSoundManager.shared.play(soundEvent, announcement: announcementText)
            
            // 2. TFT Dashboard alert
            let line1: String
            switch alert.getAlertType() {
            case .sos: line1 = "🚨 SQUAD SOS"
            case .riderStopped: line1 = "⚠️ SQUAD STOPPED"
            case .regroup: line1 = "SQUAD REGROUP"
            case .gapWarning: line1 = "SQUAD GAP ALERT"
            case .routeChanged: line1 = "ROUTE CHANGED"
            default: line1 = "SQUAD ALERT"
            }
            let line2 = String(announcementText.prefix(20))
            NavigationEngine.shared.displaySquadAlert(line1: line1, line2: line2)
        }
    }
    
    private func announceVoice(_ text: String) {
        SquadSoundManager.shared.speak(text, isInterrupt: true)
    }
    
    private func getBatteryLevel() -> Int {
        UIDevice.current.isBatteryMonitoringEnabled = true
        let level = UIDevice.current.batteryLevel
        if level < 0 { return 100 }
        return Int(level * 100)
    }
    
    // MARK: - Distance Calculation
    
    public func distanceToMemberMeters(_ member: SquadMember) -> Double? {
        var myLat = 0.0
        var myLng = 0.0
        
        if let sensorCoord = DeviceSensorProvider.shared.location?.coordinate, sensorCoord.latitude != 0.0 && sensorCoord.longitude != 0.0 {
            myLat = sensorCoord.latitude
            myLng = sensorCoord.longitude
        } else if lastBroadcastLat != 0.0 && lastBroadcastLng != 0.0 {
            myLat = lastBroadcastLat
            myLng = lastBroadcastLng
        } else if let myMember = currentSquad?.members.first(where: { $0.id == myUserId }), myMember.lat != 0.0 && myMember.lng != 0.0 {
            myLat = myMember.lat
            myLng = myMember.lng
        }
        
        guard myLat != 0.0 && myLng != 0.0 else { return nil }
        guard member.lat != 0.0 && member.lng != 0.0 else { return nil }
        
        return Self.haversineDistanceMeters(
            lat1: myLat,
            lon1: myLng,
            lat2: member.lat,
            lon2: member.lng
        )
    }
    
    public static func haversineDistanceMeters(lat1: Double, lon1: Double, lat2: Double, lon2: Double) -> Double {
        let r = 6371000.0 // Earth radius in meters
        let dLat = (lat2 - lat1) * .pi / 180.0
        let dLon = (lon2 - lon1) * .pi / 180.0
        let a = sin(dLat / 2) * sin(dLat / 2) +
                cos(lat1 * .pi / 180.0) * cos(lat2 * .pi / 180.0) *
                sin(dLon / 2) * sin(dLon / 2)
        let c = 2 * atan2(sqrt(a), sqrt(1 - a))
        return r * c
    }
}
