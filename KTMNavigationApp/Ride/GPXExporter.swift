import Foundation
import SwiftData
import os.log

/// Exports recorded ride data into standard GPX 1.1 format or JSON.
@MainActor
final class GPXExporter {
    static let shared = GPXExporter()
    
    private let context = PersistenceController.shared.containerContext
    private let logger = Logger(subsystem: "com.ktmnav.ios", category: "GPXExporter")
    
    private let gpxDateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd'T'HH:mm:ss'Z'"
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        return formatter
    }()
    
    private let displayDateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "dd MMM yyyy"
        return formatter
    }()
    
    func exportAsGpx(rideId: UUID) -> String? {
        let predicate = #Predicate<RideModel> { $0.id == rideId }
        var desc = FetchDescriptor<RideModel>(predicate: predicate)
        desc.fetchLimit = 1
        
        guard let ride = try? context.fetch(desc).first, !ride.gpsPoints.isEmpty else {
            logger.error("No ride or gps points found for export: \(rideId.uuidString)")
            return nil
        }
        
        let sortedPoints = ride.gpsPoints.sorted { $0.timestamp < $1.timestamp }
        
        var xml = ""
        xml.append("<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n")
        xml.append("<gpx version=\"1.1\" creator=\"KTM Nav iOS\" xmlns=\"http://www.topografix.com/GPX/1/1\">\n")
        xml.append("  <metadata>\n")
        xml.append("    <name>KTM Ride \(displayDateFormatter.string(from: ride.startTime))</name>\n")
        xml.append("    <desc>Ride recorded by KTM Nav iOS</desc>\n")
        xml.append("    <time>\(gpxDateFormatter.string(from: ride.startTime))</time>\n")
        xml.append("  </metadata>\n")
        xml.append("  <trk>\n")
        xml.append("    <name>\(ride.name ?? "Ride #\(ride.id.uuidString.prefix(6))")</name>\n")
        xml.append("    <type>motorcycle</type>\n")
        xml.append("    <trkseg>\n")
        
        for point in sortedPoints {
            xml.append("      <trkpt lat=\"\(point.latitude)\" lon=\"\(point.longitude)\">\n")
            xml.append("        <ele>\(point.altitude)</ele>\n")
            xml.append("        <time>\(gpxDateFormatter.string(from: point.timestamp))</time>\n")
            if point.speed > 0 {
                xml.append("        <extensions>\n")
                xml.append("          <speed>\(point.speed)</speed>\n")
                xml.append("        </extensions>\n")
            }
            xml.append("      </trkpt>\n")
        }
        
        xml.append("    </trkseg>\n")
        xml.append("  </trk>\n")
        xml.append("</gpx>")
        
        logger.info("Successfully exported ride \(rideId.uuidString) to GPX [\(sortedPoints.count) points]")
        return xml
    }
    
    func exportAsJson(rideId: UUID) -> String? {
        let predicate = #Predicate<RideModel> { $0.id == rideId }
        var desc = FetchDescriptor<RideModel>(predicate: predicate)
        desc.fetchLimit = 1
        
        guard let ride = try? context.fetch(desc).first else { return nil }
        
        let sortedPoints = ride.gpsPoints.sorted { $0.timestamp < $1.timestamp }
        
        struct ExportPoint: Codable {
            let lat: Double
            let lng: Double
            let alt: Double
            let speed: Float
            let heading: Float
            let timestamp: Int64
        }
        
        struct ExportRide: Codable {
            let rideId: String
            let startTime: Int64
            let endTime: Int64?
            let totalDistanceMeters: Double
            let maxSpeedKmh: Double
            let avgSpeedKmh: Double
            let points: [ExportPoint]
        }
        
        let exportPoints = sortedPoints.map {
            ExportPoint(
                lat: $0.latitude,
                lng: $0.longitude,
                alt: $0.altitude,
                speed: $0.speed,
                heading: $0.heading,
                timestamp: Int64($0.timestamp.timeIntervalSince1970 * 1000)
            )
        }
        
        let exportRide = ExportRide(
            rideId: ride.id.uuidString,
            startTime: Int64(ride.startTime.timeIntervalSince1970 * 1000),
            endTime: ride.endTime.map { Int64($0.timeIntervalSince1970 * 1000) },
            totalDistanceMeters: ride.totalDistanceMeters,
            maxSpeedKmh: ride.maxSpeedKmh,
            avgSpeedKmh: ride.avgSpeedKmh,
            points: exportPoints
        )
        
        let encoder = JSONEncoder()
        encoder.outputFormatting = .prettyPrinted
        if let data = try? encoder.encode(exportRide), let jsonStr = String(data: data, encoding: .utf8) {
            logger.info("Successfully exported ride \(rideId.uuidString) to JSON")
            return jsonStr
        }
        
        return nil
    }
}
