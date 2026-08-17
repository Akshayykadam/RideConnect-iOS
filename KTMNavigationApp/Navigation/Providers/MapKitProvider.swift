import Foundation
import MapKit
import Combine
import CoreLocation

/// Native MapKit Navigation companion provider.
///
/// Computes routes using Apple's MKDirections and generates active turn-by-turn
/// instructions based on live GPS location, streaming updates to the NavigationEngine.
final class MapKitProvider: NSObject, NavigationProvider, ObservableObject {
    let name = "MapKit"
    
    @Published var isActive = false
    
    @Published var routePolylineCoordinates: [CLLocationCoordinate2D] = []
    @Published var remainingPolylineCoordinates: [CLLocationCoordinate2D] = []
    
    private let updateSubject = PassthroughSubject<NavigationUpdate, Never>()
    var navigationUpdates: AnyPublisher<NavigationUpdate, Never> {
        updateSubject.eraseToAnyPublisher()
    }
    
    var destinationCoordinate: CLLocationCoordinate2D?
    var destinationTitle: String?
    var originCoordinate: CLLocationCoordinate2D?
    var originTitle: String?
    private var activeRoute: MKRoute?
    private var currentStepIndex = 0
    private var remainingDistanceMeters = 0
    private var etaMinutes = 0
    private var lastClosestPolylineIndex = 0
    private var stepPolylineIndices: [Int] = []
    private var isCalculatingRoute = false
    private var offRouteCount = 0
    private var lastTrackedStepIdx = -1
    private var minObservedTurnDist = Double.greatestFiniteMagnitude
    
    private let locationManager = CLLocationManager()
    private var cancellables = Set<AnyCancellable>()
    
    init(destination: CLLocationCoordinate2D? = nil, origin: CLLocationCoordinate2D? = nil) {
        self.destinationCoordinate = destination
        self.originCoordinate = origin
        super.init()
        locationManager.delegate = self
        locationManager.desiredAccuracy = kCLLocationAccuracyBestForNavigation
        locationManager.distanceFilter = 5 // Update every 5 meters for tight turn tracking
        locationManager.pausesLocationUpdatesAutomatically = false
    }
    
    func setDestination(_ coordinate: CLLocationCoordinate2D) {
        self.destinationCoordinate = coordinate
    }
    
    func setOrigin(_ coordinate: CLLocationCoordinate2D?) {
        self.originCoordinate = coordinate
    }
    
    @discardableResult
    func calculateRoute() async -> MKRoute? {
        guard let dest = destinationCoordinate else { return nil }
        
        let currentLoc = locationManager.location ?? DeviceSensorProvider.shared.location
        
        let request = MKDirections.Request()
        if let origin = originCoordinate {
            let sourcePlacemark = MKPlacemark(coordinate: origin)
            request.source = MKMapItem(placemark: sourcePlacemark)
        } else if let currentLoc = currentLoc {
            let sourcePlacemark = MKPlacemark(coordinate: currentLoc.coordinate)
            request.source = MKMapItem(placemark: sourcePlacemark)
        } else {
            request.source = MKMapItem.forCurrentLocation()
        }
        
        let destPlacemark = MKPlacemark(coordinate: dest)
        request.destination = MKMapItem(placemark: destPlacemark)
        request.transportType = .automobile
        
        do {
            let directions = MKDirections(request: request)
            let response = try await directions.calculate()
            if let route = response.routes.first {
                self.activeRoute = route
                self.currentStepIndex = 0
                self.lastClosestPolylineIndex = 0
                self.remainingDistanceMeters = Int(route.distance)
                self.etaMinutes = Int(route.expectedTravelTime / 60)
                
                var coords = [CLLocationCoordinate2D](repeating: kCLLocationCoordinate2DInvalid, count: route.polyline.pointCount)
                route.polyline.getCoordinates(&coords, range: NSRange(location: 0, length: route.polyline.pointCount))
                
                var stepIndices: [Int] = []
                var searchIdx = 0
                for step in route.steps {
                    let startCoord = self.stepStartCoordinate(step)
                    var closest = searchIdx
                    var minSqDist = Double.greatestFiniteMagnitude
                    for idx in searchIdx..<coords.count {
                        let dLat = coords[idx].latitude - startCoord.latitude
                        let dLon = coords[idx].longitude - startCoord.longitude
                        let sqDist = dLat * dLat + dLon * dLon
                        if sqDist < minSqDist {
                            minSqDist = sqDist
                            closest = idx
                        }
                    }
                    stepIndices.append(closest)
                    searchIdx = closest
                }
                self.stepPolylineIndices = stepIndices
                
                if let dest = self.destinationCoordinate {
                    RouteCacheManager.shared.saveRoute(
                        polyline: coords,
                        steps: route.steps,
                        destination: dest,
                        name: route.name
                    )
                }
                
                await MainActor.run {
                    self.routePolylineCoordinates = coords
                    self.remainingPolylineCoordinates = coords
                }
                return route
            }
        } catch {
            // Log: print("Failed to calculate route: \(error.localizedDescription)")
        }
        return nil
    }
    
