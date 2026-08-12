import Foundation

/// BLE connection state machine.
///
/// State transitions:
///   Disconnected → Scanning → Connecting → Authenticating → Connected → Syncing → Ready
///
/// Any state can transition back to Disconnected on error/timeout.
enum ConnectionState: Equatable {
    case disconnected
    case bluetoothOff
    case scanning
    case deviceFound(name: String, identifier: String)
    case connecting
    case authenticating
    case connected
    case syncing
    case ready
    case error(message: String)
    
    var displayName: String {
        switch self {
        case .disconnected: return "Disconnected"
        case .bluetoothOff: return "Bluetooth Off"
        case .scanning: return "Scanning"
        case .deviceFound: return "Device Found"
        case .connecting: return "Connecting"
        case .authenticating: return "Authenticating"
        case .connected: return "Connected"
        case .syncing: return "Syncing"
        case .ready: return "Ready"
        case .error: return "Error"
        }
    }
    
    var isConnected: Bool {
        switch self {
        case .connected, .ready, .syncing: return true
        default: return false
        }
    }
    
    var isTerminal: Bool {
        self == .ready
    }
    
    var canWrite: Bool {
        self == .ready
    }
}
