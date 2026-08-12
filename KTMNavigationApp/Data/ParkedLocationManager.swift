import Foundation
import CoreLocation
import MapKit
import Combine
import os.log

/// Data model representing a saved motorcycle parked location
struct ParkedLocation: Codable, Equatable, Identifiable {
    var id: String { "\(latitude)_\(longitude)_\(timestamp.timeIntervalSince1970)" }
    
    let latitude: Double
    let longitude: Double
    let timestamp: Date
    let address: String
    let bikeModel: String?
    
    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }
    
    var formattedTime: String {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .full
        return formatter.localizedString(for: timestamp, relativeTo: Date())
    }
    
    var dateString: String {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter.string(from: timestamp)
    }
    
    var displayName: String {
        if let model = bikeModel, !model.isEmpty {
            let trimmed = model.trimmingCharacters(in: .whitespacesAndNewlines)
            // If it's purely numeric (e.g. KTM CCU part number 96314086000), resolve friendly bike name
            if !trimmed.isEmpty && CharacterSet.decimalDigits.isSuperset(of: CharacterSet(charactersIn: trimmed)) {
                let selected = UserDefaults.standard.string(forKey: "ktm_selected_bike") ?? "DUKE_390"
                switch selected {
                case "ADVENTURE_390": return "KTM 390 Adventure"
                case "DUKE_250": return "KTM Duke 250"
                case "ADVENTURE_250": return "KTM 250 Adventure"
                default: return "KTM Duke 390"
                }
            }
            return trimmed
        }
        let selected = UserDefaults.standard.string(forKey: "ktm_selected_bike") ?? "DUKE_390"
        switch selected {
        case "ADVENTURE_390": return "KTM 390 Adventure"
        case "DUKE_250": return "KTM Duke 250"
        case "ADVENTURE_250": return "KTM 250 Adventure"
        default: return "KTM Duke 390"
        }
    }
}

/// Service manager for tracking, persisting, and reverse-geocoding the motorcycle's last parked location.
final class ParkedLocationManager: ObservableObject, @unchecked Sendable {
    static let shared = ParkedLocationManager()
    
    @Published var parkedLocation: ParkedLocation?
    
    private let logger = Logger(subsystem: "com.ktmnav.ios", category: "ParkedLocationManager")
    private let geocoder = CLGeocoder()
    private let userDefaultsKey = "ktm_last_parked_location"
    
    private init() {
        loadParkedLocation()
    }
    
