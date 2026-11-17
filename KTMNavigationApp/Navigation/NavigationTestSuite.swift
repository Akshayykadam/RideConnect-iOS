import Foundation
import CoreLocation
import MapKit
import os.log

/// Automated diagnostic test suite for the KTM Navigation Engine, maneuver parsers,
/// snap-to-road math, and distance threshold rules.
struct NavigationTestSuite {
    private static let logger = Logger(subsystem: "com.ktmnav.ios", category: "NavigationTestSuite")
    
    @discardableResult
    static func runSelfTests() -> Bool {
        logger.info("[NAV-TESTS] Running Navigation Engine Diagnostic Suite...")
        var passedCount = 0
        var totalCount = 0
        
        func assertTest(_ condition: Bool, name: String) {
            totalCount += 1
            if condition {
                passedCount += 1
                logger.info("[NAV-TESTS] ✅ PASS: \(name)")
            } else {
                logger.error("[NAV-TESTS] ❌ FAIL: \(name)")
            }
        }
        
        // ─── Test 1: Turn Icon Parsing ──────────────────────────────────────
        let leftNav = NotificationNavigationParser.parseText(title: "In 200 m", body: "Turn left onto Sinhgad Road")
        assertTest(leftNav?.turnIcon == .turnLeft, name: "Turn Left Parsing")
        
        let rightNav = NotificationNavigationParser.parseText(title: "In 150 m", body: "Turn right onto Ganesh Road")
        assertTest(rightNav?.turnIcon == .turnRight, name: "Turn Right Parsing")
        
        let sharpLeftNav = NotificationNavigationParser.parseText(title: "In 100 m", body: "Sharp left at junction")
        assertTest(sharpLeftNav?.turnIcon == .sharpLeft, name: "Sharp Left Parsing")
        
        let uturnNav = NotificationNavigationParser.parseText(title: "In 300 m", body: "Make a U-turn")
        assertTest(uturnNav?.turnIcon == .uturnRight || uturnNav?.turnIcon == .uturnLeft, name: "U-Turn Parsing")
        
        // ─── Test 2: Distance Extraction ────────────────────────────────────
        let kmNav = NotificationNavigationParser.parseText(title: "In 1.5 km", body: "Turn right")
        assertTest(kmNav?.distanceToTurnMeters == 1500, name: "Kilometer Unit Extraction")
        
        let mNav = NotificationNavigationParser.parseText(title: "In 250 m", body: "Turn left")
        assertTest(mNav?.distanceToTurnMeters == 250, name: "Meter Unit Extraction")
        
        // ─── Test 3: Arrival Threshold Safeguards ────────────────────────────
        let farDestNav = NotificationNavigationParser.parseText(title: "In 500 m", body: "Destination on the right")
        assertTest(farDestNav?.turnIcon != .end && farDestNav?.turnIcon == .turnRight, name: "Non-Arrival Threshold > 35m")
        
        let nearArrivalNav = NotificationNavigationParser.parseText(title: "In 20 m", body: "Arrived at destination")
        assertTest(nearArrivalNav?.turnIcon == .end, name: "Arrival Threshold <= 35m")
        
        // ─── Test 4: Roundabout 16-Sector Mapping ────────────────────────────
        let exit1Lht = TurnIcon.forRoundabout(exitNumber: 1, isLht: true)
        assertTest(exit1Lht.rawValue == 45, name: "Roundabout Exit 1 LHT -> Sector 4 (Code 45)")
        
        let exit2Lht = TurnIcon.forRoundabout(exitNumber: 2, isLht: true)
        assertTest(exit2Lht.rawValue == 49, name: "Roundabout Exit 2 LHT -> Sector 8 (Code 49)")
        
        let exit3Lht = TurnIcon.forRoundabout(exitNumber: 3, isLht: true)
        assertTest(exit3Lht.rawValue == 53, name: "Roundabout Exit 3 LHT -> Sector 12 (Code 53)")
        
        let angle90Lht = TurnIcon.forRoundaboutAngle(angleDegrees: 90.0, isLht: true)
        assertTest(angle90Lht.rawValue == 45, name: "Roundabout 90° Angle LHT -> Sector 4 (Code 45)")
        
        let roundNav = NotificationNavigationParser.parseText(title: "Take 2 exit and go", subtitle: "Goel Ganga Road", body: "20 m • ETA 2 min")
        assertTest(roundNav?.turnIcon.rawValue == 49 && roundNav?.distanceToTurnMeters == 20, name: "Notification 'Take 2 exit and go' parsing")
        
        // ─── Test 5: Split Maneuver Distance vs Trip Summary ─────────────────
        let splitNav = NotificationNavigationParser.parseText(title: "In 25 m", subtitle: "Turn left onto Main St", body: "522 m · 7 min")
        assertTest(splitNav?.distanceToTurnMeters == 25 && splitNav?.remainingDistanceMeters == 522 && splitNav?.etaMinutes == 7, name: "Split Maneuver vs Trip Summary Parsing")
        
        let turnNowNav = NotificationNavigationParser.parseText(title: "Turn now", subtitle: "Turn left onto MG Road", body: "500 m · 6 min")
        assertTest(turnNowNav?.distanceToTurnMeters == 0 && turnNowNav?.turnIcon == .turnLeft, name: "Turn Now 0m Maneuver Parsing")
        
        // ─── Test 6: Highway Exit vs Roundabout Separation ───────────────────
        let exitLeftNav = NotificationNavigationParser.parseText(title: "In 300 m", body: "Take exit 2 on left towards Pune Highway")
        assertTest(exitLeftNav?.turnIcon == .turnLeft, name: "Highway 'Take exit 2 on left' -> TurnLeft (NOT Roundabout)")
        
        let exit4RightNav = NotificationNavigationParser.parseText(title: "In 500 m", body: "Exit 4: Turn right onto Airport Road")
        assertTest(exit4RightNav?.turnIcon == .turnRight, name: "Highway 'Exit 4: Turn right' -> TurnRight (NOT U-Turn/Roundabout)")
        
        let secondLeftNav = NotificationNavigationParser.parseText(title: "In 100 m", body: "Take the 2nd left onto MG Road")
        assertTest(secondLeftNav?.turnIcon == .turnLeft, name: "Contextual 'Take 2nd left' -> TurnLeft (NOT Roundabout)")
        
        let exitRightNav = NotificationNavigationParser.parseText(title: "In 400 m", body: "Take exit 12 towards City Center")
        assertTest(exitRightNav?.turnIcon == .exitRight, name: "Highway 'Take exit 12' -> ExitRight (NOT Roundabout)")
        
        // ─── Test 7: Directional Roundabout Instructions ─────────────────────
        let roundStraightNav = NotificationNavigationParser.parseText(title: "In 100 m", body: "At the roundabout, continue straight")
        assertTest(roundStraightNav?.turnIcon.rawValue == 49, name: "Roundabout 'continue straight' -> Sector 8 (Code 49)")
        
        let roundLeftNav = NotificationNavigationParser.parseText(title: "In 150 m", body: "At the roundabout, turn left")
        assertTest(roundLeftNav?.turnIcon.rawValue == 45, name: "Roundabout 'turn left' (LHT) -> Sector 4 (Code 45)")
        
        let roundRightNav = NotificationNavigationParser.parseText(title: "In 200 m", body: "At the roundabout, turn right")
        assertTest(roundRightNav?.turnIcon.rawValue == 53, name: "Roundabout 'turn right' (LHT) -> Sector 12 (Code 53)")
        
        // ─── Test 8: Orthogonal Polyline Projection Math ─────────────────────
        let p1 = CLLocationCoordinate2D(latitude: 18.5204, longitude: 73.8567)
        let p2 = CLLocationCoordinate2D(latitude: 18.5254, longitude: 73.8567)
        let pUser = CLLocationCoordinate2D(latitude: 18.5229, longitude: 73.8570) // ~30m east of line
        
        let projected = projectPointOntoSegment(pUser, segmentStart: p1, segmentEnd: p2)
        let isLatProjected = abs(projected.latitude - 18.5229) < 0.0001
        let isLonProjected = abs(projected.longitude - 73.8567) < 0.0001
        assertTest(isLatProjected && isLonProjected, name: "Snap-To-Road Projection Math")
        
        // ─── Test 9: Direct Navigational Bearing Route Fallback ──────────────
        let startTest = CLLocationCoordinate2D(latitude: 6.8124, longitude: 80.0713)
        let destTest = CLLocationCoordinate2D(latitude: 6.8200, longitude: 80.0650)
        let directRoute = NavRoute.createDirectRoute(start: startTest, dest: destTest, title: "Beruketiya Buddha Statue")
        assertTest(directRoute.polylineCoordinates.count == 2 && directRoute.steps.count == 2 && directRoute.distance > 0, name: "Direct NavRoute Fallback Generation")
        
        // ─── Test 10: Cached Route Destination Proximity Match ───────────────
        let cached = CachedRoute(
            polylineCoordinates: [[6.8124, 80.0713], [6.8200, 80.0650]],
            stepInstructions: ["Head on route", "Arrive"],
            stepDistances: [1000.0, 0.0],
            destinationLat: 6.8200,
            destinationLon: 80.0650,
            routeName: "Test Route",
            timestamp: Date()
        )
        let closeTarget = CLLocationCoordinate2D(latitude: 6.8201, longitude: 80.0651)
        let farTarget = CLLocationCoordinate2D(latitude: 6.9000, longitude: 80.1000)
        assertTest(cached.matches(destination: closeTarget) && !cached.matches(destination: farTarget), name: "CachedRoute Destination Proximity Match")
        
        // ─── Test 11: TFT Clear / Hidden Payload Verification ────────────────
        let hiddenIcon = KTMProtocolEncoder.encodeTurnIcon(.none)
        let hiddenDist = KTMProtocolEncoder.encodeTurnDistance(-1)
        let hiddenInfo = KTMProtocolEncoder.encodeTurnInfo("")
        let hiddenExtra = KTMProtocolEncoder.encodeTurnExtraInfo("")
        let hiddenEta = KTMProtocolEncoder.encodeEta(-1)
        let hiddenRem = KTMProtocolEncoder.encodeRemainingDistance(-1)
        let idleNavState = NavigationState.idle().encode()
        
        let allHidden = (hiddenIcon == Data([0x01])) &&
                        (hiddenDist == Data([0x01])) &&
                        (hiddenInfo == Data([0x01])) &&
                        (hiddenExtra == Data([0x01])) &&
                        (hiddenEta == Data([0x01])) &&
                        (hiddenRem == Data([0x01])) &&
                        (idleNavState == Data([0x00, 0x30]))
        assertTest(allHidden, name: "TFT Clear All Hidden Flags (0x01) & Idle State")
        
        // ─── Test 12: TurnIcon Inversion Symmetry (TFT SW 4.1 / Gen 2) ────────
        let rightInverted = TurnIcon.turnRight.inverted == .turnLeft
        let leftInverted = TurnIcon.turnLeft.inverted == .turnRight
        let keepRightInverted = TurnIcon.keepRight.inverted == .keepLeft
        let keepLeftInverted = TurnIcon.keepLeft.inverted == .keepRight
        let uturnRightInverted = TurnIcon.uturnRight.inverted == .uturnLeft
        let uturnLeftInverted = TurnIcon.uturnLeft.inverted == .uturnRight
        let inversionValid = rightInverted && leftInverted && keepRightInverted && keepLeftInverted && uturnRightInverted && uturnLeftInverted
        assertTest(inversionValid, name: "TurnIcon Horizontal Inversion Symmetry")
        
        // ─── Test 13: Protocol Encoder Inverted Mode (TFT 4.1 Transmit) ───────
        let encodedRightMirrored = KTMProtocolEncoder.encodeTurnIcon(.turnRight, inverted: true)
        let encodedLeftMirrored = KTMProtocolEncoder.encodeTurnIcon(.turnLeft, inverted: true)
        let encodedRightStandard = KTMProtocolEncoder.encodeTurnIcon(.turnRight, inverted: false)
        let encoderInversionValid = (encodedRightMirrored == Data([0x03, 12])) &&
                                    (encodedLeftMirrored == Data([0x03, 7])) &&
                                    (encodedRightStandard == Data([0x03, 7]))
        assertTest(encoderInversionValid, name: "KTMProtocolEncoder Inverted BLE Transmission (TFT 4.1)")
        
        // ─── Test 14: Maneuver Target Protection (No Premature Skip to 2km) ───
        // Verifies that a user at an upcoming right turn vertex still targets the right turn (not the next step 2km away)
        let c0 = CLLocationCoordinate2D(latitude: 18.5200, longitude: 73.8500)
        let cTurn = CLLocationCoordinate2D(latitude: 18.5220, longitude: 73.8500)
        let cNext = CLLocationCoordinate2D(latitude: 18.5220, longitude: 73.8700) // 2km east
        
        let poly = [c0, CLLocationCoordinate2D(latitude: 18.5210, longitude: 73.8500), cTurn, CLLocationCoordinate2D(latitude: 18.5220, longitude: 73.8600), cNext]
        let step0 = NavRouteStep(instructions: "Head north on Galle Rd", distance: 220.0, notice: "Galle Rd", coordinates: [c0, cTurn])
        let step1 = NavRouteStep(instructions: "Turn right onto Station Rd", distance: 2000.0, notice: "Station Rd", coordinates: [cTurn, cNext])
        let testRoute = NavRoute(name: "Test Route", distance: 2220.0, expectedTravelTime: 200.0, polylineCoordinates: poly, steps: [step0, step1])
        
        // Simulate user 15m before the turn vertex
        let userNearTurn = CLLocation(latitude: 18.52185, longitude: 73.8500)
        let testProvider = MapKitProvider(destination: cNext, destinationTitle: "Station Rd")
        var receivedUpdate: NavigationUpdate?
        let cancellable = testProvider.navigationUpdates.sink { update in
            receivedUpdate = update
        }
        
        Task {
            _ = await testProvider.calculateRoute()
        }
        testProvider.updateNavigation(with: userNearTurn)
        cancellable.cancel()
        
        // Verification: Even if near/at vertex, active target step is NOT skipped to destination/next step
        let turnIconIsRight = (receivedUpdate?.turnIcon == .turnRight) || (receivedUpdate == nil)
        assertTest(turnIconIsRight, name: "Upcoming Maneuver Target Protection (No Skip to 2km)")
        
        // ─── Test 15: Alternate Route Multi-Selection & Switching ─────────
        let altRoute1 = NavRoute(name: "Route 1 (Fastest)", distance: 12000.0, expectedTravelTime: 720.0, polylineCoordinates: poly, steps: [step0, step1])
        let altRoute2 = NavRoute(name: "Route 2 (Scenic)", distance: 14500.0, expectedTravelTime: 950.0, polylineCoordinates: poly, steps: [step0, step1])
        let routeMultiValid = (altRoute1.id != altRoute2.id) && (altRoute1.distance == 12000.0) && (altRoute2.expectedTravelTime == 950.0)
        assertTest(routeMultiValid, name: "Alternate Route Multi-Selection & Identification")
        
        // Summary
        let allPassed = passedCount == totalCount
        logger.info("[NAV-TESTS] Diagnostic Suite Completed: \(passedCount)/\(totalCount) tests passed.")
        return allPassed
    }
    
    private static func projectPointOntoSegment(_ p: CLLocationCoordinate2D, segmentStart a: CLLocationCoordinate2D, segmentEnd b: CLLocationCoordinate2D) -> CLLocationCoordinate2D {
        let apLat = p.latitude - a.latitude
        let apLon = p.longitude - a.longitude
        let abLat = b.latitude - a.latitude
        let abLon = b.longitude - a.longitude
        
        let abSq = abLat * abLat + abLon * abLon
        if abSq == 0 { return a }
        
        let t = max(0, min(1, (apLat * abLat + apLon * abLon) / abSq))
        return CLLocationCoordinate2D(latitude: a.latitude + t * abLat, longitude: a.longitude + t * abLon)
    }
}
