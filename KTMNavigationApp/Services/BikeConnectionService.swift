import Foundation
import Combine
import os.log

/// Background service manager simulation for iOS BLE connections.
///
/// On iOS, there are no long-running daemon services like Android Services. Instead,
/// background connectivity is driven by CBCentralManager state restoration.
/// This class acts as the service controller linking background events with the system.
final class BikeConnectionService: ObservableObject {
    static let shared = BikeConnectionService()
    
    private let bleConnectionManager = BLEConnectionManager.shared
    private var cancellables = Set<AnyCancellable>()
    private let logger = Logger(subsystem: "com.ktmnav.ios", category: "BikeConnectionService")
    
    private init() {
        // Auto-connect trigger monitor
        bleConnectionManager.$connectionState
            .sink { [weak self] state in
                self?.logger.info("Service observed BLE state transition: \(state.displayName)")
            }
            .store(in: &cancellables)
    }
    
    func startService() {
        logger.info("Initializing BikeConnectionService background operations")
        // Trigger initialization of BLE Connection Manager
        _ = BLEConnectionManager.shared
    }
    
    func stopService() {
        logger.info("Stopping BikeConnectionService operations")
        bleConnectionManager.disconnect()
    }
}
