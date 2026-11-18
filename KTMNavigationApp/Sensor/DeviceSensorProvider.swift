import Foundation
import CoreLocation
import CoreMotion
import Combine
import UIKit
import os.log

/// Tracks device GPS location, heading (compass), altitude, temperature, and real-time motorcycle lean angle (CoreMotion).
/// Manages continuous high-accuracy background location strictly during active navigation or ride recording,
/// releasing background location tracking when idle so the Dynamic Island / status bar location icon disappears.
final class DeviceSensorProvider: NSObject, ObservableObject {
    static let shared = DeviceSensorProvider()
    
    @Published var heading: Int = 0
    @Published var location: CLLocation?
    @Published var altitude: Int = 0
    @Published var temperature: Int = 24 // Fallback ambient temp
    
    // ─── Real-Time Lean Angle Tracking ────────────────────────────────
    @Published var currentLeanAngle: Double = 0.0 // Signed: negative = Left, positive = Right
    @Published var maxLeanLeft: Double = 0.0      // Positive degrees
    @Published var maxLeanRight: Double = 0.0     // Positive degrees
    @Published var isMotionAvailable: Bool = false
    @Published var zeroCalibrationOffset: Double = 0.0
    
    private let locationManager = CLLocationManager()
    private let motionManager = CMMotionManager()
    private let zeroCalibrationKey = "ktm_lean_zero_offset"
    
    private var rawLeanDegrees: Double = 0.0
    private var filteredLeanDegrees: Double = 0.0
    private var isMotionTrackingActive = false
    
    private let logger = Logger(subsystem: "com.ktmnav.ios", category: "DeviceSensorProvider")
    private var isHighAccuracyActive = false
    
    private override init() {
        super.init()
        locationManager.delegate = self
        locationManager.desiredAccuracy = kCLLocationAccuracyNearestTenMeters
        locationManager.distanceFilter = 5 // 5 meters for battery-efficient idle UI tracking
        locationManager.headingFilter = 3 // 3 degrees
        locationManager.pausesLocationUpdatesAutomatically = true
        
        self.zeroCalibrationOffset = UserDefaults.standard.double(forKey: zeroCalibrationKey)
        self.isMotionAvailable = motionManager.isDeviceMotionAvailable
        
        locationManager.requestWhenInUseAuthorization()
        locationManager.startUpdatingLocation()
        locationManager.startUpdatingHeading()
        startMotionUpdates()
        
        NotificationCenter.default.addObserver(self, selector: #selector(handleDidEnterBackground), name: UIApplication.didEnterBackgroundNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(handleWillEnterForeground), name: UIApplication.willEnterForegroundNotification, object: nil)
    }
    
    deinit {
        NotificationCenter.default.removeObserver(self)
    }
    
    /// Starts 30Hz high-frequency CoreMotion updates for motorcycle lean angle tracking.
    func startMotionUpdates() {
        guard motionManager.isDeviceMotionAvailable, !isMotionTrackingActive else { return }
        motionManager.deviceMotionUpdateInterval = 1.0 / 30.0
        isMotionTrackingActive = true
        
        motionManager.startDeviceMotionUpdates(using: .xArbitraryCorrectedZVertical, to: .main) { [weak self] motion, error in
            guard let self = self, let motion = motion else { return }
            self.processMotion(motion)
        }
        logger.info("[SENSORS] Started CoreMotion device motion updates for lean angle tracking")
    }
    
    /// Stops CoreMotion updates to preserve device battery when app is idle in background.
    func stopMotionUpdates() {
        guard isMotionTrackingActive else { return }
        motionManager.stopDeviceMotionUpdates()
        isMotionTrackingActive = false
        logger.info("[SENSORS] Stopped CoreMotion device motion updates")
    }
    
    /// Calibrates the current phone mount angle as 0° (upright bike reference).
    func calibrateZero() {
        zeroCalibrationOffset = rawLeanDegrees
        UserDefaults.standard.set(zeroCalibrationOffset, forKey: zeroCalibrationKey)
        currentLeanAngle = 0.0
        logger.info("[LEAN] Calibrated zero baseline offset: \(self.zeroCalibrationOffset)°")
    }
    
    /// Resets the session maximum left and right peak lean angles.
    func resetPeaks() {
        maxLeanLeft = 0.0
        maxLeanRight = 0.0
        logger.info("[LEAN] Reset peak lean angles to 0°")
    }
    
    private func processMotion(_ motion: CMDeviceMotion) {
        let gx = motion.gravity.x
        let gy = motion.gravity.y
        let gz = motion.gravity.z
        
        // Handle landscape vs portrait handlebar phone mount
        let isLandscape = abs(gx) > abs(gy) && abs(gx) > 0.5
        let rawAngleRad: Double
        if isLandscape {
            rawAngleRad = atan2(gy, sqrt(gx * gx + gz * gz))
        } else {
            rawAngleRad = atan2(gx, sqrt(gy * gy + gz * gz))
        }
        
        let rawDegrees = rawAngleRad * (180.0 / .pi)
        self.rawLeanDegrees = rawDegrees
        
        let calibrated = rawDegrees - self.zeroCalibrationOffset
        let clamped = max(-65.0, min(65.0, calibrated))
        
        // Low-pass exponential moving average (EMA) filter to reject motorcycle engine vibration
        self.filteredLeanDegrees = 0.25 * clamped + 0.75 * self.filteredLeanDegrees
        
        let rounded = (self.filteredLeanDegrees * 10.0).rounded() / 10.0
        self.currentLeanAngle = rounded
        
        // Only record peak lean angles when motorcycle is in motion (> 2.5 m/s = ~9 km/h)
        let speed = self.location?.speed ?? 0.0
        if speed > 2.5 {
            if rounded < -2.0 {
                let absLeft = abs(rounded)
                if absLeft > self.maxLeanLeft {
                    self.maxLeanLeft = absLeft
                }
            } else if rounded > 2.0 {
                if rounded > self.maxLeanRight {
                    self.maxLeanRight = rounded
                }
            }
        }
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
                
                if RideRecorder.shared.isRecording {
                    self.startMotionUpdates()
                } else {
                    self.stopMotionUpdates()
                }
                self.logger.info("[SENSORS] App entered background with active session — continuous background tracking PRESERVED")
            } else {
                self.locationManager.allowsBackgroundLocationUpdates = false
                self.locationManager.showsBackgroundLocationIndicator = false
                self.locationManager.stopUpdatingLocation()
                self.locationManager.stopUpdatingHeading()
                self.stopMotionUpdates()
                self.logger.info("[SENSORS] App entered background while idle — paused location & motion updates")
            }
        }
    }
    
    @objc private func handleWillEnterForeground() {
        locationManager.startUpdatingLocation()
        locationManager.startUpdatingHeading()
        startMotionUpdates()
        Task { @MainActor in
            self.refreshTrackingState()
        }
        logger.info("[SENSORS] App entered foreground — refreshed location & motion updates")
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
            let currentLean = Float(self.currentLeanAngle)
            Task { @MainActor in
                if RideRecorder.shared.isRecording {
                    RideRecorder.shared.recordPoint(
                        latitude: loc.coordinate.latitude,
                        longitude: loc.coordinate.longitude,
                        altitude: loc.altitude,
                        speed: Float(max(0, loc.speed)),
                        heading: Float(max(0, loc.course)),
                        leanAngle: currentLean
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
