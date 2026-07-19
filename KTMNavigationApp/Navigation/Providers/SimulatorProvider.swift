import Foundation
import Combine

/// Simulator companion navigation provider for testing without GPS signals or bike hardware.
final class SimulatorProvider: NavigationProvider, @unchecked Sendable {
    let name = "Simulator"
    var isActive = false
    
    private let updateSubject = PassthroughSubject<NavigationUpdate, Never>()
    var navigationUpdates: AnyPublisher<NavigationUpdate, Never> {
        updateSubject.eraseToAnyPublisher()
    }
    
    private var timer: Timer?
    private var currentStep = 0
    
    private let simSteps = [
        (TurnIcon.start, "Start route toward highway", 100),
        (TurnIcon.goStraight, "Continue on Mumbai-Pune Highway", 800),
        (TurnIcon.keepLeft, "Keep left at the fork", 450),
        (TurnIcon.turnRight, "Turn right onto Senapati Bapat Road", 120),
        (TurnIcon.roundaboutRhtExit2, "At roundabout take 2nd exit", 300),
        (TurnIcon.end, "Arrive at destination on left", 0)
    ]
    
    func start() async {
        isActive = true
        currentStep = 0
        
        // Start ticking simulator steps every 4 seconds
        DispatchQueue.main.async {
            self.timer = Timer.scheduledTimer(withTimeInterval: 4.0, repeats: true) { [weak self] _ in
                self?.tickStep()
            }
            // Send initial update instantly
            self.tickStep()
        }
    }
    
    func stop() async {
        isActive = false
        timer?.invalidate()
        timer = nil
    }
    
    private func tickStep() {
        guard currentStep < simSteps.count else {
            Task { await stop() }
            return
        }
        
        let step = simSteps[currentStep]
        let update = NavigationUpdate(
            turnIcon: step.0,
            distanceToTurnMeters: step.2,
            turnInstruction: step.1,
            turnExtraInfo: "TFT Simulator Mode",
            etaMinutes: (simSteps.count - currentStep) * 2,
            remainingDistanceMeters: (simSteps.count - currentStep) * 500,
            isActive: true,
            providerName: name
        )
        
        updateSubject.send(update)
        currentStep += 1
    }
}
