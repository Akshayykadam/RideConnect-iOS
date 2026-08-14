import Foundation
import SwiftData
import os.log

/// Analyzes GPS points within rides to detect telemetry events and match segment efforts.
@MainActor
final class RideAnalyzer {
    static let shared = RideAnalyzer()
    
    enum EventType: String, Codable {
        case hardBraking = "HARD_BRAKING"
        case aggressiveAcceleration = "AGGRESSIVE_ACCELERATION"
        case corneringSmooth = "CORNERING_SMOOTH"
        case corneringJerky = "CORNERING_JERKY"
    }
    
    struct RideEvent: Identifiable, Codable {
        var id: UUID = UUID()
        let latitude: Double
        let longitude: Double
        let timestamp: Date
        let type: EventType
        let value: Double // deceleration/acceleration in m/s^2, or angular speed in deg/s
        let startSpeedKmh: Double
        let endSpeedKmh: Double
        let durationSec: Double
    }
    
    private let context = PersistenceController.shared.containerContext
    private let logger = Logger(subsystem: "com.ktmnav.ios", category: "RideAnalyzer")
    
    /// Calculate distance in meters using Haversine formula
    func distanceMeters(lat1: Double, lon1: Double, lat2: Double, lon2: Double) -> Double {
        let earthRadius = 6371000.0 // meters
        let dLat = (lat2 - lat1) * .pi / 180.0
        let dLon = (lon2 - lon1) * .pi / 180.0
        let a = sin(dLat / 2.0) * sin(dLat / 2.0) +
                cos(lat1 * .pi / 180.0) * cos(lat2 * .pi / 180.0) *
                sin(dLon / 2.0) * sin(dLon / 2.0)
        let c = 2.0 * atan2(sqrt(a), sqrt(1.0 - a))
        return earthRadius * c
    }
    
    /// Scans GPS points in a ride and identifies telemetry events.
    func analyzeRideEvents(points: [GPSPointModel]) -> [RideEvent] {
        guard points.count >= 2 else { return [] }
        var events: [RideEvent] = []
        
        let sortedPoints = points.sorted { $0.timestamp < $1.timestamp }
        
        for i in 1..<sortedPoints.count {
            let prev = sortedPoints[i - 1]
            let curr = sortedPoints[i]
            let timeDiffSec = curr.timestamp.timeIntervalSince(prev.timestamp)
            
            if timeDiffSec > 0.0 && timeDiffSec < 10.0 { // ignore gaps
                // 1. Acceleration / Deceleration
                let acc = Double(curr.speed - prev.speed) / timeDiffSec
                
                if acc < -3.0 { // Hard braking threshold (-3.0 m/s^2 is ~0.3G)
                    events.append(
                        RideEvent(
                            latitude: curr.latitude,
                            longitude: curr.longitude,
                            timestamp: curr.timestamp,
                            type: .hardBraking,
                            value: acc,
                            startSpeedKmh: Double(prev.speed * 3.6),
                            endSpeedKmh: Double(curr.speed * 3.6),
                            durationSec: timeDiffSec
                        )
                    )
                } else if acc > 2.0 { // Aggressive acceleration threshold (2.0 m/s^2 is ~0.2G)
                    events.append(
                        RideEvent(
                            latitude: curr.latitude,
                            longitude: curr.longitude,
                            timestamp: curr.timestamp,
                            type: .aggressiveAcceleration,
                            value: acc,
                            startSpeedKmh: Double(prev.speed * 3.6),
                            endSpeedKmh: Double(curr.speed * 3.6),
                            durationSec: timeDiffSec
                        )
                    )
                }
                
                // 2. Cornering detection using heading rate of change
                let headingDiff = curr.heading - prev.heading
                var normalizedDiff = headingDiff
                while normalizedDiff < -180.0 { normalizedDiff += 360.0 }
                while normalizedDiff > 180.0 { normalizedDiff -= 360.0 }
                
                let angularVelocity = abs(Double(normalizedDiff)) / timeDiffSec // deg/sec
                // Sharp turning (> 15 deg/s) at dynamic speeds (> 10 km/h = 2.77 m/s)
                if angularVelocity > 15.0 && curr.speed > 2.77 {
                    let isJerky = abs(acc) > 1.5
                    events.append(
                        RideEvent(
                            latitude: curr.latitude,
                            longitude: curr.longitude,
                            timestamp: curr.timestamp,
                            type: isJerky ? .corneringJerky : .corneringSmooth,
                            value: angularVelocity,
                            startSpeedKmh: Double(prev.speed * 3.6),
                            endSpeedKmh: Double(curr.speed * 3.6),
                            durationSec: timeDiffSec
                        )
                    )
                }
            }
        }
        return events
    }
    
