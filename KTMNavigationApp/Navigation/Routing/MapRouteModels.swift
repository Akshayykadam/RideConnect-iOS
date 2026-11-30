import Foundation
import CoreLocation

public struct GeoLatLng: Codable, Equatable {
    public let latitude: Double
    public let longitude: Double

    public init(latitude: Double, longitude: Double) {
        self.latitude = latitude
        self.longitude = longitude
    }

    public init(coordinate: CLLocationCoordinate2D) {
        self.latitude = coordinate.latitude
        self.longitude = coordinate.longitude
    }

    public var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }
}

public struct TrafficSpan: Codable, Equatable {
    public let level: Int // 1: Amber, 2: Red, 3: Dark Red
    public let startMeters: Double
    public let lengthMeters: Double

    public init(level: Int, startMeters: Double, lengthMeters: Double) {
        self.level = level
        self.startMeters = startMeters
        self.lengthMeters = lengthMeters
    }
}

public struct MapRoute: Identifiable, Codable, Equatable {
    public var id: String = UUID().uuidString
    public let geometry: [GeoLatLng]
    public let totalDistanceMeters: Double
    public let totalDurationSeconds: Double
    public let provider: String
    public let summary: String
    public var routeLabel: String?
    public var trafficSpans: [TrafficSpan]

    /// Optional turn-by-turn steps (not part of Codable payload)
    var navSteps: [NavRouteStep] = []

    enum CodingKeys: String, CodingKey {
        case id, geometry, totalDistanceMeters, totalDurationSeconds, provider, summary, routeLabel, trafficSpans
    }

    init(
        id: String = UUID().uuidString,
        geometry: [GeoLatLng],
        totalDistanceMeters: Double,
        totalDurationSeconds: Double,
        provider: String,
        summary: String,
        routeLabel: String? = nil,
        trafficSpans: [TrafficSpan] = [],
        navSteps: [NavRouteStep] = []
    ) {
        self.id = id
        self.geometry = geometry
        self.totalDistanceMeters = totalDistanceMeters
        self.totalDurationSeconds = totalDurationSeconds
        self.provider = provider
        self.summary = summary
        self.routeLabel = routeLabel
        self.trafficSpans = trafficSpans
        self.navSteps = navSteps
    }

    func toNavRoute() -> NavRoute {
        NavRoute(
            id: id,
            name: routeLabel ?? summary,
            distance: totalDistanceMeters,
            expectedTravelTime: totalDurationSeconds,
            polylineCoordinates: geometry.map { $0.coordinate },
            steps: navSteps,
            trafficSpans: trafficSpans,
            provider: provider
        )
    }
}
