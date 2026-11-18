import SwiftUI
import Combine

class FtueManager: ObservableObject {
    static let shared = FtueManager()

    @Published var isActive: Bool = false
    @Published var currentStepIndex: Int = 0
    @Published var targetBounds: [FtueStepKey: FtueTargetData] = [:]

    var currentStep: FtueStep? { nil }
    var totalSteps: Int { 0 }
    var isCompleted: Bool { true }
    var isSkipped: Bool { true }

    private init() {
        UserDefaults.standard.set(true, forKey: "hasCompletedFtueTour_v2")
        UserDefaults.standard.set(true, forKey: "hasSkippedFtueTour_v2")
    }

    func checkAutoStart() {}
    func startTour(force: Bool = false) {}
    func nextStep() {}
    func previousStep() {}
    func skipTour() {}
    func completeTour() {}
    func resetTour() {}
    func onTargetInteracted(key: FtueStepKey) {}
    func updateTargets(_ targets: [FtueStepKey: FtueTargetData]) {}
}
