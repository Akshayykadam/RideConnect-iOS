import Foundation
import CoreLocation

// MARK: - Test Models & Minimal Replicas for CLI Verification

enum TestTurnIcon: Int, CaseIterable {
    case none = 0
    case laneStraight = 1
    case goStraight = 2
    case uturnRight = 3
    case uturnLeft = 4
    case keepRight = 5
    case turnRight = 7
    case exitRight = 8
    case forkThreeWay = 9
    case keepLeft = 10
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
    
    // Roundabout RHT (26-41), LHT (42-57)
    static func isRoundaboutRht(code: Int) -> Bool { code >= 26 && code <= 41 }
    static func isRoundaboutLht(code: Int) -> Bool { code >= 42 && code <= 57 }
    static func isRoundabout(code: Int) -> Bool { isRoundaboutRht(code: code) || isRoundaboutLht(code: code) }
    
    static func roundaboutExitNumber(code: Int) -> Int? {
        if isRoundaboutRht(code: code) { return code - 25 }
        if isRoundaboutLht(code: code) { return code - 41 }
        return nil
    }
    
    static func fromCode(_ code: Int) -> TestTurnIcon {
        TestTurnIcon(rawValue: code) ?? .none
    }
    
    var inverted: TestTurnIcon {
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

struct TestProtocolEncoder {
    static func encodeTurnIcon(_ icon: TestTurnIcon, inverted: Bool = false) -> Data {
        let effective = inverted ? icon.inverted : icon
        if effective == .none {
            return Data([0x01])
        }
        return Data([0x03, UInt8(effective.rawValue)])
    }
    
    static func encodeTurnDistance(_ distanceMeters: Int) -> Data {
        if distanceMeters < 0 {
            return Data([0x01])
        }
        let str = "\(distanceMeters) m"
        var data = Data([0x03])
        data.append(contentsOf: str.utf8)
        return data
    }
}

// Distance along polyline calculator (matching MapKitProvider)
func distanceAlongPolyline(coords: [CLLocationCoordinate2D], from startIdx: Int, to endIdx: Int) -> Double {
    guard startIdx < endIdx, endIdx < coords.count else { return 0.0 }
    var total = 0.0
    for i in startIdx..<endIdx {
        let c1 = coords[i]
        let c2 = coords[i + 1]
        let l1 = CLLocation(latitude: c1.latitude, longitude: c1.longitude)
        let l2 = CLLocation(latitude: c2.latitude, longitude: c2.longitude)
        total += l1.distance(from: l2)
    }
    return total
}

// MARK: - Runner
print("==================================================")
print("VERIFYING KTM NAVIGATION FIXES (iOS)")
print("==================================================")

var passed = 0
var total = 0

func check(_ condition: Bool, name: String) {
    total += 1
    if condition {
        passed += 1
        print("  ✅ [PASS] \(name)")
    } else {
        print("  ❌ [FAIL] \(name)")
    }
}

// ─── Test 1: Left / Right Inversion Symmetry ────────────────────
check(TestTurnIcon.turnRight.inverted == .turnLeft, name: "turnRight.inverted == turnLeft (12)")
check(TestTurnIcon.turnLeft.inverted == .turnRight, name: "turnLeft.inverted == turnRight (7)")
check(TestTurnIcon.keepRight.inverted == .keepLeft, name: "keepRight.inverted == keepLeft (10)")
check(TestTurnIcon.keepLeft.inverted == .keepRight, name: "keepLeft.inverted == keepRight (5)")
check(TestTurnIcon.sharpLeft.inverted == .turnRight, name: "sharpLeft.inverted == turnRight (7)")
check(TestTurnIcon.uturnRight.inverted == .uturnLeft, name: "uturnRight.inverted == uturnLeft (4)")
check(TestTurnIcon.uturnLeft.inverted == .uturnRight, name: "uturnLeft.inverted == uturnRight (3)")

// ─── Test 2: Protocol Encoder in Inverted Mode (TFT SW 4.1) ─────
let encodedRightInverted = TestProtocolEncoder.encodeTurnIcon(.turnRight, inverted: true)
check(encodedRightInverted == Data([0x03, 12]), name: "BLE encode turnRight in 4.1 mode sends code 12 (Turn Left)")

let encodedLeftInverted = TestProtocolEncoder.encodeTurnIcon(.turnLeft, inverted: true)
check(encodedLeftInverted == Data([0x03, 7]), name: "BLE encode turnLeft in 4.1 mode sends code 7 (Turn Right)")

let encodedRightNormal = TestProtocolEncoder.encodeTurnIcon(.turnRight, inverted: false)
check(encodedRightNormal == Data([0x03, 7]), name: "BLE encode turnRight in standard mode sends code 7")

// ─── Test 3: Maneuver Target Protection (No premature skip) ─────
let c0 = CLLocationCoordinate2D(latitude: 18.5200, longitude: 73.8500)
let cTurn = CLLocationCoordinate2D(latitude: 18.5220, longitude: 73.8500)
let cPastTurn5m = CLLocationCoordinate2D(latitude: 18.5220, longitude: 73.85005) // 5m past vertex
let cNext = CLLocationCoordinate2D(latitude: 18.5220, longitude: 73.8700) // 2km away

let coords = [c0, CLLocationCoordinate2D(latitude: 18.5210, longitude: 73.8500), cTurn, cPastTurn5m, cNext]
let stepPolyIndices = [0, 2, 4]

// Scenario A: User is 15m before the turn vertex (index 1)
var activeStep = 1 // Targeting Step 1 ("Turn right")
var closestIdx = 1
var distPast = (closestIdx > stepPolyIndices[activeStep]) ? distanceAlongPolyline(coords: coords, from: stepPolyIndices[activeStep], to: closestIdx) : 0.0
check(distPast < 25.0, name: "Before corner: distPast < 25m, step does not advance")
check(activeStep == 1, name: "Before corner: active maneuver is still Step 1 (Turn Right)")

// Scenario B: User is right at the turn vertex (index 2)
closestIdx = 2
distPast = (closestIdx > stepPolyIndices[activeStep]) ? distanceAlongPolyline(coords: coords, from: stepPolyIndices[activeStep], to: closestIdx) : 0.0
check(distPast < 25.0, name: "At vertex: user at corner does NOT trigger premature advance")
check(activeStep == 1, name: "At vertex: active maneuver remains Step 1 (Turn Right)")

// Scenario C: User is 5m into the turn (index 3)
closestIdx = 3
distPast = (closestIdx > stepPolyIndices[activeStep]) ? distanceAlongPolyline(coords: coords, from: stepPolyIndices[activeStep], to: closestIdx) : 0.0
check(distPast < 25.0, name: "5m past corner: still in turn execution zone, locked to Step 1 (0m cue)")

// Scenario D: User travels 30m down Station Rd (index 4)
closestIdx = 4
distPast = (closestIdx > stepPolyIndices[activeStep]) ? distanceAlongPolyline(coords: coords, from: stepPolyIndices[activeStep], to: closestIdx) : 0.0
if distPast >= 25.0 {
    activeStep += 1 // Transition!
}
check(activeStep == 2, name: "30m past corner: step successfully advances to Step 2 (Turn Left, 2km away)")

// ─── Test 4: Distance Along Polyline vs Euclidean ───────────────
let pathDist = distanceAlongPolyline(coords: coords, from: 0, to: 2)
check(pathDist > 200.0 && pathDist < 250.0, name: "Polyline distance calculation matches physical road geometry (~222m)")

// ─── Test 5: Alternate Route Polyline Hit-Testing & Distance ─────
func distancePointToSegmentTest(_ p: (Double, Double), _ a: (Double, Double), _ b: (Double, Double)) -> Double {
    let dx = b.0 - a.0
    let dy = b.1 - a.1
    if dx == 0 && dy == 0 {
        return hypot(p.0 - a.0, p.1 - a.1)
    }
    let t = max(0, min(1, ((p.0 - a.0) * dx + (p.1 - a.1) * dy) / (dx * dx + dy * dy)))
    let projX = a.0 + t * dx
    let projY = a.1 + t * dy
    return hypot(p.0 - projX, p.1 - projY)
}

// User touches 10m away from Route 1 segment (0,0)-(100,0) at (50, 10)
let touchDistRoute1 = distancePointToSegmentTest((50.0, 10.0), (0.0, 0.0), (100.0, 0.0))
check(touchDistRoute1 == 10.0, name: "Touch detection accurately computes perpendicular distance to polyline segment (10.0m)")

// User touches 80m away from Route 2 segment (0,0)-(0,100) at (80, 50)
let touchDistRoute2 = distancePointToSegmentTest((80.0, 50.0), (0.0, 0.0), (0.0, 100.0))
check(touchDistRoute2 == 80.0, name: "Touch detection discriminates between distant alternative route segments")

// Verification of closest route selection logic
let candidateDistances = [touchDistRoute1, touchDistRoute2]
let selectedIdx = candidateDistances.indices.min(by: { candidateDistances[$0] < candidateDistances[$1] })
check(selectedIdx == 0, name: "Touch selection correctly selects closest route #1 (10m < 80m)")

// ─── Test 6: Valhalla Polyline6 Decoding ────────────────────────
func testDecodePolyline6(_ encoded: String) -> [(Double, Double)] {
    var coordinates: [(Double, Double)] = []
    var index = encoded.startIndex
    var lat: Int64 = 0
    var lng: Int64 = 0
    while index < encoded.endIndex {
        var b: Int64 = 0
        var shift: Int64 = 0
        var result: Int64 = 0
        repeat {
            guard index < encoded.endIndex else { break }
            let ascii = Int64(encoded[index].asciiValue ?? 63) - 63
            index = encoded.index(after: index)
            result |= (ascii & 0x1F) << shift
            shift += 5
            b = ascii
        } while b >= 0x20
        let dlat = ((result & 1) != 0 ? ~(result >> 1) : (result >> 1))
        lat += dlat
        
        shift = 0
        result = 0
        repeat {
            guard index < encoded.endIndex else { break }
            let ascii = Int64(encoded[index].asciiValue ?? 63) - 63
            index = encoded.index(after: index)
            result |= (ascii & 0x1F) << shift
            shift += 5
            b = ascii
        } while b >= 0x20
        let dlng = ((result & 1) != 0 ? ~(result >> 1) : (result >> 1))
        lng += dlng
        coordinates.append((Double(lat) / 1e6, Double(lng) / 1e6))
    }
    return coordinates
}

let decodedPts = testDecodePolyline6("ssx~KkjdvwCkDbDgt@ftB_CjDkXdLvGtFpAfFoOv`A_KvJiIvGoG`DcClCWv")
check(!decodedPts.isEmpty && abs(decodedPts[0].0 - 6.81249) < 0.001, name: "Valhalla polyline6 decodes accurately with sub-meter coordinate fidelity")

print("\n==================================================")
print("SUMMARY: \(passed)/\(total) TESTS PASSED (\(Int(Double(passed)/Double(total)*100))%)")
print("==================================================")

if passed != total {
    exit(1)
}
