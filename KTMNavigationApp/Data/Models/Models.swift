import Foundation
import SwiftData

// ═══════════════════════════════════════════════════════════════════
//  SWIFTDATA SCHEMAS — Mirrors Room Entities and Relationships
// ═══════════════════════════════════════════════════════════════════

@Model
final class DeviceModel {
    @Attribute(.unique) var macAddress: String
    var name: String
    var isPaired: Bool
    var lastConnected: Date
    var firmwareVersion: String?
    var bikeModel: String?
    
    init(macAddress: String, name: String, isPaired: Bool = false, lastConnected: Date = Date(), firmwareVersion: String? = nil, bikeModel: String? = nil) {
        self.macAddress = macAddress
        self.name = name
        self.isPaired = isPaired
        self.lastConnected = lastConnected
        self.firmwareVersion = firmwareVersion
        self.bikeModel = bikeModel
    }
}

@Model
final class RideModel {
    var id: UUID = UUID()
    var startTime: Date
    var endTime: Date?
    var totalDistanceMeters: Double
    var maxSpeedKmh: Double
    var avgSpeedKmh: Double
    var elevationGainMeters: Double
    var deviceMacAddress: String?
    var isExported: Bool
    var isImported: Bool
    var name: String?
    var maxLeanLeft: Double = 0.0
    var maxLeanRight: Double = 0.0
    
    @Relationship(deleteRule: .cascade) var gpsPoints: [GPSPointModel] = []
    @Relationship(deleteRule: .cascade) var segmentEfforts: [SegmentEffortModel] = []
    
    init(startTime: Date = Date(), endTime: Date? = nil, totalDistanceMeters: Double = 0.0, maxSpeedKmh: Double = 0.0, avgSpeedKmh: Double = 0.0, elevationGainMeters: Double = 0.0, deviceMacAddress: String? = nil, isExported: Bool = false, isImported: Bool = false, name: String? = nil, maxLeanLeft: Double = 0.0, maxLeanRight: Double = 0.0) {
        self.startTime = startTime
        self.endTime = endTime
        self.totalDistanceMeters = totalDistanceMeters
        self.maxSpeedKmh = maxSpeedKmh
        self.avgSpeedKmh = avgSpeedKmh
        self.elevationGainMeters = elevationGainMeters
        self.deviceMacAddress = deviceMacAddress
        self.isExported = isExported
        self.isImported = isImported
        self.name = name
        self.maxLeanLeft = maxLeanLeft
        self.maxLeanRight = maxLeanRight
    }
}

@Model
final class GPSPointModel {
    var id: UUID = UUID()
    var latitude: Double
    var longitude: Double
    var altitude: Double
    var speed: Float
    var heading: Float
    var leanAngle: Float = 0.0
    var timestamp: Date
    
    var ride: RideModel?
    
    init(latitude: Double, longitude: Double, altitude: Double = 0.0, speed: Float = 0.0, heading: Float = 0.0, leanAngle: Float = 0.0, timestamp: Date = Date()) {
        self.latitude = latitude
        self.longitude = longitude
        self.altitude = altitude
        self.speed = speed
        self.heading = heading
        self.leanAngle = leanAngle
        self.timestamp = timestamp
    }
}

@Model
final class RouteModel {
    var id: UUID = UUID()
    var name: String
    var origin: String
    var destination: String
    var provider: String
    var isFavorite: Bool
    var lastUsed: Date
    var timesUsed: Int
    
    init(name: String, origin: String, destination: String, provider: String, isFavorite: Bool = false, lastUsed: Date = Date(), timesUsed: Int = 1) {
        self.name = name
        self.origin = origin
        self.destination = destination
        self.provider = provider
        self.isFavorite = isFavorite
        self.lastUsed = lastUsed
        self.timesUsed = timesUsed
    }
}

@Model
final class NavigationSessionModel {
    var id: UUID = UUID()
    var rideId: UUID?
    var routeId: UUID?
    var provider: String
    var startTime: Date
    var endTime: Date?
    var wasCompleted: Bool
    
    init(rideId: UUID? = nil, routeId: UUID? = nil, provider: String, startTime: Date = Date(), endTime: Date? = nil, wasCompleted: Bool = false) {
        self.rideId = rideId
        self.routeId = routeId
        self.provider = provider
        self.startTime = startTime
        self.endTime = endTime
        self.wasCompleted = wasCompleted
    }
}

@Model
final class SegmentModel {
    var id: UUID = UUID()
    var name: String
    var startLatitude: Double
    var startLongitude: Double
    var endLatitude: Double
    var endLongitude: Double
    var distanceMeters: Double
    
    @Relationship(deleteRule: .cascade) var efforts: [SegmentEffortModel] = []
    
    init(name: String, startLatitude: Double, startLongitude: Double, endLatitude: Double, endLongitude: Double, distanceMeters: Double) {
        self.name = name
        self.startLatitude = startLatitude
        self.startLongitude = startLongitude
        self.endLatitude = endLatitude
        self.endLongitude = endLongitude
        self.distanceMeters = distanceMeters
    }
}

@Model
final class SegmentEffortModel {
    var id: UUID = UUID()
    var startTime: Date
    var endTime: Date
    var durationMs: Int64
    var avgSpeedKmh: Double
    var maxSpeedKmh: Double
    
    var segment: SegmentModel?
    var ride: RideModel?
    
    init(startTime: Date, endTime: Date, durationMs: Int64, avgSpeedKmh: Double, maxSpeedKmh: Double) {
        self.startTime = startTime
        self.endTime = endTime
        self.durationMs = durationMs
        self.avgSpeedKmh = avgSpeedKmh
        self.maxSpeedKmh = maxSpeedKmh
    }
}
