import Foundation
import CoreLocation

public final class OsrmRoutingService {
    private let baseUrl = "https://router.project-osrm.org/route/v1/driving"
    private let session: URLSession

    public init() {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 4.5
        config.timeoutIntervalForResource = 6.0
        self.session = URLSession(configuration: config)
    }

    public func calculateRoutes(waypoints: [GeoLatLng]) async throws -> [MapRoute] {
        guard waypoints.count >= 2 else {
            throw NSError(domain: "OSRM", code: 400, userInfo: [NSLocalizedDescriptionKey: "At least 2 waypoints required"])
        }

        let coordString = waypoints.map { String(format: "%.6f,%.6f", $0.longitude, $0.latitude) }.joined(separator: ";")
        let urlString = "\(baseUrl)/\(coordString)?overview=full&geometries=polyline6&steps=true&alternatives=3"
        guard let url = URL(string: urlString) else {
            throw NSError(domain: "OSRM", code: 400, userInfo: [NSLocalizedDescriptionKey: "Invalid URL"])
        }

        var request = URLRequest(url: url)
        request.setValue("RideConnect-iOS/1.0", forHTTPHeaderField: "User-Agent")

        let (data, response) = try await session.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode == 200 else {
            throw NSError(domain: "OSRM", code: 500, userInfo: [NSLocalizedDescriptionKey: "OSRM request failed"])
        }

        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let routesJson = json["routes"] as? [[String: Any]] else {
            return []
        }

        var results: [MapRoute] = []
        for (i, r) in routesJson.enumerated() {
            guard let geometryStr = r["geometry"] as? String else { continue }
            let coords = ValhallaRoutingService.decodePolyline6(geometryStr)
            guard coords.count >= 2 else { continue }

            let dist = r["distance"] as? Double ?? 0.0
            let dur = r["duration"] as? Double ?? 0.0
            let (steps, summary) = parseLegs(r["legs"] as? [[String: Any]] ?? [], fallbackCoords: coords, index: i)

            results.append(MapRoute(
                geometry: coords,
                totalDistanceMeters: dist,
                totalDurationSeconds: dur,
                provider: i == 0 ? "OSRM Primary" : "OSRM Alternate \(i)",
                summary: summary,
                routeLabel: nil,
                trafficSpans: [],
                navSteps: steps
            ))
        }
        return results
    }

    private func parseLegs(_ legs: [[String: Any]], fallbackCoords: [GeoLatLng], index: Int) -> ([NavRouteStep], String) {
        var navSteps: [NavRouteStep] = []
        var summary = "Highway Route"

        for (legIdx, leg) in legs.enumerated() {
            if legIdx == 0, let legSummary = leg["summary"] as? String, !legSummary.isEmpty {
                summary = "via \(legSummary)"
            }
            if let rawSteps = leg["steps"] as? [[String: Any]] {
                for rawStep in rawSteps {
                    let stepDist = rawStep["distance"] as? Double ?? 0.0
                    let roadName = rawStep["name"] as? String ?? ""
                    let maneuver = rawStep["maneuver"] as? [String: Any]
                    let mType = maneuver?["type"] as? String ?? "turn"
                    let mMod = maneuver?["modifier"] as? String ?? ""

                    var stepCoords: [CLLocationCoordinate2D] = []
                    if let stepGeomStr = rawStep["geometry"] as? String {
                        stepCoords = ValhallaRoutingService.decodePolyline6(stepGeomStr).map { $0.coordinate }
                    }
                    if stepCoords.isEmpty, let loc = maneuver?["location"] as? [Double], loc.count >= 2 {
                        stepCoords = [CLLocationCoordinate2D(latitude: loc[1], longitude: loc[0])]
                    }

                    let instruction = buildOSRMInstruction(type: mType, modifier: mMod, roadName: roadName)
                    navSteps.append(NavRouteStep(
                        instructions: instruction,
                        distance: stepDist,
                        notice: roadName.isEmpty ? nil : roadName,
                        coordinates: stepCoords
                    ))
                }
            }
        }

        if navSteps.isEmpty, let first = fallbackCoords.first, let last = fallbackCoords.last {
            navSteps.append(NavRouteStep(
                instructions: "Head toward destination",
                distance: 0,
                notice: summary,
                coordinates: [first.coordinate, last.coordinate]
            ))
        }

        return (navSteps, summary)
    }

    private func buildOSRMInstruction(type: String, modifier: String, roadName: String) -> String {
        let cleanRoad = roadName.trimmingCharacters(in: .whitespacesAndNewlines)
        let hasRoad = !cleanRoad.isEmpty
        let mod = modifier.trimmingCharacters(in: .whitespacesAndNewlines)

        switch type {
        case "depart":
            if mod.isEmpty {
                return hasRoad ? "Head on \(cleanRoad)" : "Head forward on route"
            }
            return hasRoad ? "Head \(mod) on \(cleanRoad)" : "Head \(mod)"
        case "arrive":
            return hasRoad ? "Arrive at \(cleanRoad)" : "Arrive at destination"
        case "roundabout", "rotary", "roundabout turn":
            return hasRoad ? "Enter roundabout onto \(cleanRoad)" : "Enter roundabout"
        case "fork":
            let dir = mod.isEmpty ? "ahead" : mod
            return hasRoad ? "Keep \(dir) at fork onto \(cleanRoad)" : "Keep \(dir) at fork"
        case "on ramp":
            let dir = mod.isEmpty ? "" : " \(mod)"
            return hasRoad ? "Take ramp\(dir) onto \(cleanRoad)" : "Take ramp\(dir)"
        case "off ramp":
            let dir = mod.isEmpty ? "" : " \(mod)"
            return hasRoad ? "Take exit\(dir) onto \(cleanRoad)" : "Take exit\(dir)"
        case "merge":
            return hasRoad ? "Merge onto \(cleanRoad)" : "Merge"
        case "continue", "new name":
            return hasRoad ? "Continue onto \(cleanRoad)" : "Continue straight"
        default:
            switch mod {
            case "uturn":
                return hasRoad ? "Make a U-turn onto \(cleanRoad)" : "Make a U-turn"
            case "sharp right":
                return hasRoad ? "Sharp right onto \(cleanRoad)" : "Sharp right"
            case "right":
                return hasRoad ? "Turn right onto \(cleanRoad)" : "Turn right"
            case "slight right":
                return hasRoad ? "Slight right onto \(cleanRoad)" : "Slight right"
            case "sharp left":
                return hasRoad ? "Sharp left onto \(cleanRoad)" : "Sharp left"
            case "left":
                return hasRoad ? "Turn left onto \(cleanRoad)" : "Turn left"
            case "slight left":
                return hasRoad ? "Slight left onto \(cleanRoad)" : "Slight left"
            case "straight":
                return hasRoad ? "Continue straight onto \(cleanRoad)" : "Continue straight"
            default:
                return hasRoad ? "Turn onto \(cleanRoad)" : "Continue on route"
            }
        }
    }
}
