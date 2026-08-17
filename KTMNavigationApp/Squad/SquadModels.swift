import Foundation
import CoreLocation
import SwiftUI

public enum SquadRole: String, Codable, CaseIterable, Sendable {
    case leader = "LEADER"
    case sweeper = "SWEEPER"
    case rider = "RIDER"
}

public enum RiderStatus: String, Codable, CaseIterable, Sendable {
    case riding = "RIDING"
    case stopped = "STOPPED"
    case sos = "SOS"
    case offline = "OFFLINE"
}

public enum SquadStatus: String, Codable, CaseIterable, Sendable {
    case active = "ACTIVE"
    case paused = "PAUSED"
    case ended = "ENDED"
}

public enum SquadAlertType: String, Codable, CaseIterable, Sendable {
    case regroup = "REGROUP"
    case sos = "SOS"
    case riderStopped = "RIDER_STOPPED"
    case riderJoined = "RIDER_JOINED"
    case riderLeft = "RIDER_LEFT"
    case gapWarning = "GAP_WARNING"
    case routeChanged = "ROUTE_CHANGED"
}

public struct SquadMember: Codable, Identifiable, Equatable, Sendable {
    public var id: String
    public var name: String
    public var bikeModel: String
    public var color: String
    public var role: String
    public var lat: Double
    public var lng: Double
    public var speed: Float
    public var heading: Float
    public var altitude: Double
    public var gear: Int
    public var rpm: Int
    public var status: String
    public var batteryLevel: Int
    public var lastUpdate: Int64
    public var joinedAt: Int64
    
    public init(
        id: String = "",
        name: String = "",
        bikeModel: String = "KTM 390 Adventure",
        color: String = "#FF6600",
        role: String = SquadRole.rider.rawValue,
        lat: Double = 0.0,
        lng: Double = 0.0,
        speed: Float = 0.0,
        heading: Float = 0.0,
        altitude: Double = 0.0,
        gear: Int = -1,
        rpm: Int = 0,
        status: String = RiderStatus.riding.rawValue,
        batteryLevel: Int = 100,
        lastUpdate: Int64 = 0,
        joinedAt: Int64 = 0
    ) {
        self.id = id
        self.name = name
        self.bikeModel = bikeModel
        self.color = color
        self.role = role
        self.lat = lat
        self.lng = lng
        self.speed = speed
        self.heading = heading
        self.altitude = altitude
        self.gear = gear
        self.rpm = rpm
        self.status = status
        self.batteryLevel = batteryLevel
        self.lastUpdate = lastUpdate
        self.joinedAt = joinedAt
    }
    
    public var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: lat, longitude: lng)
    }
    
    public func getRiderRole() -> SquadRole {
        SquadRole(rawValue: role) ?? .rider
    }
    
    public func getRiderStatus() -> RiderStatus {
        let nowMs = Int64(Date().timeIntervalSince1970 * 1000)
        if status == RiderStatus.sos.rawValue {
            return .sos
        }
        // Increased from 45s to 60s to avoid false offline state during background GPS throttle
        if lastUpdate > 0 && (nowMs - lastUpdate) > 60_000 {
            return .offline
        }
        if speed < 3.0 {
            return .stopped
        }
        return .riding
    }
}

public struct SquadDestination: Codable, Equatable, Sendable {
    public var latitude: Double
    public var longitude: Double
    public var name: String
    
    public init(latitude: Double = 0.0, longitude: Double = 0.0, name: String = "") {
        self.latitude = latitude
        self.longitude = longitude
        self.name = name
    }
    
    public var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }
}

public struct SquadAlert: Codable, Identifiable, Equatable, Sendable {
    public var id: String
    public var type: String
    public var message: String
    public var senderId: String
    public var senderName: String
    public var timestamp: Int64
    
    public init(
        id: String = UUID().uuidString,
        type: String = SquadAlertType.regroup.rawValue,
        message: String = "",
        senderId: String = "",
        senderName: String = "",
        timestamp: Int64 = Int64(Date().timeIntervalSince1970 * 1000)
    ) {
        self.id = id
        self.type = type
        self.message = message
        self.senderId = senderId
        self.senderName = senderName
        self.timestamp = timestamp
    }
    
    public func getAlertType() -> SquadAlertType {
        SquadAlertType(rawValue: type) ?? .regroup
    }
}

public struct SquadInfo: Identifiable, Equatable, Sendable {
    public var id: String { code }
    public var code: String
    public var name: String
    public var leaderId: String
    public var sweeperId: String?
    public var status: SquadStatus
    public var createdAt: Int64
    public var destination: SquadDestination?
    public var members: [SquadMember]
    public var alerts: [SquadAlert]
    
    public init(
        code: String,
        name: String,
        leaderId: String,
        sweeperId: String? = nil,
        status: SquadStatus = .active,
        createdAt: Int64 = 0,
        destination: SquadDestination? = nil,
        members: [SquadMember] = [],
        alerts: [SquadAlert] = []
    ) {
        self.code = code
        self.name = name
        self.leaderId = leaderId
        self.sweeperId = sweeperId
        self.status = status
        self.createdAt = createdAt
        self.destination = destination
        self.members = members
        self.alerts = alerts
    }
    
    public var memberCount: Int { members.count }
    
    public func getLeader() -> SquadMember? {
        members.first { $0.id == leaderId }
    }
    
    public func getSweeper() -> SquadMember? {
        members.first { $0.id == sweeperId }
    }
    
    public func isLeader(_ userId: String) -> Bool {
        userId == leaderId
    }
}

public let SquadColorsList: [String] = [
    "#FF6600", // KTM Racing Orange
    "#2979FF", // Electric Blue
    "#00E676", // Neon Green
    "#FFD600", // Factory Yellow
    "#E040FB", // Cyber Purple
    "#FF5252", // Radical Red
    "#00E5FF", // Cyan Accent
    "#FF9100"  // Amber Orange
]

public let KtmSquadBikeModels: [String] = [
    "KTM 390 Adventure",
    "KTM 390 Duke",
    "KTM 250 Adventure",
    "KTM 250 Duke",
    "KTM RC 390",
    "KTM RC 200",
    "KTM 200 Duke",
    "KTM 1290 Super Adventure",
    "KTM 890 Adventure",
    "KTM 890 Duke",
    "KTM 790 Duke",
    "KTM 690 Enduro R",
    "Other Motorcycle"
]
