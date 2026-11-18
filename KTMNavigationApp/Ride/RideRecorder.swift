import Foundation
import CoreLocation
import SwiftData
import Combine
import os.log

@MainActor
final class RideRecorder: ObservableObject {
    static let shared = RideRecorder()
    
    struct RideStats {
        let rideId: UUID
        let durationSeconds: Int64
        let distanceMeters: Double
        let maxSpeedKmh: Double
        let avgSpeedKmh: Double
        let elevationGainMeters: Double
        let pointCount: Int
        let isRecording: Bool
        var maxLeanLeft: Double = 0.0
        var maxLeanRight: Double = 0.0
        var currentLeanAngle: Double = 0.0
    }
    
    @Published var isRecording = false
    @Published var currentStats: RideStats?
    
    private var currentRideId: UUID?
    private var startTime: Date = Date()
    private var totalDistance = 0.0
    private var maxSpeed = 0.0
    private var speedSum = 0.0
    private var maxLeanLeft: Double = 0.0
    private var maxLeanRight: Double = 0.0
    private var pointCount = 0
    private var lastLat: Double?
    private var lastLng: Double?
    private var lastAltitude: Double?
    private var elevationGain = 0.0
    
    private var timer: Timer?
    private let context = PersistenceController.shared.containerContext
    private let logger = Logger(subsystem: "com.ktmnav.ios", category: "RideRecorder")
    
    private init() {}
    
    private var activeRideModel: RideModel?
    private var unsavedPointCount = 0
    
    func startRecording(deviceMac: String? = nil) -> UUID {
        let ride = RideModel(
            startTime: Date(),
            deviceMacAddress: deviceMac
        )
        context.insert(ride)
        try? context.save()
        
        activeRideModel = ride
        currentRideId = ride.id
        startTime = ride.startTime
        totalDistance = 0.0
        maxSpeed = 0.0
        speedSum = 0.0
        maxLeanLeft = 0.0
        maxLeanRight = 0.0
        pointCount = 0
        unsavedPointCount = 0
        lastLat = nil
        lastLng = nil
        lastAltitude = nil
        elevationGain = 0.0
        isRecording = true
        
        DeviceSensorProvider.shared.resetPeaks()
        
        // Start duration timer
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            guard let self = self else { return }
            Task { @MainActor in
                self.updateStats()
            }
        }
        
