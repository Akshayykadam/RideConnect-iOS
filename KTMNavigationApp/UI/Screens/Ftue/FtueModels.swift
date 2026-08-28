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
    let titleKey: String
    let descKey: String
    let hintKey: String
    let requiresInteraction: Bool
    let shapeType: FtueShapeType
    let targetTab: String // "navigation", "dashboard", etc.

    var title: String { KTMString(titleKey) }
    var description: String { KTMString(descKey) }
    var actionHint: String { KTMString(hintKey) }

    init(
        key: FtueStepKey,
        titleKey: String,
        descKey: String,
        hintKey: String,
        requiresInteraction: Bool = true,
        shapeType: FtueShapeType = .roundedRect,
        targetTab: String = "navigation"
    ) {
        self.id = key.rawValue
        self.key = key
        self.titleKey = titleKey
        self.descKey = descKey
        self.hintKey = hintKey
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
            titleKey: "ftue_step1_title",
            descKey: "ftue_step1_desc",
            hintKey: "ftue_step1_hint",
            requiresInteraction: true,
            shapeType: .cutCorner,
            targetTab: "navigation"
        ),
        FtueStep(
            key: .squadButton,
            titleKey: "ftue_step2_title",
            descKey: "ftue_step2_desc",
            hintKey: "ftue_step2_hint",
            requiresInteraction: true,
            shapeType: .cutCorner,
            targetTab: "navigation"
        ),
        FtueStep(
            key: .mapModeButton,
            titleKey: "ftue_step3_title",
            descKey: "ftue_step3_desc",
            hintKey: "ftue_step3_hint",
            requiresInteraction: true,
            shapeType: .cutCorner,
            targetTab: "navigation"
        ),
        FtueStep(
            key: .ridesTab,
            titleKey: "ftue_step4_title",
            descKey: "ftue_step4_desc",
            hintKey: "ftue_step4_hint",
            requiresInteraction: true,
            shapeType: .roundedRect,
            targetTab: "navigation"
        ),
        FtueStep(
            key: .dashboardTab,
            titleKey: "ftue_step5_title",
            descKey: "ftue_step5_desc",
            hintKey: "ftue_step5_hint",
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