    /// Updates and persists the motorcycle's last parked location with 0ms instant UI update and async reverse geocoding
    func updateParkedLocation(coordinate: CLLocationCoordinate2D, bikeModel: String? = nil) {
        var modelName = bikeModel ?? (UserDefaults.standard.string(forKey: "connected_bike_model") ?? "KTM Duke 390")
        let trimmed = modelName.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty && CharacterSet.decimalDigits.isSuperset(of: CharacterSet(charactersIn: trimmed)) {
            let selected = UserDefaults.standard.string(forKey: "ktm_selected_bike") ?? "DUKE_390"
            switch selected {
            case "ADVENTURE_390": modelName = "KTM 390 Adventure"
            case "DUKE_250": modelName = "KTM Duke 250"
            case "ADVENTURE_250": modelName = "KTM 250 Adventure"
            default: modelName = "KTM Duke 390"
            }
        }
        
        let initialAddress: String
        if let existing = parkedLocation, existing.latitude == coordinate.latitude && existing.longitude == coordinate.longitude && !existing.address.isEmpty {
            initialAddress = existing.address
        } else {
            initialAddress = "Parked Location"
        }
        
        let immediateParked = ParkedLocation(
            latitude: coordinate.latitude,
            longitude: coordinate.longitude,
            timestamp: Date(),
            address: initialAddress,
            bikeModel: modelName
        )
        
        // 1. Instantly update on MainActor and persist so UI responds with 0ms latency
        DispatchQueue.main.async {
            self.parkedLocation = immediateParked
            self.saveParkedLocation(immediateParked)
            self.logger.info("[PARKED] Instant parked location recorded: (\(coordinate.latitude), \(coordinate.longitude))")
        }
        
        // 2. Asynchronously resolve human-readable street address via CLGeocoder
        let loc = CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)
        geocoder.reverseGeocodeLocation(loc) { [weak self] placemarks, error in
            guard let self = self else { return }
            
            var addressText = "Parked Location"
            if let pm = placemarks?.first {
                let street = pm.thoroughfare ?? pm.name ?? ""
                let subLocality = pm.subLocality ?? pm.locality ?? ""
                if !street.isEmpty && !subLocality.isEmpty {
                    addressText = "\(street), \(subLocality)"
                } else if !street.isEmpty {
                    addressText = street
                } else if !subLocality.isEmpty {
                    addressText = subLocality
                }
            }
            
            let updatedParked = ParkedLocation(
                latitude: coordinate.latitude,
                longitude: coordinate.longitude,
                timestamp: immediateParked.timestamp,
                address: addressText,
                bikeModel: modelName
            )
            
            DispatchQueue.main.async {
                self.parkedLocation = updatedParked
                self.saveParkedLocation(updatedParked)
                self.logger.info("[PARKED] Reverse-geocoded address: \(addressText)")
            }
        }
    }
    
    /// Clears saved parked location
    func clearParkedLocation() {
        DispatchQueue.main.async {
            self.parkedLocation = nil
            UserDefaults.standard.removeObject(forKey: self.userDefaultsKey)
            self.logger.info("[PARKED] Cleared parked location")
        }
    }
    
    /// Opens Apple Maps walking directions to the parked bike
    func navigateToBike() {
        guard let parked = parkedLocation else { return }
        let placemark = MKPlacemark(coordinate: parked.coordinate)
        let mapItem = MKMapItem(placemark: placemark)
        mapItem.name = "\(parked.bikeModel ?? "KTM") Parked Location"
        let launchOptions = [MKLaunchOptionsDirectionsModeKey: MKLaunchOptionsDirectionsModeWalking]
        mapItem.openInMaps(launchOptions: launchOptions)
    }
    
    /// Calculates walking distance from current location to parked bike
    func walkingDistanceToBike(from userLocation: CLLocation?) -> String? {
        guard let userLoc = userLocation, let parked = parkedLocation else { return nil }
        let bikeLoc = CLLocation(latitude: parked.latitude, longitude: parked.longitude)
        let distanceMeters = Int(userLoc.distance(from: bikeLoc))
        
        let useMetric = UserDefaults.standard.object(forKey: "use_metric") as? Bool ?? true
        if useMetric {
            if distanceMeters >= 1000 {
                return String(format: "%.1f km away", Double(distanceMeters) / 1000.0)
            }
            return "\(distanceMeters) m away"
        } else {
            let feet = Int(Double(distanceMeters) * 3.28084)
            let miles = Double(feet) / 5280.0
            if miles >= 0.5 {
                return String(format: "%.1f mi away", miles)
            }
            return "\(feet) ft away"
        }
    }
    
    private func saveParkedLocation(_ location: ParkedLocation) {
        if let encoded = try? JSONEncoder().encode(location) {
            UserDefaults.standard.set(encoded, forKey: userDefaultsKey)
        }
    }
    
    private func loadParkedLocation() {
        if let data = UserDefaults.standard.data(forKey: userDefaultsKey),
           var decoded = try? JSONDecoder().decode(ParkedLocation.self, from: data) {
            if let model = decoded.bikeModel, CharacterSet.decimalDigits.isSuperset(of: CharacterSet(charactersIn: model.trimmingCharacters(in: .whitespacesAndNewlines))) {
                let cleaned = ParkedLocation(
                    latitude: decoded.latitude,
                    longitude: decoded.longitude,
                    timestamp: decoded.timestamp,
                    address: decoded.address,
                    bikeModel: decoded.displayName
                )
                decoded = cleaned
                saveParkedLocation(cleaned)
            }
            self.parkedLocation = decoded
            logger.info("[PARKED] Loaded last parked location: \(decoded.address)")
        }
    }
}
