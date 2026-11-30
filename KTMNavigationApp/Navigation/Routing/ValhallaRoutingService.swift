import Foundation
import CoreLocation

public final class ValhallaRoutingService {
    private let primaryUrl = URL(string: "https://valhalla1.openstreetmap.de/route")!
    private let fallbackUrl = URL(string: "https://valhalla.openstreetmap.de/route")!
    private let session: URLSession

    public init() {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 4.5
        config.timeoutIntervalForResource = 6.0
        self.session = URLSession(configuration: config)
    }

    public func calculateRoutes(waypoints: [GeoLatLng]) async throws -> [MapRoute] {
        guard waypoints.count >= 2 else {
            throw NSError(domain: "Valhalla", code: 400, userInfo: [NSLocalizedDescriptionKey: "At least 2 waypoints required"])
        }

        let locations = waypoints.map { ["lat": $0.latitude, "lon": $0.longitude] }
        let payload: [String: Any] = [
            "locations": locations,
            "costing": "motorcycle",
            "alternates": 2,
            "costing_options": [
                "motorcycle": [
                    "use_highways": 1.0,
                    "use_tolls": 0.8,
                    "use_hills": 0.5,
                    "use_trails": 0.0
                ]
            ],
            "directions_options": [
                "units": "km",
                "language": "en-US"
            ]
        ]

        let bodyData = try JSONSerialization.data(withJSONObject: payload)

        for endpoint in [primaryUrl, fallbackUrl] {
            var request = URLRequest(url: endpoint)
            request.httpMethod = "POST"
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.setValue("RideConnect-iOS/1.0", forHTTPHeaderField: "User-Agent")
            request.httpBody = bodyData

            do {
                let (data, response) = try await session.data(for: request)
                if let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode == 200 {
                    let parsed = try parseValhallaResponse(data)
                    if !parsed.isEmpty {
                        return parsed
                    }
                }
            } catch {
                continue
            }
        }

        throw NSError(domain: "Valhalla", code: 500, userInfo: [NSLocalizedDescriptionKey: "Valhalla returned invalid response"])
    }

    private func parseValhallaResponse(_ data: Data) throws -> [MapRoute] {
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let trip = json["trip"] as? [String: Any],
              let legs = trip["legs"] as? [[String: Any]] else {
            return []
        }

        var routes: [MapRoute] = []

        if let primaryRoute = parseTripLegs(legs, summary: trip["summary"] as? [String: Any], provider: "Valhalla Primary") {
            routes.append(primaryRoute)
        }

        if let alternates = json["alternates"] as? [[String: Any]] {
            for (idx, alt) in alternates.enumerated() {
                if let altTrip = alt["trip"] as? [String: Any],
                   let altLegs = altTrip["legs"] as? [[String: Any]],
                   let altRoute = parseTripLegs(altLegs, summary: altTrip["summary"] as? [String: Any], provider: "Valhalla Alt \(idx + 1)") {
                    routes.append(altRoute)
                }
            }
        }
        return routes
    }

    private func parseTripLegs(_ legs: [[String: Any]], summary: [String: Any]?, provider: String) -> MapRoute? {
        var fullCoords: [GeoLatLng] = []
        var steps: [NavRouteStep] = []
        var primaryRoadName: String?

        for (legIndex, leg) in legs.enumerated() {
            guard let shape = leg["shape"] as? String else { continue }
            let legCoords = Self.decodePolyline6(shape)
            guard !legCoords.isEmpty else { continue }

            let baseOffset = fullCoords.count
            fullCoords.append(contentsOf: legCoords)

            if let maneuvers = leg["maneuvers"] as? [[String: Any]] {
                for m in maneuvers {
                    let instr = m["instruction"] as? String ?? "Follow route"
                    let lenMeters = (m["length"] as? Double ?? 0.0) * 1000.0
                    let streetNames = m["street_names"] as? [String]
                    let road = streetNames?.first ?? ""
                    if primaryRoadName == nil, !road.isEmpty {
                        primaryRoadName = road
                    }
                    let beginIdx = (m["begin_shape_index"] as? Int ?? 0) + baseOffset
                    let endIdx = (m["end_shape_index"] as? Int ?? (legCoords.count - 1)) + baseOffset

                    let stepCoords: [CLLocationCoordinate2D]
                    if beginIdx <= endIdx && endIdx < fullCoords.count {
                        stepCoords = fullCoords[beginIdx...endIdx].map { $0.coordinate }
                    } else if let last = fullCoords.last {
                        stepCoords = [last.coordinate]
                    } else {
                        stepCoords = []
                    }

                    steps.append(NavRouteStep(
                        instructions: instr,
                        distance: lenMeters,
                        notice: road.isEmpty ? nil : road,
                        coordinates: stepCoords
                    ))
                }
            }

            if legIndex < legs.count - 1, let wpCoord = legCoords.last?.coordinate {
                steps.append(NavRouteStep(
                    instructions: "Arrive at Stop \(legIndex + 1)",
                    distance: 50.0,
                    notice: "Waypoint \(legIndex + 1)",
                    coordinates: [wpCoord]
                ))
            }
        }

        guard fullCoords.count >= 2 else { return nil }

        let distKm = summary?["length"] as? Double ?? 0.0
        let timeSec = summary?["time"] as? Double ?? 0.0
        let routeSummary = primaryRoadName.map { "via \($0)" } ?? "Motorcycle Route"

        return MapRoute(
            geometry: fullCoords,
            totalDistanceMeters: distKm * 1000.0,
            totalDurationSeconds: timeSec,
            provider: provider,
            summary: routeSummary,
            routeLabel: nil,
            trafficSpans: [],
            navSteps: steps
        )
    }

    /// Polyline6 decoder for Valhalla shape format
    public static func decodePolyline6(_ encoded: String) -> [GeoLatLng] {
        var coordinates: [GeoLatLng] = []
        var index = encoded.startIndex
        var lat = 0
        var lng = 0

        while index < encoded.endIndex {
            var shift = 0
            var result = 0
            var byte: Int

            repeat {
                guard index < encoded.endIndex else { break }
                byte = Int(encoded[index].asciiValue ?? 63) - 63
                index = encoded.index(after: index)
                result |= (byte & 0x1F) << shift
                shift += 5
            } while byte >= 0x20

            let deltaLat = (result & 1) != 0 ? ~(result >> 1) : (result >> 1)
            lat += deltaLat

            shift = 0
            result = 0

            repeat {
                guard index < encoded.endIndex else { break }
                byte = Int(encoded[index].asciiValue ?? 63) - 63
                index = encoded.index(after: index)
                result |= (byte & 0x1F) << shift
                shift += 5
            } while byte >= 0x20

            let deltaLng = (result & 1) != 0 ? ~(result >> 1) : (result >> 1)
            lng += deltaLng

            coordinates.append(GeoLatLng(latitude: Double(lat) / 1e6, longitude: Double(lng) / 1e6))
        }
        return coordinates
    }
}
