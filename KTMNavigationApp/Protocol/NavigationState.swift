import Foundation

/// 2-byte navigation state written to characteristic 0703.
///
/// Payload: 2 bytes
///   Byte 0: bit0 = navigation active, bit1 = visibility flag
///   Byte 1: ASCII state code ('0'=Idle, '1'=RouteStarted, '2'=Navigating, '3'=Rerouting, '4'=Arrived)
struct NavigationState: Equatable {
    static let stateIdle = 0
    static let stateRouteStarted = 1
    static let stateNavigating = 2
    static let stateRerouting = 3
    static let stateArrived = 4

    let isActive: Bool
    let isVisible: Bool
    let stateCode: Int

    var data: Data {
        encode()
    }

    func encode() -> Data {
        let byte0: UInt8 = (isActive ? 1 : 0) | (isVisible ? 2 : 0)
        let byte1: UInt8
        switch stateCode {
        case Self.stateIdle:
            byte1 = 48 // '0'
        case Self.stateRouteStarted:
            byte1 = 49 // '1'
        case Self.stateNavigating:
            byte1 = 50 // '2'
        case Self.stateRerouting:
            byte1 = 51 // '3'
        case Self.stateArrived:
            byte1 = 52 // '4'
        default:
            byte1 = 48
        }
        return Data([byte0, byte1])
    }

    // ─── Factory Methods ─────────────────────────────────────────────

    static func idle() -> NavigationState {
        NavigationState(isActive: false, isVisible: false, stateCode: stateIdle)
    }

    static func routeStarted() -> NavigationState {
        NavigationState(isActive: true, isVisible: true, stateCode: stateRouteStarted)
    }

    static func navigating() -> NavigationState {
        NavigationState(isActive: true, isVisible: true, stateCode: stateNavigating)
    }

    static func rerouting() -> NavigationState {
        NavigationState(isActive: true, isVisible: true, stateCode: stateRerouting)
    }

    static func arrived() -> NavigationState {
        NavigationState(isActive: true, isVisible: true, stateCode: stateArrived)
    }

    static func routeStopped() -> NavigationState {
        idle()
    }

    // ─── Decode from received bytes ──────────────────────────────────

    static func decode(from data: Data) -> NavigationState? {
        guard data.count >= 2 else { return nil }
        let byte0 = data[0]
        let isActive = (byte0 & 0x01) != 0
        let isVisible = (byte0 & 0x02) != 0
        let byte1 = data[1]

        let stateCode: Int
        switch byte1 {
        case 48: stateCode = stateIdle
        case 49: stateCode = stateRouteStarted
        case 50: stateCode = stateNavigating
        case 51: stateCode = stateRerouting
        case 52: stateCode = stateArrived
        default: stateCode = isActive ? stateNavigating : stateIdle
        }

        return NavigationState(isActive: isActive, isVisible: isVisible, stateCode: stateCode)
    }
}

typealias NavigationStateData = NavigationState