    func start() async {
        guard destinationCoordinate != nil else { return }
        
        await MainActor.run {
            self.isActive = true
        }
        
        locationManager.requestWhenInUseAuthorization()
        
        // Use existing activeRoute if pre-calculated, or calculate immediately
        let route: MKRoute?
        if let existing = activeRoute {
            route = existing
        } else {
            route = await calculateRoute()
        }
        
        if let route = route {
            let auth = locationManager.authorizationStatus
            if auth == .authorizedAlways || auth == .authorizedWhenInUse {
                locationManager.allowsBackgroundLocationUpdates = true
                locationManager.showsBackgroundLocationIndicator = true
            }
            locationManager.startUpdatingLocation()
            
            // Check if Navigation Simulator is enabled in Settings
            let isSimEnabled = UserDefaults.standard.bool(forKey: "enable_nav_simulator")
            if isSimEnabled {
                await MainActor.run {
                    NavigationSimulatorManager.shared.startSimulation(
                        route: route,
                        mapKitProvider: self,
                        polylineCoords: self.routePolylineCoordinates,
                        stepIndices: self.stepPolylineIndices
                    )
                }
            }
            
            // Send initial update immediately so navigation cards display on Map & Dashboard
            let firstMeaningfulStep = route.steps.first(where: { !$0.instructions.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) ?? route.steps.first
            let firstInstruction = (firstMeaningfulStep?.instructions.isEmpty == false) ? firstMeaningfulStep!.instructions : "Follow motorcycle route"
            let firstDist = firstMeaningfulStep.map { Int($0.distance) } ?? Int(route.distance)
            let initialTurnIcon = firstMeaningfulStep.map { self.parseTurnDirection($0.instructions) } ?? TurnIcon.goStraight
            
            let initialUpdate = NavigationUpdate(
                turnIcon: initialTurnIcon,
                distanceToTurnMeters: firstDist > 0 ? firstDist : Int(route.distance),
                turnInstruction: firstInstruction,
                turnExtraInfo: route.name,
                etaMinutes: self.etaMinutes,
                remainingDistanceMeters: self.remainingDistanceMeters,
                isActive: true,
                providerName: self.name
            )
            self.updateSubject.send(initialUpdate)
        } else {
            await stop()
        }
    }
    
    func stop() async {
        await MainActor.run {
            self.isActive = false
            self.locationManager.stopUpdatingLocation()
            self.locationManager.allowsBackgroundLocationUpdates = false
            NavigationSimulatorManager.shared.stopSimulation()
            self.activeRoute = nil
            self.lastTrackedStepIdx = -1
            self.minObservedTurnDist = Double.greatestFiniteMagnitude
        }
    }
    
    /// Resets closest polyline index search position when scrubbed/skipped in Navigation Simulator
    func resetPolylineIndex(to index: Int) {
        guard !routePolylineCoordinates.isEmpty else { return }
        let validIdx = max(0, min(routePolylineCoordinates.count - 1, index))
        self.lastClosestPolylineIndex = validIdx
        let remainingCoords = Array(routePolylineCoordinates[validIdx...])
        Task { @MainActor in
            self.remainingPolylineCoordinates = remainingCoords
        }
    }
    
    private func stepStartCoordinate(_ step: MKRoute.Step) -> CLLocationCoordinate2D {
        if step.polyline.pointCount > 0 {
            return step.polyline.points()[0].coordinate
        }
        return step.polyline.coordinate
    }
    
    func updateNavigation(with location: CLLocation) {
        guard let route = activeRoute else { return }
        
        let locLat = location.coordinate.latitude
        let locLon = location.coordinate.longitude
        let totalCount = routePolylineCoordinates.count
        
        var closestIdx = lastClosestPolylineIndex
        if totalCount > 0 {
            let searchStart = max(0, lastClosestPolylineIndex - 5)
            let searchEnd = min(totalCount - 1, lastClosestPolylineIndex + 150)
            
            var minSqDist = Double.greatestFiniteMagnitude
            
            for idx in searchStart...searchEnd {
                let coord = routePolylineCoordinates[idx]
                let dLat = coord.latitude - locLat
                let dLon = coord.longitude - locLon
                let sqDist = dLat * dLat + dLon * dLon
                if sqDist < minSqDist {
                    minSqDist = sqDist
                    closestIdx = idx
                }
            }
            
            if minSqDist > 0.0001 { // ~100m fallback search
                for (idx, coord) in routePolylineCoordinates.enumerated() {
                    let dLat = coord.latitude - locLat
                    let dLon = coord.longitude - locLon
                    let sqDist = dLat * dLat + dLon * dLon
                    if sqDist < minSqDist {
                        minSqDist = sqDist
                        closestIdx = idx
                    }
                }
            }
            
            if abs(closestIdx - lastClosestPolylineIndex) >= 3 || remainingPolylineCoordinates.isEmpty {
                lastClosestPolylineIndex = closestIdx
                let remainingCoords = Array(routePolylineCoordinates[closestIdx...])
                Task { @MainActor in
                    self.remainingPolylineCoordinates = remainingCoords
                }
            }
            
            let closestCoord = routePolylineCoordinates[closestIdx]
            let closestLoc = CLLocation(latitude: closestCoord.latitude, longitude: closestCoord.longitude)
            let offRouteDistance = location.distance(from: closestLoc)
            
            if offRouteDistance > 75.0 {
                offRouteCount += 1
                if offRouteCount >= 3 && !isCalculatingRoute {
                    offRouteCount = 0
                    isCalculatingRoute = true
                    let rerouteUpdate = NavigationUpdate(
                        turnIcon: .goStraight,
                        distanceToTurnMeters: 0,
                        turnInstruction: "Recalculating route...",
                        turnExtraInfo: "Off Route Rerouting",
                        etaMinutes: etaMinutes,
                        remainingDistanceMeters: remainingDistanceMeters,
                        isActive: true,
                        providerName: name
                    )
                    updateSubject.send(rerouteUpdate)
                    Task {
                        await self.calculateRoute()
                        self.isCalculatingRoute = false
                    }
                    return
                }
            } else {
                offRouteCount = 0
            }
        }
        
        // 1. Calculate remaining distance along route polyline smoothly
        var remainingMeters = 0.0
        if totalCount > 0 {
            let closestCoord = routePolylineCoordinates[closestIdx]
            let closestLoc = CLLocation(latitude: closestCoord.latitude, longitude: closestCoord.longitude)
            remainingMeters += location.distance(from: closestLoc)
            
            if closestIdx < totalCount - 1 {
                for i in closestIdx..<(totalCount - 1) {
                    let c1 = routePolylineCoordinates[i]
                    let c2 = routePolylineCoordinates[i + 1]
                    let l1 = CLLocation(latitude: c1.latitude, longitude: c1.longitude)
                    let l2 = CLLocation(latitude: c2.latitude, longitude: c2.longitude)
                    remainingMeters += l1.distance(from: l2)
                }
            }
        } else {
            remainingMeters = route.distance
        }
        
        let remainingInt = Int(remainingMeters)
        self.remainingDistanceMeters = remainingInt
        
        // 2. Map current user polyline index (closestIdx) to currentStepIndex
        var detectedStepIdx = 0
        if !stepPolylineIndices.isEmpty {
            for i in 0..<stepPolylineIndices.count {
                if closestIdx >= stepPolylineIndices[i] {
                    detectedStepIdx = i
                } else {
                    break
                }
            }
        }
        currentStepIndex = detectedStepIdx
        let currentStep = route.steps[currentStepIndex]
        
        // 3. Target upcoming maneuver step & calculate distance to turn
        let targetStep: MKRoute.Step
        var distanceToTurnMeters = 0.0
        
        if currentStepIndex + 1 < route.steps.count {
            targetStep = route.steps[currentStepIndex + 1]
            let nextStartCoord = stepStartCoordinate(targetStep)
            let nextStepLoc = CLLocation(latitude: nextStartCoord.latitude, longitude: nextStartCoord.longitude)
            distanceToTurnMeters = location.distance(from: nextStepLoc)
        } else {
            targetStep = currentStep
            if let dest = destinationCoordinate {
                let destLoc = CLLocation(latitude: dest.latitude, longitude: dest.longitude)
                distanceToTurnMeters = location.distance(from: destLoc)
            } else {
                distanceToTurnMeters = remainingMeters
            }
        }
        
        // Anti-jitter filtering: prevents small GPS micro-drift from bouncing distance backwards
        if currentStepIndex != lastTrackedStepIdx {
            lastTrackedStepIdx = currentStepIndex
            minObservedTurnDist = distanceToTurnMeters
        } else {
            if distanceToTurnMeters < minObservedTurnDist {
                minObservedTurnDist = distanceToTurnMeters
            } else if distanceToTurnMeters > minObservedTurnDist + 20.0 {
                // Legitimate move away or missed turn
                minObservedTurnDist = distanceToTurnMeters
            } else {
                distanceToTurnMeters = minObservedTurnDist
            }
        }
        
        let quantizedTurnDist = DistanceQuantizer.quantizeTurnDistance(Int(distanceToTurnMeters))
        let quantizedRemaining = DistanceQuantizer.quantizeRemainingDistance(remainingInt)
        self.remainingDistanceMeters = quantizedRemaining
        
        // 4. Update ETA
        let progressRatio = route.distance > 0 ? remainingMeters / route.distance : 0
        let eta = Int((route.expectedTravelTime * progressRatio) / 60)
        self.etaMinutes = eta
        
        // 5. Direct geographic distance check for destination arrival
        let destCoord = destinationCoordinate ?? (routePolylineCoordinates.last ?? stepStartCoordinate(route.steps.last!))
        let destLoc = CLLocation(latitude: destCoord.latitude, longitude: destCoord.longitude)
        let distToDest = location.distance(from: destLoc)
        
        if distToDest <= 35.0 && remainingMeters <= 35.0 {
            let update = NavigationUpdate(
                turnIcon: .end,
                distanceToTurnMeters: 0,
                turnInstruction: "Arrived at destination",
                turnExtraInfo: "Destination Reached",
                etaMinutes: 0,
                remainingDistanceMeters: 0,
                isActive: true,
                providerName: name
            )
            VoiceGuidanceManager.shared.speak(instruction: "Arrived at destination", distanceMeters: 0, isArrival: true)
            updateSubject.send(update)
            return
        }
        
        sendUpdate(targetStep: targetStep, currentStep: currentStep, distance: quantizedTurnDist, remaining: quantizedRemaining, eta: eta)
    }
    
    private func projectPointOntoSegment(_ p: CLLocationCoordinate2D, segmentStart a: CLLocationCoordinate2D, segmentEnd b: CLLocationCoordinate2D) -> CLLocationCoordinate2D {
        let apLat = p.latitude - a.latitude
        let apLon = p.longitude - a.longitude
        let abLat = b.latitude - a.latitude
        let abLon = b.longitude - a.longitude
        
        let abSq = abLat * abLat + abLon * abLon
        if abSq == 0 { return a }
        
        let t = max(0, min(1, (apLat * abLat + apLon * abLon) / abSq))
        return CLLocationCoordinate2D(latitude: a.latitude + t * abLat, longitude: a.longitude + t * abLon)
    }
    
    private func extractRoadName(from instruction: String) -> String? {
        let clean = instruction.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return nil }
        
        let pattern = #"(?:onto|on|towards?|at|into|for|to)\s+([A-Z0-9\s/.-]+)"#
        if let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive),
           let match = regex.firstMatch(in: clean, options: [], range: NSRange(clean.startIndex..., in: clean)),
           let roadRange = Range(match.range(at: 1), in: clean) {
            let candidate = String(clean[roadRange]).trimmingCharacters(in: .whitespacesAndNewlines)
            if !candidate.isEmpty && candidate.count < 32 {
                return candidate
            }
        }
        
