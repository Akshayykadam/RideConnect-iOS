import Foundation
import Combine
import SwiftData

@MainActor
final class RidesViewModel: ObservableObject {
    @Published var rides: [RideModel] = []
    
    private let context = PersistenceController.shared.containerContext
    
    func fetchRides() {
        var descriptor = FetchDescriptor<RideModel>(
            sortBy: [SortDescriptor(\.startTime, order: .reverse)]
        )
        // Only load rides that have completed (have endTime)
        descriptor.predicate = #Predicate<RideModel> { $0.endTime != nil }
        
        do {
            rides = try context.fetch(descriptor)
        } catch {
            print("Failed to fetch rides: \(error.localizedDescription)")
        }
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
        var totalDistance = 0.0
        var elevationGain = 0.0
        
        for i in 0..<(parsedPoints.count - 1) {
            let p1 = parsedPoints[i]
            let p2 = parsedPoints[i + 1]
            totalDistance += analyzer.distanceMeters(lat1: p1.latitude, lon1: p1.longitude, lat2: p2.latitude, lon2: p2.longitude)
            let elevDiff = p2.altitude - p1.altitude
            if elevDiff > 0 {
                elevationGain += elevDiff
            }
        }
        
        let startTime = parsedPoints.first?.timestamp ?? Date()
        let endTime = parsedPoints.last?.timestamp ?? Date().addingTimeInterval(Double(parsedPoints.count) * 5.0)
        
        let speeds = parsedPoints.map { Double($0.speed * 3.6) }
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
        for pt in parsedPoints {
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
