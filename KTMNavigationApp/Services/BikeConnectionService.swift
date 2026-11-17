import Foundation
import Combine
import os.log

/// Service controller linking BLE connectivity and Navigation state with automatic ride recording.
///
/// On iOS, background connectivity is driven by CoreBluetooth central state restoration and
/// continuous background location updates. This manager ensures that rides are automatically
/// recorded during motorcycle connection and navigation sessions, absorbing transient BLE flaps.
@MainActor
final class BikeConnectionService: ObservableObject {
    static let shared = BikeConnectionService()
    
    private let bleConnectionManager = BLEConnectionManager.shared
    private let navigationEngine = NavigationEngine.shared
    private let rideRecorder = RideRecorder.shared
    private var cancellables = Set<AnyCancellable>()
    private let logger = Logger(subsystem: "com.ktmnav.ios", category: "BikeConnectionService")
    
    private var stopRecordingTask: Task<Void, Never>?
    private var hasHadActiveSession = false
    
    private init() {
        setupSubscriptions()
    }
    
    private func setupSubscriptions() {
        // Monitor both BLE connection state and Navigation state
        Publishers.CombineLatest(bleConnectionManager.$connectionState, navigationEngine.$navState)
            .receive(on: RunLoop.main)
            .sink { [weak self] connState, navState in
                self?.handleStateChange(connState: connState, navState: navState)
            }
            .store(in: &cancellables)
    }
    
    private func handleStateChange(connState: ConnectionState, navState: NavigationEngine.NavState) {
        let isConnected = connState.isConnected
        let isNavigating = (navState == .navigating || navState == .started || navState == .rerouting)
        
        if isConnected || isNavigating {
            hasHadActiveSession = true
        }
        
        if isConnected || isNavigating {
            // Cancel any pending auto-stop — session is active again
            stopRecordingTask?.cancel()
            stopRecordingTask = nil
            
            if !rideRecorder.isRecording {
                logger.info("[SERVICE] Auto-starting ride recording: isConnected=\(isConnected), isNavigating=\(isNavigating)")
                _ = rideRecorder.startRecording(deviceMac: bleConnectionManager.bikeModel)
            }
        } else if rideRecorder.isRecording && hasHadActiveSession {
            // Schedule delayed auto-stop (120s debounce like Android to absorb transient disconnects / nav flaps / fuel pump stops)
            if stopRecordingTask == nil {
                logger.info("[SERVICE] Scheduling delayed auto-stop (120s debounce)")
                stopRecordingTask = Task { @MainActor in
                    try? await Task.sleep(nanoseconds: 120_000_000_000)
                    guard !Task.isCancelled else { return }
                    if self.rideRecorder.isRecording {
                        let currentConnected = self.bleConnectionManager.connectionState.isConnected
                        let currentNav = self.navigationEngine.navState != .idle
                        if !currentConnected && !currentNav {
                            self.logger.info("[SERVICE] Auto-stopping ride recording after 120s debounce elapsed")
                            _ = self.rideRecorder.stopRecording()
                        }
                    }
                    self.stopRecordingTask = nil
                }
            }
        }
    }
    
    func startService() {
        logger.info("Initializing BikeConnectionService operations")
        _ = BLEConnectionManager.shared
        _ = RideRecorder.shared
    }
    
    func stopService() {
        logger.info("Stopping BikeConnectionService operations")
        stopRecordingTask?.cancel()
        stopRecordingTask = nil
        bleConnectionManager.disconnect()
    }
}
