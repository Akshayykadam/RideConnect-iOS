import Foundation
import CoreLocation
import MapKit
import Combine
import os.log

/// Orchestrates simulated GPS navigation along a calculated route polyline for testing without physical riding.
@MainActor
final class NavigationSimulatorManager: ObservableObject {
    static let shared = NavigationSimulatorManager()
    
    @Published var isSimulating: Bool = false
    @Published var isPaused: Bool = false
    @Published var speedMultiplier: Double = 1.0
    @Published var progressFraction: Double = 0.0
    @Published var activeRouteName: String = "Simulated Route"
    
    private var timer: Timer?
    private var polylineCoordinates: [CLLocationCoordinate2D] = []
    private var stepIndices: [Int] = []
    private var currentPolyIdx: Int = 0
    private weak var mapKitProvider: MapKitProvider?
    
    private let logger = Logger(subsystem: "com.ktmnav.ios", category: "NavSimulator")
    
    private init() {}
    
    /// Starts simulation along a calculated NavRoute synchronously on MainActor
    func startSimulation(route: NavRoute, mapKitProvider: MapKitProvider, polylineCoords: [CLLocationCoordinate2D], stepIndices: [Int]) {
        stopSimulation()
        guard UserDefaults.standard.bool(forKey: "enable_nav_simulator") else {
            logger.info("[SIMULATOR] Simulation is disabled — aborting simulation")
            return
        }
        
        self.mapKitProvider = mapKitProvider
        let coords = polylineCoords.isEmpty ? route.polylineCoordinates : polylineCoords
        
        self.polylineCoordinates = coords
        self.stepIndices = stepIndices
        self.activeRouteName = route.name.isEmpty ? "Simulated Route" : route.name
        self.currentPolyIdx = 0
        self.progressFraction = 0.0
        
        guard !polylineCoordinates.isEmpty else {
            logger.error("[SIMULATOR] Cannot start simulation — polyline coordinates empty!")
            return
        }
        
        self.isSimulating = true
        self.isPaused = false
        self.tickStep()
        self.scheduleTimer()
        self.logger.info("[SIMULATOR] Started navigation simulation along \(coords.count) points")
    }
    
    /// Starts simulation along a calculated MKRoute synchronously on MainActor
    func startSimulation(mkRoute: MKRoute, mapKitProvider: MapKitProvider, polylineCoords: [CLLocationCoordinate2D], stepIndices: [Int]) {
        startSimulation(route: NavRoute(mkRoute: mkRoute), mapKitProvider: mapKitProvider, polylineCoords: polylineCoords, stepIndices: stepIndices)
    }
    
    /// Stops simulation completely
    func stopSimulation() {
        self.timer?.invalidate()
        self.timer = nil
        self.isSimulating = false
        self.isPaused = false
        self.progressFraction = 0.0
        self.currentPolyIdx = 0
        self.polylineCoordinates.removeAll()
        self.stepIndices.removeAll()
        self.mapKitProvider = nil
        self.logger.info("[SIMULATOR] Stopped navigation simulation")
    }
    
    /// Pauses current simulation timer
    func pause() {
        self.isPaused = true
        self.timer?.invalidate()
        self.timer = nil
    }
    
    /// Resumes simulation timer
    func resume() {
        guard isSimulating else { return }
        self.isPaused = false
        self.scheduleTimer()
    }
    
    /// Restarts simulation from start of route
    func restart() {
        guard isSimulating else { return }
        self.currentPolyIdx = 0
        self.progressFraction = 0.0
        self.mapKitProvider?.resetPolylineIndex(to: 0)
        self.tickStep()
        if self.isPaused {
            self.resume()
        }
    }
    
    /// Sets speed multiplier (e.g. 1.0, 2.0, 5.0, 10.0)
    func setSpeed(_ speed: Double) {
        self.speedMultiplier = max(0.5, min(20.0, speed))
        if self.isSimulating && !self.isPaused {
            self.scheduleTimer()
        }
    }
    
    /// Skips simulation position forward to the next maneuver turn step
    func skipToNextStep() {
        guard isSimulating, !stepIndices.isEmpty else { return }
        let nextStepPolyIdx = stepIndices.first(where: { $0 > currentPolyIdx }) ?? (polylineCoordinates.count - 1)
        seekToPolylineIndex(nextStepPolyIdx)
    }
    
    /// Scrubs simulation position to fraction along route (0.0 to 1.0)
    func seekToFraction(_ fraction: Double) {
        guard isSimulating, !polylineCoordinates.isEmpty else { return }
        let clamped = max(0.0, min(1.0, fraction))
        let targetIdx = Int(Double(polylineCoordinates.count - 1) * clamped)
        seekToPolylineIndex(targetIdx)
    }
    
    private func seekToPolylineIndex(_ targetIdx: Int) {
        guard !polylineCoordinates.isEmpty else { return }
        let validIdx = max(0, min(polylineCoordinates.count - 1, targetIdx))
        
        self.currentPolyIdx = validIdx
        self.progressFraction = Double(validIdx) / Double(max(1, self.polylineCoordinates.count - 1))
        
        // Reset MapKitProvider closest polyline index to match target scrub index
        self.mapKitProvider?.resetPolylineIndex(to: validIdx)
        
        self.tickStep()
    }
    
    private func scheduleTimer() {
        timer?.invalidate()
        let interval = max(0.05, 0.6 / speedMultiplier)
        let t = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.advanceSimulation()
            }
        }
        RunLoop.main.add(t, forMode: .common)
        self.timer = t
    }
    
    private func advanceSimulation() {
        guard isSimulating, !isPaused, !polylineCoordinates.isEmpty else { return }
        
        if currentPolyIdx < polylineCoordinates.count - 1 {
            let stepAdvance = max(1, Int(ceil(speedMultiplier * 1.5)))
            currentPolyIdx = min(polylineCoordinates.count - 1, currentPolyIdx + stepAdvance)
            progressFraction = Double(currentPolyIdx) / Double(max(1, polylineCoordinates.count - 1))
            tickStep()
        } else {
            progressFraction = 1.0
            tickStep()
            pause()
            logger.info("[SIMULATOR] Completed route simulation")
        }
    }
    
    private func tickStep() {
        guard currentPolyIdx < polylineCoordinates.count else { return }
        
        let currentCoord = polylineCoordinates[currentPolyIdx]
        
        // Calculate simulated course heading to next point if available
        var heading: Double = 0.0
        if currentPolyIdx < polylineCoordinates.count - 1 {
            let nextCoord = polylineCoordinates[currentPolyIdx + 1]
            heading = calculateBearing(from: currentCoord, to: nextCoord)
        } else if currentPolyIdx > 0 {
            let prevCoord = polylineCoordinates[currentPolyIdx - 1]
            heading = calculateBearing(from: prevCoord, to: currentCoord)
        }
        
        let speed = 14.0 * speedMultiplier
        
        let simulatedLoc = CLLocation(
            coordinate: currentCoord,
            altitude: 250.0,
            horizontalAccuracy: 5.0,
            verticalAccuracy: 5.0,
            course: heading,
            speed: speed,
            timestamp: Date()
        )
        
        DeviceSensorProvider.shared.location = simulatedLoc
        DeviceSensorProvider.shared.heading = Int(heading)
        self.mapKitProvider?.updateNavigation(with: simulatedLoc)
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
        let degrees = radians * 180.0 / .pi
        return (degrees + 360.0).truncatingRemainder(dividingBy: 360.0)
    }
}

