import SwiftUI
import Combine

class FtueManager: ObservableObject {
    static let shared = FtueManager()

    private let keyCompleted = "hasCompletedFtueTour_v2"
    private let keySkipped = "hasSkippedFtueTour_v2"

    @Published var isActive: Bool = false
    @Published var currentStepIndex: Int = 0
    @Published var targetBounds: [FtueStepKey: FtueTargetData] = [:]

    var currentStep: FtueStep? {
        guard isActive, currentStepIndex >= 0, currentStepIndex < FtueTourDefinition.steps.count else {
            return nil
        }
        return FtueTourDefinition.steps[currentStepIndex]
    }

    var totalSteps: Int {
        FtueTourDefinition.steps.count
    }

    var isCompleted: Bool {
        UserDefaults.standard.bool(forKey: keyCompleted)
    }

    var isSkipped: Bool {
        UserDefaults.standard.bool(forKey: keySkipped)
    }

    private init() {}

    func checkAutoStart() {
        if !isCompleted && !isSkipped {
            startTour(force: false)
        }
    }

    func startTour(force: Bool = false) {
        if force || (!isCompleted && !isSkipped) {
            currentStepIndex = 0
            withAnimation(.easeInOut(duration: 0.3)) {
                isActive = true
            }
        }
    }

    func nextStep() {
        if currentStepIndex < totalSteps - 1 {
            withAnimation(.easeInOut(duration: 0.25)) {
                currentStepIndex += 1
            }
        } else {
            completeTour()
        }
    }

    func previousStep() {
        if currentStepIndex > 0 {
            withAnimation(.easeInOut(duration: 0.25)) {
                currentStepIndex -= 1
            }
        }
    }

    func skipTour() {
        UserDefaults.standard.set(true, forKey: keySkipped)
        withAnimation(.easeInOut(duration: 0.3)) {
            isActive = false
        }
    }

    func completeTour() {
        UserDefaults.standard.set(true, forKey: keyCompleted)
        withAnimation(.easeInOut(duration: 0.3)) {
            isActive = false
        }
    }

    func resetTour() {
        UserDefaults.standard.set(false, forKey: keyCompleted)
        UserDefaults.standard.set(false, forKey: keySkipped)
        startTour(force: true)
    }

    func onTargetInteracted(key: FtueStepKey) {
        guard isActive, let step = currentStep, step.key == key else { return }
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        nextStep()
    }

    func updateTargets(_ targets: [FtueStepKey: FtueTargetData]) {
        targetBounds = targets
    }
}
