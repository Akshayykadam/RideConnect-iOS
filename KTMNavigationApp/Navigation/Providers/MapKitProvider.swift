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
    
    private var destinationCoordinate: CLLocationCoordinate2D?
    private var activeRoute: MKRoute?
    private var currentStepIndex = 0
    private var remainingDistanceMeters = 0
    private var etaMinutes = 0
    private var lastClosestPolylineIndex = 0
    
    private let locationManager = CLLocationManager()
    private var cancellables = Set<AnyCancellable>()
    
    init(destination: CLLocationCoordinate2D? = nil) {
        self.destinationCoordinate = destination
        super.init()
        locationManager.delegate = self
        locationManager.desiredAccuracy = kCLLocationAccuracyBestForNavigation
        locationManager.distanceFilter = 5 // Update every 5 meters for tight turn tracking
        locationManager.allowsBackgroundLocationUpdates = true
        locationManager.pausesLocationUpdatesAutomatically = false
        locationManager.startUpdatingLocation()
    }
    
    func setDestination(_ coordinate: CLLocationCoordinate2D) {
        self.destinationCoordinate = coordinate
    }
    
    @discardableResult
    func calculateRoute() async -> MKRoute? {
        guard let dest = destinationCoordinate else { return nil }
        
        let currentLoc = locationManager.location ?? DeviceSensorProvider.shared.location
        
        let request = MKDirections.Request()
        if let currentLoc = currentLoc {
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
                
                await MainActor.run {
                    self.routePolylineCoordinates = coords
                    self.remainingPolylineCoordinates = coords
                }
                return route
            }
        } catch {
            print("Failed to calculate route: \(error.localizedDescription)")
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
            locationManager.startUpdatingLocation()
            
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
            self.activeRoute = nil
        }
    }
    
    private func updateNavigation(with location: CLLocation) {
        guard let route = activeRoute else { return }
        
        // 1. Find nearest route step
        var bestStepIndex = currentStepIndex
        var minDistance = Double.greatestFiniteMagnitude
        
        // Search current, previous, and next few steps for stability
        let start = max(0, currentStepIndex - 1)
        let end = min(route.steps.count - 1, currentStepIndex + 3)
        
        for i in start...end {
            let step = route.steps[i]
            // Calculate distance to the start of this step
            let stepLoc = CLLocation(latitude: step.polyline.coordinate.latitude, longitude: step.polyline.coordinate.longitude)
            let dist = location.distance(from: stepLoc)
            if dist < minDistance {
                minDistance = dist
                bestStepIndex = i
            }
        }
        
        currentStepIndex = bestStepIndex
        let currentStep = route.steps[currentStepIndex]
        
        // 2. Calculate remaining distance
        // Simplified: Sum of remaining steps from current index
        var remaining = 0.0
        if currentStepIndex < route.steps.count {
            for i in currentStepIndex..<route.steps.count {
                remaining += route.steps[i].distance
            }
        }
        
        // 3. Distance to next turn
        // Distance from current location to start of next step
        var distanceToTurn = currentStep.distance
        if currentStepIndex + 1 < route.steps.count {
            let nextStep = route.steps[currentStepIndex + 1]
            let nextStepLoc = CLLocation(latitude: nextStep.polyline.coordinate.latitude, longitude: nextStep.polyline.coordinate.longitude)
            distanceToTurn = location.distance(from: nextStepLoc)
        }
        
        // Dynamic polyline trimming: Find closest coordinate index using fast squared distance
        if !routePolylineCoordinates.isEmpty {
            let locLat = location.coordinate.latitude
            let locLon = location.coordinate.longitude
            let totalCount = routePolylineCoordinates.count
            
            // Search window starting around last known index
            let searchStart = max(0, lastClosestPolylineIndex - 5)
            let searchEnd = min(totalCount - 1, lastClosestPolylineIndex + 150)
            
            var closestIdx = lastClosestPolylineIndex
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
            
            // Fallback: If minimum distance is unusually large, do full search
            if minSqDist > 0.0001 { // ~100m squared threshold in degrees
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
            
            // Only trigger @Published update if closest index advanced meaningfully
            if abs(closestIdx - lastClosestPolylineIndex) >= 3 || remainingPolylineCoordinates.isEmpty {
                lastClosestPolylineIndex = closestIdx
                let remainingCoords = Array(routePolylineCoordinates[closestIdx...])
                Task { @MainActor in
                    self.remainingPolylineCoordinates = remainingCoords
                }
            }
        }
        
        // 4. Update ETA
        // Basic: scale original travel time by remaining distance ratio
        let progressRatio = remaining / route.distance
        let eta = Int((route.expectedTravelTime * progressRatio) / 60)
        
        // Destination check: within 50m
        if remaining <= 50 || (currentStepIndex >= route.steps.count - 1 && distanceToTurn <= 50) {
            let update = NavigationUpdate(
                turnIcon: .end,
                distanceToTurnMeters: Int(remaining),
                turnInstruction: "Arrived at destination",
                turnExtraInfo: "Destination Reached",
                etaMinutes: 0,
                remainingDistanceMeters: 0,
                isActive: true,
                providerName: name
            )
            updateSubject.send(update)
            return
        }
        
        sendUpdate(for: currentStep, distance: Int(distanceToTurn), remaining: Int(remaining), eta: eta)
    }
    
    private func sendUpdate(for step: MKRoute.Step, distance: Int, remaining: Int? = nil, eta: Int? = nil) {
        var instruction = step.instructions.trimmingCharacters(in: .whitespacesAndNewlines)
        if instruction.isEmpty {
            if currentStepIndex + 1 < (activeRoute?.steps.count ?? 0) {
                let next = activeRoute!.steps[currentStepIndex + 1]
                instruction = next.instructions.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Continue on motorcycle route" : next.instructions
            } else {
                instruction = "Continue on route"
            }
        }
        let turnIcon = parseTurnDirection(instruction)
        
        let update = NavigationUpdate(
            turnIcon: turnIcon,
            distanceToTurnMeters: max(distance, 50),
            turnInstruction: instruction,
            turnExtraInfo: step.notice?.isEmpty == false ? step.notice! : (activeRoute?.name ?? "KTM Navigation"),
            etaMinutes: eta ?? self.etaMinutes,
            remainingDistanceMeters: remaining ?? self.remainingDistanceMeters,
            isActive: true,
            providerName: name
        )
        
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
        
        if lower.contains("u-turn") {
            if lower.contains("left") { return .uturnLeft }
            return .uturnRight
        }
        
        let isRoundabout = lower.contains("roundabout") || lower.range(of: "(?:\\b\\d+(?:st|nd|rd|th)?\\s+exit\\b|\\bexit\\s+\\d+\\b)", options: .regularExpression) != nil
        if isRoundabout {
            // Find exit number: e.g. "at the roundabout, take the 2nd exit" or "take exit 2" or "take 1 exit"
            let pattern = "(?:(\\d+)(?:st|nd|rd|th)?\\s+exit|exit\\s+(\\d+))"
            if let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive),
                let match = regex.firstMatch(in: lower, options: [], range: NSRange(lower.startIndex..., in: lower)) {
                
                var exitStr: String?
                if let r1 = Range(match.range(at: 1), in: lower), !lower[r1].isEmpty {
                    exitStr = String(lower[r1])
                } else if let r2 = Range(match.range(at: 2), in: lower), !lower[r2].isEmpty {
                    exitStr = String(lower[r2])
                }
                
                if let rawExit = exitStr.flatMap(Int.init) {
                    let clampedExit = min(max(rawExit, 1), 16)
                    let isLht = isLeftHandTraffic()
                    return TurnIcon.fromCode(isLht ? (41 + clampedExit) : (25 + clampedExit))
                }
            }
            let isLht = isLeftHandTraffic()
            return isLht ? .roundaboutLhtExit1 : .roundaboutRhtExit1
        }
        
        if lower.contains("arrive") || lower.contains("destination") {
            return .end
        }
        
        if lower.contains("keep left") { return .keepLeft }
        if lower.contains("keep right") { return .keepRight }
        if lower.contains("turn left") { return .turnLeft }
        if lower.contains("turn right") { return .turnRight }
        if lower.contains("merge") || lower.contains("lane") { return .switchLane }
        if lower.contains("continue") || lower.contains("straight") { return .goStraight }
        if lower.contains("ferry") { return .ferry }
        
        return .goStraight
    }
}

// MARK: - CLLocationManagerDelegate

extension MapKitProvider: CLLocationManagerDelegate {
    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last, isActive else { return }
        updateNavigation(with: location)
    }
    
    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        print("Location manager failed: \(error.localizedDescription)")
    }
}
