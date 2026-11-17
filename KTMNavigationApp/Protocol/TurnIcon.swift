import Foundation

/// Turn icon codes for the KTM TFT dashboard.
/// Written to characteristic 0704 (TURN_ICON).
/// Values 0-25: Standard maneuvers
/// Values 26-41: Roundabout RHT (counter-clockwise, Europe/Americas)
/// Values 42-57: Roundabout LHT (clockwise, India/UK/Australia)
enum TurnIcon: Int, CaseIterable, Codable {
    // ─── Standard Maneuvers ──────────────────────────────────────────
    case none = 0
    case laneStraight = 1
    case goStraight = 2
    case uturnRight = 3
    case uturnLeft = 4
    case keepRight = 5
    // 6 is unused
    case turnRight = 7
    case exitRight = 8
    case forkThreeWay = 9
    case keepLeft = 10
    // 11 is unused
    case turnLeft = 12
    case sharpLeft = 13
    case laneForkLeft = 14
    case laneForkRightExit = 15
    case laneForkRight = 16
    case laneForkLeftTriangle = 17
    case laneStraightMarkers = 18
    case laneStraightTriangle = 19
    case start = 20
    case end = 21
    case ferry = 22
    case uturnLeftZigzag = 23
    case headTo = 24
    case switchLane = 25
    
    // ─── Roundabouts: Right-Hand Traffic (RHT) ──────────────────────
    case roundaboutRhtExit1 = 26
    case roundaboutRhtExit2 = 27
    case roundaboutRhtExit3 = 28
    case roundaboutRhtExit4 = 29
    case roundaboutRhtExit5 = 30
    case roundaboutRhtExit6 = 31
    case roundaboutRhtExit7 = 32
    case roundaboutRhtExit8 = 33
    case roundaboutRhtExit9 = 34
    case roundaboutRhtExit10 = 35
    case roundaboutRhtExit11 = 36
    case roundaboutRhtExit12 = 37
    case roundaboutRhtExit13 = 38
    case roundaboutRhtExit14 = 39
    case roundaboutRhtExit15 = 40
    case roundaboutRhtExit16 = 41
    
    // ─── Roundabouts: Left-Hand Traffic (LHT) ───────────────────────
    case roundaboutLhtExit1 = 42
    case roundaboutLhtExit2 = 43
    case roundaboutLhtExit3 = 44
    case roundaboutLhtExit4 = 45
    case roundaboutLhtExit5 = 46
    case roundaboutLhtExit6 = 47
    case roundaboutLhtExit7 = 48
    case roundaboutLhtExit8 = 49
    case roundaboutLhtExit9 = 50
    case roundaboutLhtExit10 = 51
    case roundaboutLhtExit11 = 52
    case roundaboutLhtExit12 = 53
    case roundaboutLhtExit13 = 54
    case roundaboutLhtExit14 = 55
    case roundaboutLhtExit15 = 56
    case roundaboutLhtExit16 = 57
    
    var description: String {
        switch self {
        case .none: return "No icon"
        case .laneStraight: return "Stay in lane, go straight"
        case .goStraight: return "Continue straight"
        case .uturnRight: return "U-turn right"
        case .uturnLeft: return "U-turn left"
        case .keepRight: return "Keep right"
        case .turnRight: return "Turn right"
        case .exitRight: return "Exit right"
        case .forkThreeWay: return "Three-way fork"
        case .keepLeft: return "Keep left"
        case .turnLeft: return "Turn left"
        case .sharpLeft: return "Sharp left"
        case .laneForkLeft: return "Highway fork left"
        case .laneForkRightExit: return "Highway fork exit right"
        case .laneForkRight: return "Highway fork right"
        case .laneForkLeftTriangle: return "Highway fork left (triangle)"
        case .laneStraightMarkers: return "Stay straight (A-frame)"
        case .laneStraightTriangle: return "Stay straight (triangle)"
        case .start: return "Navigation start"
        case .end: return "Destination reached"
        case .ferry: return "Take ferry"
        case .uturnLeftZigzag: return "U-turn left (alt)"
        case .headTo: return "Head toward destination"
        case .switchLane: return "Switch lane / merge"
        default:
            if let exit = Self.roundaboutExitNumber(code: rawValue) {
                let traffic = Self.isRoundaboutRht(code: rawValue) ? "RHT" : "LHT"
                return "Roundabout \(traffic) - Exit \(exit)"
            }
            return "Unknown"
        }
    }
    
