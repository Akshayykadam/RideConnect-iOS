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
    
    private let updateSubject = PassthroughSubject<NavigationUpdate, Never>()
    var navigationUpdates: AnyPublisher<NavigationUpdate, Never> {
        updateSubject.eraseToAnyPublisher()
    }
    
    private var destinationCoordinate: CLLocationCoordinate2D?
    private var activeRoute: MKRoute?
    private var currentStepIndex = 0
    private var remainingDistanceMeters = 0
    private var etaMinutes = 0
    
    private let locationManager = CLLocationManager()
    private var cancellables = Set<AnyCancellable>()
    
    init(destination: CLLocationCoordinate2D? = nil) {
        self.destinationCoordinate = destination
        super.init()
        locationManager.delegate = self
        locationManager.desiredAccuracy = kCLLocationAccuracyBestForNavigation
        locationManager.distanceFilter = 10 // Update every 10 meters
    }
    
    func setDestination(_ coordinate: CLLocationCoordinate2D) {
        self.destinationCoordinate = coordinate
    }
    
    func start() async {
        guard let dest = destinationCoordinate else { return }
        
        await MainActor.run {
            self.isActive = true
        }
        
        locationManager.requestWhenInUseAuthorization()
        
        // Calculate route
        let request = MKDirections.Request()
        request.source = MKMapItem.forCurrentLocation()
        
        let destPlacemark = MKPlacemark(coordinate: dest)
        request.destination = MKMapItem(placemark: destPlacemark)
        request.transportType = .automobile
        
        do {
            let directions = MKDirections(request: request)
            let response = try await directions.calculate()
            if let route = response.routes.first {
                self.activeRoute = route
                self.currentStepIndex = 0
                self.remainingDistanceMeters = Int(route.distance)
                self.etaMinutes = Int(route.expectedTravelTime / 60)
                
                locationManager.startUpdatingLocation()
                
                // Send initial update
                if let firstStep = route.steps.first {
                    sendUpdate(for: firstStep, distance: Int(firstStep.distance))
                }
            }
        } catch {
            print("Failed to calculate route: \(error.localizedDescription)")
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
        
        // 4. Update ETA
        // Basic: scale original travel time by remaining distance ratio
        let progressRatio = remaining / route.distance
        let eta = Int((route.expectedTravelTime * progressRatio) / 60)
        
        sendUpdate(for: currentStep, distance: Int(distanceToTurn), remaining: Int(remaining), eta: eta)
    }
    
    private func sendUpdate(for step: MKRoute.Step, distance: Int, remaining: Int? = nil, eta: Int? = nil) {
        let instruction = step.instructions
        let turnIcon = parseTurnDirection(instruction)
        
        let update = NavigationUpdate(
            turnIcon: turnIcon,
            distanceToTurnMeters: distance,
            turnInstruction: instruction,
            turnExtraInfo: step.notice ?? "",
            etaMinutes: eta ?? self.etaMinutes,
            remainingDistanceMeters: remaining ?? self.remainingDistanceMeters,
            isActive: true,
            providerName: name
        )
        
        updateSubject.send(update)
    }
    
    private func parseTurnDirection(_ instruction: String) -> TurnIcon {
        let lower = instruction.lowercased()
        
        if lower.contains("u-turn") {
            if lower.contains("left") { return .uturnLeft }
            return .uturnRight
        }
        
        if lower.contains("roundabout") {
            // Find exit number: e.g. "at the roundabout, take the 2nd exit"
            let pattern = "(\\d+)(?:st|nd|rd|th)\\s+exit"
            if let regex = try? NSRegularExpression(pattern: pattern),
               let match = regex.firstMatch(in: lower, options: [], range: NSRange(lower.startIndex..., in: lower)),
               let range = Range(match.range(at: 1), in: lower),
               let exitNumber = Int(lower[range]) {
                
                // Mapped exit sector
                let sector = exitNumber == 1 ? 4 : (exitNumber == 2 ? 8 : (exitNumber == 3 ? 12 : 16))
                
                // Guess Left-Hand Traffic based on locale
                let isLht = Locale.current.region?.identifier == "IN" || Locale.current.region?.identifier == "GB"
                return TurnIcon.fromCode(isLht ? (41 + sector) : (25 + sector))
            }
            return .roundaboutRhtExit1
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
