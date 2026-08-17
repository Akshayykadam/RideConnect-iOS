import SwiftUI

// MARK: - FTUE Step Keys
enum FtueStepKey: String, CaseIterable {
    case searchBar = "search_bar"
    case squadButton = "squad_button"
    case mapModeButton = "map_mode_button"
    case ridesTab = "rides_tab"
    case dashboardTab = "dashboard_tab"
}

// MARK: - FTUE Shapes
enum FtueShapeType {
    case roundedRect
    case cutCorner
    case circle
}

// MARK: - FTUE Step Model
struct FtueStep: Identifiable {
    let id: String
    let key: FtueStepKey
    let title: String
    let description: String
    let actionHint: String
    let requiresInteraction: Bool
    let shapeType: FtueShapeType
    let targetTab: String // "navigation", "dashboard", etc.

    init(
        key: FtueStepKey,
        title: String,
        description: String,
        actionHint: String,
        requiresInteraction: Bool = true,
        shapeType: FtueShapeType = .roundedRect,
        targetTab: String = "navigation"
    ) {
        self.id = key.rawValue
        self.key = key
        self.title = title
        self.description = description
        self.actionHint = actionHint
        self.requiresInteraction = requiresInteraction
        self.shapeType = shapeType
        self.targetTab = targetTab
    }
}

// MARK: - FTUE Tour Definition
struct FtueTourDefinition {
    static let steps: [FtueStep] = [
        FtueStep(
            key: .searchBar,
            title: "DESTINATION & ROUTE SEARCH",
            description: "Search any destination, address, or POI to calculate fast motorcycle routes with real-time turn guidance.",
            actionHint: "Tap the search bar to test destination entry",
            requiresInteraction: true,
            shapeType: .cutCorner,
            targetTab: "navigation"
        ),
        FtueStep(
            key: .squadButton,
            title: "LIVE SQUAD TRACKING",
            description: "Ride together in real-time. Scan QR codes or enter a squad code to track buddies on map with live speed badges & straggler alerts.",
            actionHint: "Tap the Squad Beacon button to open radar",
            requiresInteraction: true,
            shapeType: .cutCorner,
            targetTab: "navigation"
        ),
        FtueStep(
            key: .mapModeButton,
            title: "MAP CAMERA PERSPECTIVES",
            description: "Quickly toggle camera viewports between North-Up overview, dynamic heading motorcycle chase, and 3D terrain tilt.",
            actionHint: "Tap to cycle camera perspectives",
            requiresInteraction: true,
            shapeType: .cutCorner,
            targetTab: "navigation"
        ),
        FtueStep(
            key: .ridesTab,
            title: "RIDES & GPX TRAILS",
            description: "Access automatic trip recordings, export/import GPX tracks, and compete on riding segment leaderboards.",
            actionHint: "Tap the RIDES tab in the bottom bar",
            requiresInteraction: true,
            shapeType: .roundedRect,
            targetTab: "navigation"
        ),
        FtueStep(
            key: .dashboardTab,
            title: "KTM BLUETOOTH & TFT MIRROR",
            description: "Pair your KTM motorcycle over BLE to mirror turn-by-turn navigation arrows directly onto your bike's TFT dashboard screen.",
            actionHint: "Tap DASH to complete your guided tour",
            requiresInteraction: false,
            shapeType: .roundedRect,
            targetTab: "dashboard"
        )
    ]
}

// MARK: - PreferenceKey for Target Coordinates
struct FtueTargetData: Equatable {
    let key: FtueStepKey
    let bounds: CGRect
    let shapeType: FtueShapeType
}

struct FtueTargetPreferenceKey: PreferenceKey {
    static var defaultValue: [FtueStepKey: FtueTargetData] = [:]

    static func reduce(value: inout [FtueStepKey: FtueTargetData], nextValue: () -> [FtueStepKey: FtueTargetData]) {
        value.merge(nextValue(), uniquingKeysWith: { _, new in new })
    }
}
