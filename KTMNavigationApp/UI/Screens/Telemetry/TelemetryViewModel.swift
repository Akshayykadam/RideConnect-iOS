import Foundation
import Combine

@MainActor
final class TelemetryViewModel: ObservableObject {
    @Published var rpm = 0
    @Published var voltage: Float = 0.0
    @Published var speed: Float = 0.0
    @Published var gear = -1
    @Published var coolantTemp: Float = 0.0
    @Published var odometer: Float = 0.0
    @Published var isStreaming = false
    
    private let telemetryManager = TelemetryManager.shared
    private var cancellables = Set<AnyCancellable>()
    
    init() {
        telemetryManager.$telemetryState
            .receive(on: RunLoop.main)
            .sink { [weak self] state in
                self?.rpm = state.rpm
                self?.voltage = state.voltage
                self?.speed = state.speed
                self?.gear = state.gear
                self?.coolantTemp = state.coolantTemp
                self?.odometer = state.odometer
                self?.isStreaming = state.isStreaming
            }
            .store(in: &cancellables)
    }
}
