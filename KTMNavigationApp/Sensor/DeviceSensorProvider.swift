import Foundation
import CoreLocation
import Combine
import os.log

/// Tracks device GPS location, heading (compass), altitude, and temperature.
final class DeviceSensorProvider: NSObject, ObservableObject {
    static let shared = DeviceSensorProvider()
    
    @Published var heading: Int = 0
    @Published var location: CLLocation?
    @Published var altitude: Int = 0
    @Published var temperature: Int = 24 // Fallback ambient temp
    
    private let locationManager = CLLocationManager()
    private let logger = Logger(subsystem: "com.ktmnav.ios", category: "DeviceSensorProvider")
    
    private override init() {
        super.init()
        locationManager.delegate = self
        locationManager.desiredAccuracy = kCLLocationAccuracyBestForNavigation
        locationManager.distanceFilter = 1 // 1 meter
        locationManager.headingFilter = 2 // 2 degrees
        locationManager.allowsBackgroundLocationUpdates = true
        locationManager.pausesLocationUpdatesAutomatically = false
        
        locationManager.requestAlwaysAuthorization()
        locationManager.startUpdatingLocation()
        locationManager.startUpdatingHeading()
    }
    
    func requestPermissions() {
        locationManager.requestAlwaysAuthorization()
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
    }
    
    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        logger.error("Location manager error: \(error.localizedDescription)")
    }
}