    /// SF Symbol name for UI display
    var sfSymbolName: String {
        switch self {
        case .none: return "circle.slash"
        case .goStraight, .laneStraight, .laneStraightMarkers, .laneStraightTriangle: return "arrow.up"
        case .turnRight, .exitRight: return "arrow.turn.up.right"
        case .turnLeft, .sharpLeft: return "arrow.turn.up.left"
        case .keepRight, .laneForkRight, .laneForkRightExit: return "arrow.up.right"
        case .keepLeft, .laneForkLeft, .laneForkLeftTriangle: return "arrow.up.left"
        case .uturnRight: return "arrow.uturn.right"
        case .uturnLeft, .uturnLeftZigzag: return "arrow.uturn.left"
        case .start: return "flag.fill"
        case .end: return "mappin.and.ellipse"
        case .ferry: return "ferry.fill"
        case .headTo: return "location.north.fill"
        case .switchLane: return "arrow.left.arrow.right"
        case .forkThreeWay: return "arrow.triangle.branch"
        default:
            if Self.isRoundabout(code: rawValue) { return "arrow.triangle.2.circlepath" }
            return "questionmark.circle"
        }
    }
    
    static func fromCode(_ code: Int) -> TurnIcon {
        TurnIcon(rawValue: code) ?? .none
    }
    
    static func isRoundaboutRht(code: Int) -> Bool { code >= 26 && code <= 41 }
    static func isRoundaboutLht(code: Int) -> Bool { code >= 42 && code <= 57 }
    static func isRoundabout(code: Int) -> Bool { isRoundaboutRht(code: code) || isRoundaboutLht(code: code) }
    
    static func roundaboutExitNumber(code: Int) -> Int? {
        if isRoundaboutRht(code: code) { return code - 25 }
        if isRoundaboutLht(code: code) { return code - 41 }
        return nil
    }
    
    static func exitNumberToSector(_ exitNumber: Int) -> Int {
        switch exitNumber {
        case 1: return 4
        case 2: return 8
        case 3: return 12
        case 4: return 16
        default: return max(1, min(16, exitNumber * 4))
        }
    }
    
    static func forRoundabout(exitNumber: Int, isLht: Bool = true) -> TurnIcon {
        let sector = exitNumberToSector(exitNumber)
        let code = isLht ? (41 + sector) : (25 + sector)
        return fromCode(code)
    }
    
    /// Returns the appropriate TurnIcon for a roundabout given a precise angle in degrees (0-360°).
    static func forRoundaboutAngle(angleDegrees: Double, isLht: Bool = true) -> TurnIcon {
        let normalized = ((angleDegrees.truncatingRemainder(dividingBy: 360.0)) + 360.0).truncatingRemainder(dividingBy: 360.0)
        let sector = max(1, min(16, Int(round((normalized / 360.0) * 16.0))))
        let code = isLht ? (41 + sector) : (25 + sector)
        return fromCode(code)
    }
    
    /// Returns the horizontally inverted (mirrored) TurnIcon.
    /// Used for KTM TFT dashboards (e.g. TFT SW 4.1 or Gen 2 hardware) where left and right icons are rendered in reverse.
    var inverted: TurnIcon {
        switch self {
        case .turnRight: return .turnLeft
        case .turnLeft: return .turnRight
        case .keepRight: return .keepLeft
        case .keepLeft: return .keepRight
        case .sharpLeft: return .turnRight
        case .uturnRight: return .uturnLeft
        case .uturnLeft, .uturnLeftZigzag: return .uturnRight
        case .laneForkRight: return .laneForkLeft
        case .laneForkLeft, .laneForkLeftTriangle: return .laneForkRight
        case .laneForkRightExit: return .laneForkLeft
        case .exitRight: return .turnLeft
        default:
            if Self.isRoundabout(code: rawValue) {
                let isLht = Self.isRoundaboutLht(code: rawValue)
                if let sector = Self.roundaboutExitNumber(code: rawValue) {
                    // Mirror sector horizontally across vertical 12-to-6 axis (16 sectors: 16 - sector)
                    var mirrored = (16 - sector + 16) % 16
                    if mirrored == 0 { mirrored = 16 }
                    let code = isLht ? (41 + mirrored) : (25 + mirrored)
                    return Self.fromCode(code)
                }
            }
            return self
        }
    }
}