    /// Matches a ride against all defined segments and creates SegmentEffortModel entries.
    func matchSegmentsAndSave(rideId: UUID) async {
        let containerContext = ModelContext(PersistenceController.shared.container)
        
        // Fetch ride
        let ridePredicate = #Predicate<RideModel> { $0.id == rideId }
        var rideDesc = FetchDescriptor<RideModel>(predicate: ridePredicate)
        rideDesc.fetchLimit = 1
        
        guard let ride = try? containerContext.fetch(rideDesc).first else { return }
        let points = ride.gpsPoints.sorted { $0.timestamp < $1.timestamp }
        guard points.count >= 2 else { return }
        
        // Fetch segments
        let segmentsDesc = FetchDescriptor<SegmentModel>()
        guard let segments = try? containerContext.fetch(segmentsDesc), !segments.isEmpty else { return }
        
        for segment in segments {
            var i = 0
            while i < points.count {
                let startDist = distanceMeters(
                    lat1: points[i].latitude, lon1: points[i].longitude,
                    lat2: segment.startLatitude, lon2: segment.startLongitude
                )
                
                // Match segment start boundary (within 35 meters)
                if startDist < 35.0 {
                    var j = i + 1
                    var bestEndIdx = -1
                    var minEndDist = Double.greatestFiniteMagnitude
                    
                    while j < points.count {
                        let endDist = distanceMeters(
                            lat1: points[j].latitude, lon1: points[j].longitude,
                            lat2: segment.endLatitude, lon2: segment.endLongitude
                        )
                        
                        // Match segment end boundary (within 35 meters)
                        if endDist < 35.0 {
                            if endDist < minEndDist {
                                minEndDist = endDist
                                bestEndIdx = j
                            }
                        }
                        
                        // Break if attempt duration exceeds 1 hour (safety ceiling)
                        if points[j].timestamp.timeIntervalSince(points[i].timestamp) > 3600.0 {
                            break
                        }
                        j += 1
                    }
                    
                    if bestEndIdx != -1 {
                        let effortPoints = Array(points[i...bestEndIdx])
                        let durationMs = Int64(points[bestEndIdx].timestamp.timeIntervalSince(points[i].timestamp) * 1000)
                        
                        if durationMs > 1000 { // Min 1 second effort
                            let maxSpeed = effortPoints.max { $0.speed < $1.speed }?.speed ?? 0.0
                            
                            // Compute average speed based on actual trace distance
                            var traceDistance = 0.0
                            for k in 0..<(effortPoints.count - 1) {
                                traceDistance += distanceMeters(
                                    lat1: effortPoints[k].latitude, lon1: effortPoints[k].longitude,
                                    lat2: effortPoints[k+1].latitude, lon2: effortPoints[k+1].longitude
                                )
                            }
                            
                            let avgSpeed = durationMs > 0 ? (traceDistance / 1000.0) / (Double(durationMs) / 3600000.0) : 0.0
                            
                            let effort = SegmentEffortModel(
                                startTime: points[i].timestamp,
                                endTime: points[bestEndIdx].timestamp,
                                durationMs: durationMs,
                                avgSpeedKmh: avgSpeed,
                                maxSpeedKmh: Double(maxSpeed * 3.6)
                            )
                            
                            effort.segment = segment
                            effort.ride = ride
                            
                            segment.efforts.append(effort)
                            ride.segmentEfforts.append(effort)
                            containerContext.insert(effort)
                            
                            logger.info("Matched segment: \(segment.name) - Effort: \(durationMs)ms")
                        }
                        // Skip past matched end to prevent duplicate overlap triggers
                        i = bestEndIdx
                    }
                }
                i += 1
            }
        }
        
        try? containerContext.save()
    }
}
