import Foundation
import CoreLocation
import MapKit

/// A single step in a navigation route.
struct RouteStep: Codable, Identifiable, Equatable {
    var id: UUID = UUID()
    let turnIcon: TurnIcon
    let distanceMeters: Int
    let instruction: String
    let extraInfo: String
    let roadName: String
}

/// A leg of a navigation route (origin to waypoint, or waypoint to destination).
struct RouteLeg: Codable, Identifiable, Equatable {
    var id: UUID = UUID()
    let steps: [RouteStep]
    let distanceMeters: Int
    let durationSeconds: Int
    let startAddress: String
    let endAddress: String
}

/// An intermediate stop/waypoint along a multi-stop navigation route.
struct WaypointItem: Identifiable, Equatable, Hashable {
    var id: UUID = UUID()
    var coordinate: CLLocationCoordinate2D?
    var title: String = ""
    var subtitle: String = ""
    
    static func == (lhs: WaypointItem, rhs: WaypointItem) -> Bool {
        lhs.id == rhs.id &&
        lhs.coordinate?.latitude == rhs.coordinate?.latitude &&
        lhs.coordinate?.longitude == rhs.coordinate?.longitude &&
        lhs.title == rhs.title
    }
    
    func hash(into hasher: inout Hasher) {
        hasher.combine(id)
        hasher.combine(coordinate?.latitude)
        hasher.combine(coordinate?.longitude)
        hasher.combine(title)
    }
}

/// Complete route result from a navigation provider.
struct RouteResult: Codable, Identifiable, Equatable {
    var id: UUID = UUID()
    let legs: [RouteLeg]
    let totalDistanceMeters: Int
    let totalDurationSeconds: Int
    let provider: NavigationProviderType
}

/// Current progress along a route.
struct TripProgress: Codable, Equatable {
    let currentStepIndex: Int
    let currentLegIndex: Int
    let distanceToNextTurnMeters: Int
    let remainingDistanceMeters: Int
    let etaMinutes: Int
    let currentStep: RouteStep?
}

/// Real-time navigation update pushed to the TFT.
struct NavigationUpdate: Codable, Equatable {
    let turnIcon: TurnIcon
    let distanceToTurnMeters: Int
    let turnInstruction: String
    let turnExtraInfo: String
    let etaMinutes: Int
    let remainingDistanceMeters: Int
    let isActive: Bool
    var providerName: String = "MapKit"
}

/// Supported navigation providers on iOS.
enum NavigationProviderType: String, Codable, CaseIterable {
    case mapKit = "MapKit"
    case simulator = "Simulator"
    
    var displayName: String {
        self.rawValue
    }
}

// MARK: - Unified Route & Step Models (MapKit + OSRM + Fallbacks)

/// A single step in a unified navigation route.
struct NavRouteStep: Equatable {
    let instructions: String
    let distance: Double // meters
    let notice: String?
    let coordinates: [CLLocationCoordinate2D]
    
    var startCoordinate: CLLocationCoordinate2D {
        coordinates.first ?? kCLLocationCoordinate2DInvalid
    }
    
    static func == (lhs: NavRouteStep, rhs: NavRouteStep) -> Bool {
        lhs.instructions == rhs.instructions &&
        lhs.distance == rhs.distance &&
        lhs.notice == rhs.notice
    }
}

/// Unified navigation route model supporting MapKit, OSRM, cached, and direct routes.
struct NavRoute: Identifiable, Equatable {
    let id: String
    let name: String
    let distance: Double // meters
    let expectedTravelTime: TimeInterval // seconds
    let polylineCoordinates: [CLLocationCoordinate2D]
    let steps: [NavRouteStep]
    
    init(
        id: String = UUID().uuidString,
        name: String,
        distance: Double,
        expectedTravelTime: TimeInterval,
        polylineCoordinates: [CLLocationCoordinate2D],
        steps: [NavRouteStep]
    ) {
        self.id = id
        self.name = name
        self.distance = distance
        self.expectedTravelTime = expectedTravelTime
        self.polylineCoordinates = polylineCoordinates
        self.steps = steps
    }
    
    /// Initialize from Apple's native MKRoute
    init(mkRoute: MKRoute, id: String = UUID().uuidString) {
        self.id = id
        self.name = mkRoute.name.isEmpty ? "Apple Maps Route" : mkRoute.name
        self.distance = mkRoute.distance
        self.expectedTravelTime = mkRoute.expectedTravelTime
        
        var coords = [CLLocationCoordinate2D](repeating: kCLLocationCoordinate2DInvalid, count: mkRoute.polyline.pointCount)
        mkRoute.polyline.getCoordinates(&coords, range: NSRange(location: 0, length: mkRoute.polyline.pointCount))
        self.polylineCoordinates = coords
        
        self.steps = mkRoute.steps.map { step in
            var stepCoords = [CLLocationCoordinate2D](repeating: kCLLocationCoordinate2DInvalid, count: step.polyline.pointCount)
            step.polyline.getCoordinates(&stepCoords, range: NSRange(location: 0, length: step.polyline.pointCount))
            if stepCoords.isEmpty {
                stepCoords = [step.polyline.coordinate]
            }
            return NavRouteStep(
                instructions: step.instructions,
                distance: step.distance,
                notice: step.notice,
                coordinates: stepCoords
            )
        }
    }
    
    /// Creates a direct navigational bearing route (safety fallback for remote areas)
    static func createDirectRoute(start: CLLocationCoordinate2D, dest: CLLocationCoordinate2D, title: String) -> NavRoute {
        let startLoc = CLLocation(latitude: start.latitude, longitude: start.longitude)
        let destLoc = CLLocation(latitude: dest.latitude, longitude: dest.longitude)
        let dist = startLoc.distance(from: destLoc)
        let estSeconds = max(60, dist / 11.1) // avg ~40 km/h
        
        let step1 = NavRouteStep(
            instructions: "Head toward \(title)",
            distance: dist,
            notice: "Direct Navigation",
            coordinates: [start, dest]
        )
        let step2 = NavRouteStep(
            instructions: "Arrive at \(title)",
            distance: 0,
            notice: "Destination",
            coordinates: [dest]
        )
        
        return NavRoute(
            id: UUID().uuidString,
            name: title,
            distance: dist,
            expectedTravelTime: estSeconds,
            polylineCoordinates: [start, dest],
            steps: [step1, step2]
        )
    }
    
    static func == (lhs: NavRoute, rhs: NavRoute) -> Bool {
        lhs.id == rhs.id || (
            lhs.name == rhs.name &&
            lhs.distance == rhs.distance &&
            lhs.expectedTravelTime == rhs.expectedTravelTime &&
            lhs.steps == rhs.steps
        )
    }
}
