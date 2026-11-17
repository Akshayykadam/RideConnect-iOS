import Foundation
import CoreLocation
import Combine
import UIKit
import os.log

/// Tracks device GPS location, heading (compass), altitude, and temperature.
/// Manages continuous high-accuracy background location strictly during active navigation or ride recording,
/// releasing background location tracking when idle so the Dynamic Island / status bar location icon disappears.
final class DeviceSensorProvider: NSObject, ObservableObject {
    static let shared = DeviceSensorProvider()
    
    @Published var heading: Int = 0
    @Published var location: CLLocation?
    @Published var altitude: Int = 0
    @Published var temperature: Int = 24 // Fallback ambient temp
    
    private let locationManager = CLLocationManager()
    private let logger = Logger(subsystem: "com.ktmnav.ios", category: "DeviceSensorProvider")
    private var isHighAccuracyActive = false
    
    private override init() {
        super.init()
        locationManager.delegate = self
        locationManager.desiredAccuracy = kCLLocationAccuracyNearestTenMeters
        locationManager.distanceFilter = 5 // 5 meters for battery-efficient idle UI tracking
        locationManager.headingFilter = 3 // 3 degrees
        locationManager.pausesLocationUpdatesAutomatically = true
        
        locationManager.requestWhenInUseAuthorization()
        locationManager.startUpdatingLocation()
        locationManager.startUpdatingHeading()
        
        NotificationCenter.default.addObserver(self, selector: #selector(handleDidEnterBackground), name: UIApplication.didEnterBackgroundNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(handleWillEnterForeground), name: UIApplication.willEnterForegroundNotification, object: nil)
    }
    
    deinit {
        NotificationCenter.default.removeObserver(self)
    }
    
    func requestPermissions() {
        let auth = locationManager.authorizationStatus
        if auth == .notDetermined {
            locationManager.requestWhenInUseAuthorization()
        } else if auth == .authorizedWhenInUse {
            locationManager.requestAlwaysAuthorization()
        }
        locationManager.startUpdatingLocation()
        locationManager.startUpdatingHeading()
    }
    
    /// Checks if any active subsystem requires continuous background GPS tracking.
    @MainActor
    var isSessionActive: Bool {
        SquadManager.shared.isInSquad ||
        RideRecorder.shared.isRecording ||
        NavigationEngine.shared.navState == .navigating
    }
    
    /// Refreshes the GPS accuracy, background permissions, and update frequencies based on active app sessions.
    @MainActor
    func refreshTrackingState() {
        let active = self.isSessionActive
        self.isHighAccuracyActive = active
        
        if active {
            self.locationManager.desiredAccuracy = kCLLocationAccuracyBestForNavigation
            self.locationManager.distanceFilter = 1 // 1 meter resolution
            self.locationManager.headingFilter = 2 // 2 degrees resolution
            self.locationManager.pausesLocationUpdatesAutomatically = false
            
            let auth = self.locationManager.authorizationStatus
            if auth == .authorizedAlways || auth == .authorizedWhenInUse {
                self.locationManager.allowsBackgroundLocationUpdates = true
                self.locationManager.showsBackgroundLocationIndicator = true
            }
            self.locationManager.startUpdatingLocation()
            self.locationManager.startUpdatingHeading()
            self.logger.info("[SENSORS] Active session detected (Squad/Ride/Nav) — Continuous background tracking ENABLED")
        } else {
            self.locationManager.allowsBackgroundLocationUpdates = false
            self.locationManager.showsBackgroundLocationIndicator = false
            self.locationManager.pausesLocationUpdatesAutomatically = true
            self.locationManager.desiredAccuracy = kCLLocationAccuracyNearestTenMeters
            self.locationManager.distanceFilter = 5
            
            if UIApplication.shared.applicationState == .background {
                self.locationManager.stopUpdatingLocation()
                self.locationManager.stopUpdatingHeading()
                self.logger.info("[SENSORS] App in background & idle — stopped location updates (releasing Dynamic Island icon)")
            } else {
                self.locationManager.startUpdatingLocation()
                self.locationManager.startUpdatingHeading()
                self.logger.info("[SENSORS] App in foreground & idle — standard location updates active")
            }
            self.logger.info("[SENSORS] Idle state — High-accuracy background GPS tracking DISABLED")
        }
    }
    
    /// Enables or disables high-accuracy continuous background location updates.
    func enableHighAccuracyBackgroundTracking(_ enable: Bool) {
        Task { @MainActor in
            self.refreshTrackingState()
        }
    }
    
    @objc private func handleDidEnterBackground() {
        Task { @MainActor in
            if self.isSessionActive {
                let auth = self.locationManager.authorizationStatus
                if auth == .authorizedAlways || auth == .authorizedWhenInUse {
                    self.locationManager.allowsBackgroundLocationUpdates = true
                    self.locationManager.showsBackgroundLocationIndicator = true
                }
                self.locationManager.pausesLocationUpdatesAutomatically = false
                self.locationManager.startUpdatingLocation()
                self.locationManager.startUpdatingHeading()
                self.logger.info("[SENSORS] App entered background with active session — continuous background tracking PRESERVED")
            } else {
                self.locationManager.allowsBackgroundLocationUpdates = false
                self.locationManager.showsBackgroundLocationIndicator = false
                self.locationManager.stopUpdatingLocation()
                self.locationManager.stopUpdatingHeading()
                self.logger.info("[SENSORS] App entered background while idle — paused location updates to release Dynamic Island icon")
            }
        }
    }
    
    @objc private func handleWillEnterForeground() {
        locationManager.startUpdatingLocation()
        locationManager.startUpdatingHeading()
        Task { @MainActor in
            self.refreshTrackingState()
        }
        logger.info("[SENSORS] App entered foreground — refreshed location updates")
    }
}

// MARK: - CLLocationManagerDelegate

extension DeviceSensorProvider: CLLocationManagerDelegate {
    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let loc = locations.last else { return }
        
        DispatchQueue.main.async {
            self.location = loc
            self.altitude = Int(loc.altitude)
            
            // Forward real-time GPS coordinate to RideRecorder if recording is active
            Task { @MainActor in
                if RideRecorder.shared.isRecording {
                    RideRecorder.shared.recordPoint(
                        latitude: loc.coordinate.latitude,
                        longitude: loc.coordinate.longitude,
                        altitude: loc.altitude,
                        speed: Float(max(0, loc.speed)),
                        heading: Float(max(0, loc.course))
                    )
                }
            }
            
            // Forward real-time GPS coordinate to SquadManager if in squad
            if SquadManager.shared.isInSquad {
                SquadManager.shared.onLocationUpdate(
                    latitude: loc.coordinate.latitude,
                    longitude: loc.coordinate.longitude,
                    speedKmh: Float(max(0, loc.speed) * 3.6),
                    heading: Float(max(0, loc.course)),
                    altitude: loc.altitude
                )
            }
        }
    }
    
    func locationManager(_ manager: CLLocationManager, didUpdateHeading newHeading: CLHeading) {
        // True heading falls back to magnetic if GPS/location isn't active
        let azimuth = newHeading.trueHeading >= 0 ? newHeading.trueHeading : newHeading.magneticHeading
        DispatchQueue.main.async {
            self.heading = Int(azimuth)
        }
    }
    
    func locationManager(_ manager: CLLocationManager, didChangeAuthorization status: CLAuthorizationStatus) {
        logger.info("Location authorization changed: \(status.rawValue)")
        Task { @MainActor in
            self.refreshTrackingState()
        }
    }
    
    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        logger.error("Location manager error: \(error.localizedDescription)")
    }
}
