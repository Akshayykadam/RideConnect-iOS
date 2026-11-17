import Foundation
import Combine
import SwiftData

struct RideOverallStats {
    var totalRidesCount: Int = 0
    var totalDistanceKm: Double = 0.0
    var totalHoursCount: Double = 0.0
    var maxSpeedKmh: Double = 0.0
}

@MainActor
final class RidesViewModel: ObservableObject {
    @Published var rides: [RideModel] = []
    @Published var isRecording: Bool = false
    @Published var currentStats: RideRecorder.RideStats?
    @Published var overallStats = RideOverallStats()
    
    private let context = PersistenceController.shared.containerContext
    private var cancellables = Set<AnyCancellable>()
    
    init() {
        RideRecorder.shared.$isRecording
            .receive(on: RunLoop.main)
            .sink { [weak self] recording in
                self?.isRecording = recording
                if !recording {
                    self?.fetchRides()
                }
            }
            .store(in: &cancellables)
            
        RideRecorder.shared.$currentStats
            .receive(on: RunLoop.main)
            .assign(to: &$currentStats)
    }
    
    func fetchRides() {
        var descriptor = FetchDescriptor<RideModel>(
            sortBy: [SortDescriptor(\.startTime, order: .reverse)]
        )
        // Only load rides that have completed (have endTime)
        descriptor.predicate = #Predicate<RideModel> { $0.endTime != nil }
        
        do {
            let fetched = try context.fetch(descriptor)
            self.rides = fetched
            self.computeOverallStats(from: fetched)
        } catch {
            // Log: print("Failed to fetch rides: \(error.localizedDescription)")
        }
    }
    
    private func computeOverallStats(from rideList: [RideModel]) {
        var count = 0
        var distMeters: Double = 0
        var totalSecs: Double = 0
        var maxSpd: Double = 0
        
        for r in rideList where !r.isImported {
            count += 1
            distMeters += r.totalDistanceMeters
            if let end = r.endTime {
                totalSecs += end.timeIntervalSince(r.startTime)
            }
            if r.maxSpeedKmh > maxSpd {
                maxSpd = r.maxSpeedKmh
            }
        }
        
        self.overallStats = RideOverallStats(
            totalRidesCount: count,
            totalDistanceKm: distMeters / 1000.0,
            totalHoursCount: totalSecs / 3600.0,
            maxSpeedKmh: maxSpd
        )
    }

    
    func startRecording() {
        let activeMac = BLEConnectionManager.shared.connectionState.isConnected ? BLEConnectionManager.shared.bikeModel : nil
        _ = RideRecorder.shared.startRecording(deviceMac: activeMac)
    }
    
    func stopRecording() {
        _ = RideRecorder.shared.stopRecording()
        fetchRides()
    }
    
    func deleteRide(_ ride: RideModel) {
        context.delete(ride)
        try? context.save()
        fetchRides()
    }
    
    func importGpx(data: Data, filename: String) async {
        let parser = GPXParser(data: data)
        let parsedPoints = parser.parse()
        guard !parsedPoints.isEmpty else { return }
        
        let analyzer = RideAnalyzer.shared
        
        // Map points and compute missing speed values if they are zero
        var processedPoints: [GPXPoint] = []
        for i in 0..<parsedPoints.count {
            let current = parsedPoints[i]
            var speed = current.speed
            
            if speed <= 0.01 {
                if i < parsedPoints.count - 1 {
                    let next = parsedPoints[i + 1]
                    let dist = analyzer.distanceMeters(lat1: current.latitude, lon1: current.longitude, lat2: next.latitude, lon2: next.longitude)
                    let timeDiff = next.timestamp.timeIntervalSince(current.timestamp)
                    if timeDiff > 0.1 {
                        speed = Float(dist / timeDiff)
                    }
                } else if i > 0 {
                    let prev = parsedPoints[i - 1]
                    let dist = analyzer.distanceMeters(lat1: prev.latitude, lon1: prev.longitude, lat2: current.latitude, lon2: current.longitude)
                    let timeDiff = current.timestamp.timeIntervalSince(prev.timestamp)
                    if timeDiff > 0.1 {
                        speed = Float(dist / timeDiff)
                    }
                }
            }
            
            processedPoints.append(GPXPoint(
                latitude: current.latitude,
                longitude: current.longitude,
                altitude: current.altitude,
                speed: speed,
                heading: current.heading,
                timestamp: current.timestamp
            ))
        }
        
        var totalDistance = 0.0
        var elevationGain = 0.0
        
        for i in 0..<(processedPoints.count - 1) {
            let p1 = processedPoints[i]
            let p2 = processedPoints[i + 1]
            totalDistance += analyzer.distanceMeters(lat1: p1.latitude, lon1: p1.longitude, lat2: p2.latitude, lon2: p2.longitude)
            let elevDiff = p2.altitude - p1.altitude
            if elevDiff > 0 {
                elevationGain += elevDiff
            }
        }
        
        let startTime = processedPoints.first?.timestamp ?? Date()
        let endTime = processedPoints.last?.timestamp ?? Date().addingTimeInterval(Double(processedPoints.count) * 5.0)
        
        let speeds = processedPoints.map { Double($0.speed * 3.6) }
        let maxSpeed = speeds.max() ?? 60.0
        
        let totalDuration = endTime.timeIntervalSince(startTime)
        let avgSpeed = totalDuration > 0 ? (totalDistance / 1000.0) / (totalDuration / 3600.0) : 40.0
        
        let cleanName = filename
            .replacingOccurrences(of: ".gpx", with: "", options: [.caseInsensitive])
        
        let ride = RideModel(
            startTime: startTime,
            endTime: endTime,
            totalDistanceMeters: totalDistance,
            maxSpeedKmh: maxSpeed,
            avgSpeedKmh: avgSpeed,
            elevationGainMeters: elevationGain,
            isExported: false,
            isImported: true,
            name: cleanName
        )
        
        context.insert(ride)
        
        var pointsModels: [GPSPointModel] = []
        for pt in processedPoints {
            let gpsPoint = GPSPointModel(
                latitude: pt.latitude,
                longitude: pt.longitude,
                altitude: pt.altitude,
                speed: pt.speed,
                heading: pt.heading,
                timestamp: pt.timestamp
            )
            gpsPoint.ride = ride
            ride.gpsPoints.append(gpsPoint)
            context.insert(gpsPoint)
            pointsModels.append(gpsPoint)
        }
        
        // Resolve start and end geocoded place names
        let resolvedName = await LocationResolver.resolveRideName(points: pointsModels, rideId: ride.id)
        ride.name = resolvedName
        
        try? context.save()
        
        // Analyze segments
        await analyzer.matchSegmentsAndSave(rideId: ride.id)
        
        // Refresh
        fetchRides()
    }
}
