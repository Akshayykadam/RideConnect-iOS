import Foundation
import Combine
import SwiftData

@MainActor
final class RideDetailViewModel: ObservableObject {
    @Published var ride: RideModel?
    @Published var events: [RideAnalyzer.RideEvent] = []
    
    private let context = PersistenceController.shared.containerContext
    
    func loadRide(id: UUID) {
        if id == UUID(uuidString: "00000000-0000-0000-0000-000000000000") {
            var desc = FetchDescriptor<RideModel>()
            desc.sortBy = [SortDescriptor(\.startTime, order: .reverse)]
            desc.fetchLimit = 1
            if let found = try? context.fetch(desc).first {
                self.ride = found
                self.events = RideAnalyzer.shared.analyzeRideEvents(points: found.gpsPoints)
            }
            return
        }
        
        let predicate = #Predicate<RideModel> { $0.id == id }
        var desc = FetchDescriptor<RideModel>(predicate: predicate)
        desc.fetchLimit = 1
        
        if let found = try? context.fetch(desc).first {
            self.ride = found
            // Run telemetry event detection
            self.events = RideAnalyzer.shared.analyzeRideEvents(points: found.gpsPoints)
        }
    }
    
    func generateGpxExport(id: UUID) -> URL? {
        guard let gpxStr = GPXExporter.shared.exportAsGpx(rideId: id) else { return nil }
        
        let tempDir = FileManager.default.temporaryDirectory
        let fileURL = tempDir.appendingPathComponent("KTM_Ride_\(id.uuidString.prefix(6)).gpx")
        
        do {
            try gpxStr.write(to: fileURL, atomically: true, encoding: .utf8)
            return fileURL
        } catch {
            // Log: print("Failed to write GPX: \(error.localizedDescription)")
            return nil
        }
    }
}
