import Foundation

/// 2-byte navigation state written to characteristic 0703.
///
/// Byte layout:
///   Byte 0 = Navigation state (enum value)
///   Byte 1 = Source
///
/// States: Idle(0), Navigating(1), Arrived(2), Rerouting(3), RouteStarted(4), RouteStopped(5)
struct NavigationStateData {
    enum State: UInt8 {
        case idle = 0
        case navigating = 1
        case arrived = 2
        case rerouting = 3
        case routeStarted = 4
        case routeStopped = 5
    }
    
    enum Source: UInt8 {
        case none = 0
        case phone = 1
        case tft = 2
    }
    
    let state: State
    let source: Source
    
    var data: Data {
        Data([state.rawValue, source.rawValue])
    }
    
    // ─── Factory Methods ─────────────────────────────────────────────
    
    static func idle() -> NavigationStateData {
        NavigationStateData(state: .idle, source: .none)
    }
    
    static func navigating() -> NavigationStateData {
        NavigationStateData(state: .navigating, source: .phone)
    }
    
    static func arrived() -> NavigationStateData {
        NavigationStateData(state: .arrived, source: .phone)
    }
    
    static func rerouting() -> NavigationStateData {
        NavigationStateData(state: .rerouting, source: .phone)
    }
    
    static func routeStarted() -> NavigationStateData {
        NavigationStateData(state: .routeStarted, source: .phone)
    }
    
    static func routeStopped() -> NavigationStateData {
        NavigationStateData(state: .routeStopped, source: .phone)
    }
    
    // ─── Decode from received bytes ──────────────────────────────────
    
    static func decode(from data: Data) -> NavigationStateData? {
        guard data.count >= 2,
              let state = State(rawValue: data[0]),
              let source = Source(rawValue: data[1]) else { return nil }
        return NavigationStateData(state: state, source: source)
    }
}