        logger.info("Started recording ride: \(ride.id.uuidString)")
        DeviceSensorProvider.shared.refreshTrackingState()
        return ride.id
    }
    
    func recordPoint(latitude: Double, longitude: Double, altitude: Double = 0.0, speed: Float = 0.0, heading: Float = 0.0, leanAngle: Float = 0.0) {
        guard let ride = activeRideModel else { return }
        
        let point = GPSPointModel(
            latitude: latitude,
            longitude: longitude,
            altitude: altitude,
            speed: speed,
            heading: heading,
            leanAngle: leanAngle,
            timestamp: Date()
        )
        point.ride = ride
        ride.gpsPoints.append(point)
        context.insert(point)
        
        // Track peak lean angles if moving (> 2.5 m/s = ~9 km/h)
        if speed > 2.5 {
            if leanAngle < -2.0 {
                let absLeft = Double(abs(leanAngle))
                if absLeft > maxLeanLeft { maxLeanLeft = absLeft }
            } else if leanAngle > 2.0 {
                let absRight = Double(leanAngle)
                if absRight > maxLeanRight { maxLeanRight = absRight }
            }
        }
        
        // Update stats
        pointCount += 1
        unsavedPointCount += 1
        var effectiveSpeed = speed
        
        if let prevLat = lastLat, let prevLng = lastLng {
            let deltaDist = haversineDistance(lat1: prevLat, lon1: prevLng, lat2: latitude, lon2: longitude)
            if effectiveSpeed <= 0 && deltaDist >= 3.0 {
                effectiveSpeed = Float(deltaDist)
            }
            let isStationaryNoise = effectiveSpeed < 0.8 && deltaDist < 3.0
            if !isStationaryNoise {
                totalDistance += deltaDist
            }
        }
        
        let speedKmh = Double(effectiveSpeed) * 3.6
        speedSum += speedKmh
        if speedKmh > maxSpeed {
            maxSpeed = speedKmh
        }
        
        lastLat = latitude
        lastLng = longitude
        
        if altitude != 0.0 {
            if let prevAlt = lastAltitude {
                let diff = altitude - prevAlt
                if diff > 0 {
                    elevationGain += diff
                }
            }
            lastAltitude = altitude
        }
        
        // Batch disk saves every 10 points to prevent main thread disk stalls
        if unsavedPointCount >= 10 {
            unsavedPointCount = 0
            try? context.save()
        }
        
        updateStats()
    }
    
    func stopRecording() -> RideModel? {
        guard let rideId = currentRideId else { return nil }
        
        timer?.invalidate()
        timer = nil
        
        guard let ride = activeRideModel ?? (try? context.fetch(FetchDescriptor<RideModel>(predicate: #Predicate<RideModel> { $0.id == rideId })).first) else {
            activeRideModel = nil
            unsavedPointCount = 0
            isRecording = false
            currentRideId = nil
            currentStats = nil
            return nil
        }
        
        ride.endTime = Date()
        ride.totalDistanceMeters = totalDistance
        ride.maxSpeedKmh = maxSpeed
        ride.avgSpeedKmh = pointCount > 0 ? speedSum / Double(pointCount) : 0.0
        ride.elevationGainMeters = elevationGain
        ride.maxLeanLeft = maxLeanLeft
        ride.maxLeanRight = maxLeanRight
        
        activeRideModel = nil
        unsavedPointCount = 0
        
        if totalDistance < 30.0 || pointCount < 2 {
            logger.info("Discarding trivial/accidental ride \(ride.id.uuidString) (less than 30m: \(self.totalDistance)m)")
            context.delete(ride)
            try? context.save()
            
            isRecording = false
            currentRideId = nil
            currentStats = nil
            DeviceSensorProvider.shared.refreshTrackingState()
            return nil
        } else {
            // Auto-resolve ride name based on location asynchronously
            let rideId = ride.id
            let pointsCopy = ride.gpsPoints
            ride.name = "Ride #\(rideId.uuidString.prefix(6))"
            try? context.save()
            
            Task {
                let resolvedName = await LocationResolver.resolveRideName(points: pointsCopy, rideId: rideId)
                await MainActor.run {
                    ride.name = resolvedName
                    try? self.context.save()
                }
            }
            
            // Match segments (Phase 6)
            Task.detached {
                await RideAnalyzer.shared.matchSegmentsAndSave(rideId: rideId)
            }
            
            // Update parked location to the final coordinate of the finished ride
            if let lastPoint = pointsCopy.last {
                let coord = CLLocationCoordinate2D(latitude: lastPoint.latitude, longitude: lastPoint.longitude)
                let model = UserDefaults.standard.string(forKey: "connected_bike_model")
                ParkedLocationManager.shared.updateParkedLocation(coordinate: coord, bikeModel: model)
                logger.info("[PARKED] Auto-saved parked location on ride completion: (\(lastPoint.latitude), \(lastPoint.longitude))")
            }
            
            isRecording = false
            currentRideId = nil
            currentStats = nil
            DeviceSensorProvider.shared.refreshTrackingState()
            logger.info("Stopped and saved ride: \(ride.id.uuidString)")
            return ride
        }
    }
    
    private func updateStats() {
        guard let rideId = currentRideId else { return }
        let duration = Int64(Date().timeIntervalSince(startTime))
        
        currentStats = RideStats(
            rideId: rideId,
            durationSeconds: duration,
            distanceMeters: totalDistance,
            maxSpeedKmh: maxSpeed,
            avgSpeedKmh: pointCount > 0 ? speedSum / Double(pointCount) : 0.0,
            elevationGainMeters: elevationGain,
            pointCount: pointCount,
            isRecording: true,
            maxLeanLeft: maxLeanLeft,
            maxLeanRight: maxLeanRight,
            currentLeanAngle: DeviceSensorProvider.shared.currentLeanAngle
        )
    }
    
    private func haversineDistance(lat1: Double, lon1: Double, lat2: Double, lon2: Double) -> Double {
        let earthRadius = 6371000.0 // meters
        let dLat = (lat2 - lat1) * .pi / 180.0
        let dLon = (lon2 - lon1) * .pi / 180.0
        let a = sin(dLat / 2.0) * sin(dLat / 2.0) +
                cos(lat1 * .pi / 180.0) * cos(lat2 * .pi / 180.0) *
                sin(dLon / 2.0) * sin(dLon / 2.0)
        let c = 2.0 * atan2(sqrt(a), sqrt(1.0 - a))
        return earthRadius * c
    }
}
