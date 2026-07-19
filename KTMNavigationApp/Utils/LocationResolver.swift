import Foundation
import CoreLocation

/// Resolves GPS locations into human-readable place names using Apple's CLGeocoder.
final class LocationResolver {
    
    private static func getPlaceName(latitude: Double, longitude: Double) async -> String? {
        let geocoder = CLGeocoder()
        let location = CLLocation(latitude: latitude, longitude: longitude)
        
        do {
            let placemarks = try await geocoder.reverseGeocodeLocation(location)
            guard let placemark = placemarks.first else { return nil }
            
            return placemark.locality
                ?? placemark.subLocality
                ?? placemark.subAdministrativeArea
                ?? placemark.thoroughfare
                ?? placemark.administrativeArea
        } catch {
            return nil
        }
    }
    
    static func resolveRideName(points: [GPSPointModel], rideId: UUID) -> String {
        guard !points.isEmpty else {
            return "Ride #\(rideId.uuidString.prefix(6))"
        }
        
        // Use detached task to run geocoding asynchronously
        let startPoint = points.first!
        let endPoint = points.last!
        
        var name = "Ride #\(rideId.uuidString.prefix(6))"
        
        let semaphore = DispatchSemaphore(value: 0)
        
        Task {
            let startName = await getPlaceName(latitude: startPoint.latitude, longitude: startPoint.longitude)
            let endName = await getPlaceName(latitude: endPoint.latitude, longitude: endPoint.longitude)
            
            if startName != nil || endName != nil {
                if let start = startName, let end = endName, start != end {
                    name = "\(start) to \(end)"
                } else if let start = startName, let end = endName, start == end {
                    name = "\(start) Loop"
                } else if let start = startName {
                    name = "Ride from \(start)"
                } else if let end = endName {
                    name = "Ride to \(end)"
                }
            }
            semaphore.signal()
        }
        
        _ = semaphore.wait(timeout: .now() + 4.0) // Safe boundary timeout
        return name
    }
}
