import Foundation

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
