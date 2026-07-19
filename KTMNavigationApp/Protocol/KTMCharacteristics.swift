import Foundation
@preconcurrency import CoreBluetooth
import os.log

/// KTM TFT BLE Characteristic UUID constants.
/// All UUIDs follow the namespace: 71ced1ac-XXXX-44f5-9454-806ff70b3e02
struct KTMCharacteristics {
    private static func uuid(_ shortCode: String) -> CBUUID {
        CBUUID(string: "71ced1ac-\(shortCode)-44f5-9454-806ff70b3e02")
    }
    
    // ─── Dynamic Telemetry UUIDs ─────────────────────────────────────
    private static var _prpcService = uuid("0600")
    private static var _prpcRequest = uuid("0601")
    private static var _prpcResponse = uuid("0602")
    private static var _prpcNotification = uuid("0603")
    
    static var prpcService: CBUUID { _prpcService }
    static var prpcRequest: CBUUID { _prpcRequest }
    static var prpcResponse: CBUUID { _prpcResponse }
    static var prpcNotification: CBUUID { _prpcNotification }
    
    static func updateTelemetryVersion(useV2: Bool) {
        if useV2 {
            _prpcService = uuid("0200")
            _prpcRequest = uuid("0201")
            _prpcResponse = uuid("0202")
            _prpcNotification = uuid("0203")
        } else {
            _prpcService = uuid("0600")
            _prpcRequest = uuid("0601")
            _prpcResponse = uuid("0602")
            _prpcNotification = uuid("0603")
        }
    }
    
    // ─── Service UUIDs ───────────────────────────────────────────────
    static let baseService = uuid("0000")
    static let deviceInfoService = CBUUID(string: "0000180A-0000-1000-8000-00805F9B34FB")
    static let modelNumberString = CBUUID(string: "00002A24-0000-1000-8000-00805F9B34FB")
    static let rcmService = uuid("0100")
    static let mainService = uuid("0700")
    
    // ─── Device Information (000x) ───────────────────────────────────
    static let deviceInfo = uuid("0000")
    static let firmwareVersion = uuid("0001")
    static let bikeCapabilities = uuid("0002")
    
    // ─── Authentication (010x) ───────────────────────────────────────
    static let authHandshake = uuid("0100")
    static let authSession = uuid("0103")
    
    // ─── Vehicle State (060x) ────────────────────────────────────────
    static let tftState = uuid("0600")
    static let dashboardStatus = uuid("0601")
    
    // ─── Navigation Characteristics (070x) ───────────────────────────
    static let navigationService = uuid("0700")
    
    /// 0701 - Bike → Phone: Auth challenge (Indication)
    static let authenticationRequest = uuid("0701")
    /// 0702 - Phone → Bike: Auth response
    static let authenticationReply = uuid("0702")
    /// 0703 - Phone → Bike: Navigation state (2 bytes) [WriteNoResponse]
    static let navigationState = uuid("0703")
    /// 0704 - Phone → Bike: Turn icon [WriteNoResponse]
    static let turnIcon = uuid("0704")
    /// 0705 - Phone → Bike: Turn distance [WriteNoResponse]
    static let turnDistance = uuid("0705")
    /// 0706 - Phone → Bike: Turn extra info [WriteNoResponse]
    static let turnExtraInfo = uuid("0706")
    /// 0707 - Phone → Bike: Turn info [WriteNoResponse]
    static let turnInfo = uuid("0707")
    /// 0708 - Phone → Bike: ETA [WriteNoResponse]
    static let eta = uuid("0708")
    /// 0709 - Phone → Bike: Remaining distance [WriteNoResponse]
    static let remainingDistance = uuid("0709")
    /// 070A - Phone → Bike: Notification forwarding
    static let notification = uuid("070A")
    /// 070B - Bike → Phone: Dashboard commands (Indication)
    static let tbtNavigationRequest = uuid("070B")
    /// 070C - Phone → Bike: Command acknowledgements
    static let tbtNavigationResponse = uuid("070C")
    /// 070D - Bidirectional: Last destination
    static let tbtLastDestination = uuid("070D")
    /// 070E - Bidirectional: Favorites
    static let tbtFavorite = uuid("070E")
    
    // ─── TBT Command Codes ───────────────────────────────────────────
    enum TbtCommand {
        static let startNavigation: UInt8 = 0x01
        static let stopNavigation: UInt8 = 0x02
        static let skipWaypoint: UInt8 = 0x04
        static let volumeUp: UInt8 = 0x10
        static let volumeDown: UInt8 = 0x20
        static let volumeSet: UInt8 = 0x40
        static let mute: UInt8 = 0x80
    }
    
    // ─── TBT Response Codes ──────────────────────────────────────────
    enum TbtResponse {
        static let accepted = 100
        static let success = 200
        static let error = 1
    }
}
