import Foundation
import MapKit
import CoreLocation
import os.log

/// Cached route model for offline navigation persistence
struct CachedRoute: Codable {
    let polylineCoordinates: [[Double]] // [[lat, lon], ...]
    let stepInstructions: [String]
    let stepDistances: [Double]
    let destinationLat: Double
    let destinationLon: Double
    let routeName: String
    let timestamp: Date
    
    func matches(destination: CLLocationCoordinate2D, thresholdMeters: Double = 500) -> Bool {
        let dLat = destinationLat - destination.latitude
        let dLon = destinationLon - destination.longitude
        let approxMeters = sqrt(dLat * dLat + dLon * dLon) * 111_000
        return approxMeters < thresholdMeters
    }
}

/// Offline route persistence manager.
/// Saves active route polyline and step data to local disk to enable continuous navigation
/// when cellular network connectivity drops in remote areas.
final class RouteCacheManager: @unchecked Sendable {
    static let shared = RouteCacheManager()
    private let logger = Logger(subsystem: "com.ktmnav.ios", category: "RouteCacheManager")
    
    private var cacheFileURL: URL? {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?.appendingPathComponent("cached_navigation_route.json")
    }
    
    /// Persists route to local cache
    func saveRoute(polyline: [CLLocationCoordinate2D], steps: [NavRouteStep], destination: CLLocationCoordinate2D, name: String) {
        let instructions = steps.map { $0.instructions }
        let distances = steps.map { $0.distance }
        saveRawRoute(polyline: polyline, instructions: instructions, distances: distances, destination: destination, name: name)
    }
    
    /// Persists route to local cache (MKRoute compatibility)
    func saveRoute(polyline: [CLLocationCoordinate2D], steps: [MKRoute.Step], destination: CLLocationCoordinate2D, name: String) {
        let instructions = steps.map { $0.instructions }
        let distances = steps.map { $0.distance }
        saveRawRoute(polyline: polyline, instructions: instructions, distances: distances, destination: destination, name: name)
    }
    
    private func saveRawRoute(polyline: [CLLocationCoordinate2D], instructions: [String], distances: [Double], destination: CLLocationCoordinate2D, name: String) {
        guard let fileURL = cacheFileURL else { return }
        
        let coordsArray = polyline.map { [$0.latitude, $0.longitude] }
        
        let cached = CachedRoute(
            polylineCoordinates: coordsArray,
            stepInstructions: instructions,
            stepDistances: distances,
            destinationLat: destination.latitude,
            destinationLon: destination.longitude,
            routeName: name,
            timestamp: Date()
        )
        
        DispatchQueue.global(qos: .utility).async {
            do {
                let data = try JSONEncoder().encode(cached)
                try data.write(to: fileURL, options: .atomic)
                self.logger.info("[CACHE] Route persisted to offline cache (\(coordsArray.count) polyline points)")
            } catch {
                self.logger.error("[CACHE] Failed to save route cache: \(error.localizedDescription)")
            }
        }
    }
    
    /// Loads cached route from local disk
    func loadCachedRoute() -> CachedRoute? {
        guard let fileURL = cacheFileURL, FileManager.default.fileExists(atPath: fileURL.path) else {
            return nil
        }
        
        do {
            let data = try Data(contentsOf: fileURL)
            let cached = try JSONDecoder().decode(CachedRoute.self, from: data)
            
            // Validate cache freshness (must be under 24 hours old)
            if Date().timeIntervalSince(cached.timestamp) < 86400 {
                logger.info("[CACHE] Loaded offline route cache from disk (\(cached.routeName))")
                return cached
            }
        } catch {
            logger.error("[CACHE] Failed to load route cache: \(error.localizedDescription)")
        }
        return nil
    }
    
    /// Clears offline cache
    func clearCache() {
        guard let fileURL = cacheFileURL, FileManager.default.fileExists(atPath: fileURL.path) else { return }
        try? FileManager.default.removeItem(at: fileURL)
        logger.info("[CACHE] Route cache cleared")
    }
}

// MARK: - NavRoute Cached Initialization

extension NavRoute {
    init(cached: CachedRoute) {
        self.id = UUID().uuidString
        self.name = cached.routeName.isEmpty ? "Offline Cached Route" : cached.routeName
        let coords = cached.polylineCoordinates.map { CLLocationCoordinate2D(latitude: $0[0], longitude: $0[1]) }
        self.polylineCoordinates = coords
        
        var totalDist: Double = 0
        var builtSteps: [NavRouteStep] = []
        for (i, inst) in cached.stepInstructions.enumerated() {
            let dist = i < cached.stepDistances.count ? cached.stepDistances[i] : 0
            totalDist += dist
            builtSteps.append(NavRouteStep(
                instructions: inst,
                distance: dist,
                notice: "Offline Route",
                coordinates: []
            ))
        }
        self.distance = totalDist
        self.expectedTravelTime = totalDist / 11.1
        self.steps = builtSteps
        self.trafficSpans = []
        self.provider = "Cached Offline"
    }
}