        // If string does not contain leading action verbs, it is likely a direct road/place name
        let lower = clean.lowercased()
        let isActionInstruction = lower.hasPrefix("turn") || lower.hasPrefix("take") || lower.hasPrefix("keep") || lower.hasPrefix("head") || lower.hasPrefix("continue") || lower.hasPrefix("slight") || lower.hasPrefix("sharp") || lower.hasPrefix("make") || lower.hasPrefix("bear") || lower.hasPrefix("follow") || lower.hasPrefix("merge")
        
        if !isActionInstruction && clean.count <= 30 {
            return clean
        }
        
        return nil
    }
    
    private func calculateBearing(from start: CLLocationCoordinate2D, to end: CLLocationCoordinate2D) -> Double {
        let lat1 = start.latitude * .pi / 180.0
        let lon1 = start.longitude * .pi / 180.0
        let lat2 = end.latitude * .pi / 180.0
        let lon2 = end.longitude * .pi / 180.0
        
        let dLon = lon2 - lon1
        let y = sin(dLon) * cos(lat2)
        let x = cos(lat1) * sin(lat2) - sin(lat1) * cos(lat2) * cos(dLon)
        let radians = atan2(y, x)
        return (radians * 180.0 / .pi + 360.0).truncatingRemainder(dividingBy: 360.0)
    }
    
    private func stepDirectionBearing(_ step: MKRoute.Step, isTarget: Bool) -> Double? {
        let count = step.polyline.pointCount
        guard count >= 2 else { return nil }
        let points = step.polyline.points()
        if isTarget {
            let endIdx = min(count - 1, 3)
            let start = points[0].coordinate
            let end = points[endIdx].coordinate
            return calculateBearing(from: start, to: end)
        } else {
            let startIdx = max(0, count - 4)
            let start = points[startIdx].coordinate
            let end = points[count - 1].coordinate
            return calculateBearing(from: start, to: end)
        }
    }
    
    private func cleanInstruction(_ text: String) -> String {
        var clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        clean = clean.replacingOccurrences(of: "Bear left", with: "Keep left", options: .caseInsensitive)
        clean = clean.replacingOccurrences(of: "Bear right", with: "Keep right", options: .caseInsensitive)
        clean = clean.replacingOccurrences(of: "Slight left", with: "Keep left", options: .caseInsensitive)
        clean = clean.replacingOccurrences(of: "Slight right", with: "Keep right", options: .caseInsensitive)
        return clean
    }

    private func sendUpdate(targetStep: MKRoute.Step, currentStep: MKRoute.Step, distance: Int, remaining: Int? = nil, eta: Int? = nil) {
        var instruction = cleanInstruction(targetStep.instructions)
        if instruction.isEmpty {
            let fallback = cleanInstruction(currentStep.instructions)
            instruction = fallback.isEmpty ? "Continue on route" : fallback
        }
        var turnIcon = parseTurnDirection(instruction)
        
        let isRoundabout = TurnIcon.isRoundabout(code: turnIcon.rawValue)
        let isArrival = turnIcon == .end || instruction.lowercased().contains("destination") || instruction.lowercased().contains("arrive")
        let isExplicitTurn = turnIcon == .turnLeft || turnIcon == .turnRight || turnIcon == .sharpLeft ||
                             turnIcon == .uturnLeft || turnIcon == .uturnRight || turnIcon == .exitRight ||
                             turnIcon == .laneForkLeft || turnIcon == .laneForkRight || turnIcon == .forkThreeWay ||
                             turnIcon == .keepLeft || turnIcon == .keepRight || isRoundabout || isArrival
        
        // Polyline Geometry Verification: Disambiguate when maneuver icon is generic (.goStraight, .headTo, .none)
        let targetStepIdx = currentStepIndex + 1
        if !isExplicitTurn && targetStepIdx < stepPolylineIndices.count {
            let mIdx = stepPolylineIndices[targetStepIdx]
            if mIdx > 0 && mIdx < routePolylineCoordinates.count {
                let pBefore = routePolylineCoordinates[max(0, mIdx - min(4, mIdx))]
                let pAt = routePolylineCoordinates[mIdx]
                let pAfter = routePolylineCoordinates[min(routePolylineCoordinates.count - 1, mIdx + min(4, routePolylineCoordinates.count - 1 - mIdx))]
                
                let bearingIn = calculateBearing(from: pBefore, to: pAt)
                let bearingOut = calculateBearing(from: pAt, to: pAfter)
                let turnAngle = (bearingOut - bearingIn + 540.0).truncatingRemainder(dividingBy: 360.0) - 180.0
                
                // Classify geometry turns without overriding explicit instructions
                if turnAngle <= -30.0 && turnAngle >= -165.0 {
                    turnIcon = .turnLeft
                } else if turnAngle >= 30.0 && turnAngle <= 165.0 {
                    turnIcon = .turnRight
                } else if turnAngle > -30.0 && turnAngle <= -10.0 {
                    turnIcon = .keepLeft
                } else if turnAngle >= 10.0 && turnAngle < 30.0 {
                    turnIcon = .keepRight
                } else if abs(turnAngle) > 165.0 {
                    turnIcon = isLeftHandTraffic() ? .uturnRight : .uturnLeft
                }
            }
        }
        
        // Fallback for straight maneuvers using step direction bearings
        if turnIcon == .goStraight && !isExplicitTurn, let currentBearing = stepDirectionBearing(currentStep, isTarget: false), let targetBearing = stepDirectionBearing(targetStep, isTarget: true) {
            let diff = (targetBearing - currentBearing + 540.0).truncatingRemainder(dividingBy: 360.0) - 180.0
            if diff >= -165.0 && diff <= -35.0 {
                turnIcon = .turnLeft
            } else if diff > -35.0 && diff <= -10.0 {
                turnIcon = .keepLeft
            } else if diff >= 10.0 && diff < 35.0 {
                turnIcon = .keepRight
            } else if diff >= 35.0 && diff <= 165.0 {
                turnIcon = .turnRight
            } else if abs(diff) > 165.0 {
                turnIcon = isLeftHandTraffic() ? .uturnRight : .uturnLeft
            }
        }
        
        // Resolve street name from target maneuver or current street
        let targetRoad = extractRoadName(from: targetStep.instructions)
        let currentRoad = extractRoadName(from: currentStep.instructions)
        let extraInfo = targetRoad ?? currentRoad ?? (targetStep.notice?.isEmpty == false ? targetStep.notice! : (activeRoute?.name ?? "KTM Navigation"))
        
        let update = NavigationUpdate(
            turnIcon: turnIcon,
            distanceToTurnMeters: max(distance, 10),
            turnInstruction: instruction,
            turnExtraInfo: extraInfo,
            etaMinutes: eta ?? self.etaMinutes,
            remainingDistanceMeters: remaining ?? self.remainingDistanceMeters,
            isActive: true,
            providerName: name
        )
        
        VoiceGuidanceManager.shared.speak(instruction: instruction, distanceMeters: max(distance, 10))
        updateSubject.send(update)
    }
    
    private func isLeftHandTraffic() -> Bool {
        let lhtCountries: Set<String> = [
            "IN", "GB", "UK", "AU", "NZ", "JP", "ZA", "IE", "TH", "ID", "MY", "SG", "PK", "BD", "LK", "NP", "CY", "MT", "KE", "JM", "BS"
        ]
        if let country = Locale.current.region?.identifier.uppercased(), lhtCountries.contains(country) {
            return true
        }
        for lang in Locale.preferredLanguages {
            let components = lang.components(separatedBy: "-")
            if components.count > 1, lhtCountries.contains(components.last!.uppercased()) {
                return true
            }
        }
        return false
    }

    private func parseTurnDirection(_ instruction: String) -> TurnIcon {
        let lower = instruction.lowercased()
        
        // 1. Destination side turn checks for non-arrival cases
        if lower.contains("destination is on the left") || lower.contains("destination on the left") {
            return .turnLeft
        }
        if lower.contains("destination is on the right") || lower.contains("destination on the right") {
            return .turnRight
        }
        if lower.contains("destination") || lower.contains("arrive") {
            if lower.contains("left") { return .keepLeft }
            if lower.contains("right") { return .keepRight }
            return .headTo
        }
        
        // 2. U-turns (use word boundary regex to prevent substring collisions)
        let isUturn = lower.range(of: #"\bu-?turn\b"#, options: .regularExpression) != nil
        if isUturn {
            if lower.contains("left") { return .uturnLeft }
            if lower.contains("right") { return .uturnRight }
            return isLeftHandTraffic() ? .uturnRight : .uturnLeft
        }
        
        // 3. Roundabouts
        // Only classify as roundabout if explicit roundabout keywords are present, or explicit ordinal roundabout exit phrasing
        let hasRoundaboutKeyword = lower.contains("roundabout") || lower.contains("rotary") || lower.contains("traffic circle") || lower.contains("round-about") || lower.contains("round about")
        let hasRoundaboutExitPhrase = lower.range(of: #"(?:\btake\s+(?:the\s+)?(?:\d+(?:st|nd|rd|th)?|first|second|third|fourth|fifth|sixth)\s+exit\b)"#, options: .regularExpression) != nil &&
            (hasRoundaboutKeyword || (!lower.contains("highway") && !lower.contains("freeway") && !lower.contains("expressway") && !lower.contains("motorway") && !lower.contains("off-ramp") && !lower.contains("off ramp")))
        
        if hasRoundaboutKeyword || hasRoundaboutExitPhrase {
            let isLht = isLeftHandTraffic()
            
            // Check for explicit directional clauses inside roundabout instruction first
            if lower.contains("turn left") || (lower.contains("left") && !lower.contains("right") && !lower.contains("straight") && !lower.contains("exit")) {
                return isLht ? TurnIcon.forRoundabout(exitNumber: 1, isLht: true) : TurnIcon.forRoundabout(exitNumber: 3, isLht: false)
            }
            if lower.contains("turn right") || (lower.contains("right") && !lower.contains("left") && !lower.contains("straight") && !lower.contains("exit")) {
                return isLht ? TurnIcon.forRoundabout(exitNumber: 3, isLht: true) : TurnIcon.forRoundabout(exitNumber: 1, isLht: false)
            }
            if lower.contains("continue straight") || lower.contains("go straight") || lower.contains("straight") {
                return TurnIcon.forRoundabout(exitNumber: 2, isLht: isLht)
            }
            
            let pattern = #"(?:take\s+(?:the\s+)?(\d+)(?:st|nd|rd|th)?\s+exit|take\s+(\d+)\s+exit|(\d+)(?:st|nd|rd|th)?\s+exit|exit\s+(\d+))"#
            var exitNum = 2 // default to straight-ahead exit 2 (Sector 8 / 180°)
            if let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive),
                let match = regex.firstMatch(in: lower, options: [], range: NSRange(lower.startIndex..., in: lower)) {
                
                var exitStr: String?
                if let r1 = Range(match.range(at: 1), in: lower), !lower[r1].isEmpty {
                    exitStr = String(lower[r1])
                } else if let r2 = Range(match.range(at: 2), in: lower), !lower[r2].isEmpty {
                    exitStr = String(lower[r2])
                } else if let r3 = Range(match.range(at: 3), in: lower), !lower[r3].isEmpty {
                    exitStr = String(lower[r3])
                } else if let r4 = Range(match.range(at: 4), in: lower), !lower[r4].isEmpty {
                    exitStr = String(lower[r4])
                }
                
                if let rawExit = exitStr.flatMap(Int.init) {
                    exitNum = rawExit
                }
            } else if lower.contains("1st") || lower.contains("first") || lower.contains(" 1 exit") {
                exitNum = 1
            } else if lower.contains("2nd") || lower.contains("second") || lower.contains(" 2 exit") {
                exitNum = 2
            } else if lower.contains("3rd") || lower.contains("third") || lower.contains(" 3 exit") {
                exitNum = 3
            } else if lower.contains("4th") || lower.contains("fourth") || lower.contains(" 4 exit") {
                exitNum = 4
            } else if lower.contains("5th") || lower.contains("fifth") || lower.contains(" 5 exit") {
                exitNum = 5
            } else if lower.contains("6th") || lower.contains("sixth") || lower.contains(" 6 exit") {
                exitNum = 6
            }
            
            return TurnIcon.forRoundabout(exitNumber: exitNum, isLht: isLht)
        }
        
        // 4. Highway Exits & Highway Forks
        if lower.contains("exit right") || lower.contains("take exit on the right") || lower.contains("take exit on right") || lower.contains("off-ramp") || lower.contains("off ramp") || lower.contains("take exit") || lower.contains("take the exit") || lower.range(of: #"\bexit\s+\d+\b"#, options: .regularExpression) != nil {
            if lower.contains("left") {
                return lower.contains("keep") || lower.contains("bear") ? .keepLeft : .turnLeft
            }
            return .exitRight
        }
        if lower.contains("exit left") || lower.contains("take exit on the left") || lower.contains("take exit on left") {
            return lower.contains("keep") || lower.contains("bear") ? .keepLeft : .turnLeft
        }
        if lower.contains("fork left") || lower.contains("lane fork left") {
            return .laneForkLeft
        }
        if lower.contains("fork right") || lower.contains("lane fork right") {
            return .laneForkRight
        }
        if lower.contains("three-way fork") || lower.contains("3-way fork") {
            return .forkThreeWay
        }
        
        // 5. Sharp turn checks
        if lower.contains("sharp left") || lower.contains("hard left") { return .sharpLeft }
        if lower.contains("sharp right") || lower.contains("hard right") { return .turnRight }
        
        // 6. Slight / Keep / Ramp checks
        if lower.contains("slight left") || lower.contains("keep left") || lower.contains("stay left") || lower.contains("bear left") || lower.contains("ramp left") {
            return .keepLeft
        }
        if lower.contains("slight right") || lower.contains("keep right") || lower.contains("stay right") || lower.contains("bear right") || lower.contains("ramp right") {
            return .keepRight
        }
        
        // 7. General Left turn checks (e.g. "turn left", "take 2nd left", "left onto")
        if lower.contains("turn left") || lower.contains("take left") || lower.contains("make left") || lower.contains("take a left") || lower.contains("take the left") || lower.contains("left onto") || lower.contains("left on ") || lower.contains("left at") || lower.contains("left towards") || lower.contains("left turn") || lower.range(of: #"(\b|\d+(?:st|nd|rd|th)?\s+)left\b"#, options: .regularExpression) != nil {
            return .turnLeft
        }
        
        // 8. General Right turn checks (e.g. "turn right", "take 2nd right", "right onto")
        if lower.contains("turn right") || lower.contains("take right") || lower.contains("make right") || lower.contains("take a right") || lower.contains("take the right") || lower.contains("right onto") || lower.contains("right on ") || lower.contains("right at") || lower.contains("right towards") || lower.contains("right turn") || lower.range(of: #"(\b|\d+(?:st|nd|rd|th)?\s+)right\b"#, options: .regularExpression) != nil {
            return .turnRight
        }
        
        // 9. Standalone 'left' or 'right' keyword fallback
        if lower.contains("left") && !lower.contains("right") && !lower.contains("straight") {
            return .turnLeft
        }
        if lower.contains("right") && !lower.contains("left") && !lower.contains("straight") {
            return .turnRight
        }
        
        // 10. Merge / Lane / Head / Straight / Ferry
        if lower.contains("merge") || lower.contains("lane") || lower.contains("switch lane") { return .switchLane }
        if lower.contains("head") { return .headTo }
        if lower.contains("ferry") { return .ferry }
        if lower.contains("straight") || lower.contains("continue") || lower.contains("follow") { return .goStraight }
        
        return .goStraight
    }
}

// MARK: - CLLocationManagerDelegate

extension MapKitProvider: CLLocationManagerDelegate {
    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last, isActive else { return }
        
        let isSimEnabled = UserDefaults.standard.bool(forKey: "enable_nav_simulator")
        if isSimEnabled { return } // Ignore physical hardware GPS when simulator is active
        
        updateNavigation(with: location)
    }
    
    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        // Log: print("Location manager failed: \(error.localizedDescription)")
    }
}
