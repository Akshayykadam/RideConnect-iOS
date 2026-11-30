import Foundation
import CoreLocation

public enum POICategory: String, CaseIterable, Identifiable {
    case fuel = "Fuel"
    case repair = "Bike Repair"
    case cafe = "Cafe"
    case restaurant = "Food"
    case parking = "Parking"
    case hospital = "Hospital"

    public var id: String { rawValue }

    public var icon: String {
        switch self {
        case .fuel: return "fuelpump.fill"
        case .repair: return "wrench.and.screwdriver.fill"
        case .cafe: return "cup.and.saucer.fill"
        case .restaurant: return "fork.knife"
        case .parking: return "parkingsign"
        case .hospital: return "cross.case.fill"
        }
    }

    var overpassFilter: String {
        switch self {
        case .fuel: return #"["amenity"="fuel"]"#
        case .repair: return #"["shop"~"motorcycle|car_repair"]["name"]"#
        case .cafe: return #"["amenity"="cafe"]["name"]"#
        case .restaurant: return #"["amenity"~"restaurant|fast_food"]["name"]"#
        case .parking: return #"["amenity"="parking"]"#
        case .hospital: return #"["amenity"~"hospital|clinic"]["name"]"#
        }
    }

    var osmValue: String {
        switch self {
        case .fuel: return "fuel"
        case .repair: return "motorcycle_repair"
        case .cafe: return "cafe"
        case .restaurant: return "restaurant"
        case .parking: return "parking"
        case .hospital: return "hospital"
        }
    }
}

/// Overpass API POI service with multi-mirror failover for area & along-route corridor search.
public final class OverpassPOIService {
    public static let shared = OverpassPOIService()

    private let mirrors = [
        "https://overpass-api.de/api/interpreter",
        "https://overpass.kumi.systems/api/interpreter",
        "https://lz4.overpass-api.de/api/interpreter"
    ]
    private let session: URLSession

    private init() {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 6.0
        config.timeoutIntervalForResource = 8.0
        self.session = URLSession(configuration: config)
    }

    /// Searches for POIs of `category` within `radiusMeters` around `center`.
    public func searchArea(
        category: POICategory,
        center: CLLocationCoordinate2D,
        radiusMeters: Int = 5000,
        limit: Int = 25
    ) async -> [PhotonSearchResult] {
        let query = "[out:json][timeout:10];(node\(category.overpassFilter)(around:\(radiusMeters),\(center.latitude),\(center.longitude));way\(category.overpassFilter)(around:\(radiusMeters),\(center.latitude),\(center.longitude)););out center \(limit);"
        let results = await executeOverpassQuery(query, category: category, referenceCoord: center)
        if !results.isEmpty {
            return results
        }
        // Fallback to Photon if Overpass is rate-limited
        return await PhotonSearchService.shared.search(query: category.rawValue, bias: center, limit: 12)
    }

    /// Searches for POIs along an active route polyline (sampling start, 25%, 50%, 75%).
    public func searchAlongRoute(
        category: POICategory,
        routeCoordinates: [CLLocationCoordinate2D],
        maxDetourMeters: Double = 2500.0
    ) async -> [PhotonSearchResult] {
        guard routeCoordinates.count >= 2 else { return [] }

        let sampleIndices = [
            0,
            routeCoordinates.count / 4,
            routeCoordinates.count / 2,
            (routeCoordinates.count * 3) / 4
        ]
        var seenCoords: [CLLocationCoordinate2D] = []
        for idx in sampleIndices where idx < routeCoordinates.count {
            let pt = routeCoordinates[idx]
            if seenCoords.allSatisfy({
                CLLocation(latitude: $0.latitude, longitude: $0.longitude)
                    .distance(from: CLLocation(latitude: pt.latitude, longitude: pt.longitude)) > 3000
            }) {
                seenCoords.append(pt)
            }
        }

        var unionClauses = ""
        for pt in seenCoords {
            unionClauses += "node\(category.overpassFilter)(around:\(Int(maxDetourMeters)),\(pt.latitude),\(pt.longitude));"
            unionClauses += "way\(category.overpassFilter)(around:\(Int(maxDetourMeters)),\(pt.latitude),\(pt.longitude));"
        }
        let query = "[out:json][timeout:12];(\(unionClauses));out center 30;"
        let origin = routeCoordinates.first!
        return await executeOverpassQuery(query, category: category, referenceCoord: origin)
    }

    /// Looks up rich OSM metadata (opening hours, phone, website, category) for a tapped map point or POI.
    public func lookupNearestPlaceDetails(at coordinate: CLLocationCoordinate2D, nameHint: String? = nil) async -> PhotonSearchResult? {
        let query = "[out:json][timeout:6];(node(around:90,\(coordinate.latitude),\(coordinate.longitude))[\"name\"];way(around:90,\(coordinate.latitude),\(coordinate.longitude))[\"name\"];);out center 8;"
        guard let body = ("data=" + (query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? "")).data(using: .utf8) else {
            return nil
        }

        for mirror in mirrors {
            guard let url = URL(string: mirror) else { continue }
            var request = URLRequest(url: url)
            request.httpMethod = "POST"
            request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
            request.setValue("RideConnect-iOS/1.0", forHTTPHeaderField: "User-Agent")
            request.httpBody = body

            do {
                let (data, response) = try await session.data(for: request)
                guard let http = response as? HTTPURLResponse, http.statusCode == 200 else { continue }
                let parsed = parseOverpassJSON(data, category: .restaurant, referenceCoord: coordinate)
                if let hint = nameHint?.lowercased(),
                   let exact = parsed.first(where: { $0.title.lowercased().contains(hint) || hint.contains($0.title.lowercased()) }) {
                    return exact
                }
                if let first = parsed.first {
                    return first
                }
            } catch {
                continue
            }
        }
        return nil
    }

    private func executeOverpassQuery(
        _ query: String,
        category: POICategory,
        referenceCoord: CLLocationCoordinate2D
    ) async -> [PhotonSearchResult] {
        guard let body = ("data=" + (query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? "")).data(using: .utf8) else {
            return []
        }

        for mirror in mirrors {
            guard let url = URL(string: mirror) else { continue }
            var request = URLRequest(url: url)
            request.httpMethod = "POST"
            request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
            request.setValue("RideConnect-iOS/1.0", forHTTPHeaderField: "User-Agent")
            request.httpBody = body

            do {
                let (data, response) = try await session.data(for: request)
                guard let http = response as? HTTPURLResponse, http.statusCode == 200 else { continue }
                let parsed = parseOverpassJSON(data, category: category, referenceCoord: referenceCoord)
                if !parsed.isEmpty {
                    return parsed
                }
            } catch {
                continue
            }
        }
        return []
    }

    private func parseOverpassJSON(
        _ data: Data,
        category: POICategory,
        referenceCoord: CLLocationCoordinate2D
    ) -> [PhotonSearchResult] {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let elements = json["elements"] as? [[String: Any]] else {
            return []
        }

        let refLoc = CLLocation(latitude: referenceCoord.latitude, longitude: referenceCoord.longitude)
        var results: [(PhotonSearchResult, Double)] = []
        var seenNames = Set<String>()

        for el in elements {
            let lat: Double? = (el["lat"] as? Double) ?? ((el["center"] as? [String: Any])?["lat"] as? Double)
            let lon: Double? = (el["lon"] as? Double) ?? ((el["center"] as? [String: Any])?["lon"] as? Double)
            guard let latitude = lat, let longitude = lon else { continue }

            let tags = el["tags"] as? [String: String] ?? [:]
            let name = tags["name"] ?? tags["brand"] ?? category.rawValue
            let dedupKey = "\(name.lowercased())_\(Int(latitude * 1000))_\(Int(longitude * 1000))"
            guard !seenNames.contains(dedupKey) else { continue }
            seenNames.insert(dedupKey)

            let dist = refLoc.distance(from: CLLocation(latitude: latitude, longitude: longitude))
            let distLabel = dist >= 1000 ? String(format: "%.1f km away", dist / 1000.0) : "\(Int(dist)) m away"
            let street = [tags["addr:housenumber"], tags["addr:street"], tags["addr:city"]].compactMap { $0 }.joined(separator: ", ")
            let subtitle = street.isEmpty ? "\(category.rawValue) • \(distLabel)" : "\(street) • \(distLabel)"

            let phone = tags["phone"] ?? tags["contact:phone"]
            let website = tags["website"] ?? tags["contact:website"] ?? tags["url"]
            let hours = tags["opening_hours"]
            let osmVal = tags["amenity"] ?? tags["shop"] ?? tags["tourism"] ?? category.osmValue
            let stars = tags["stars"].flatMap(Double.init)

            let item = PhotonSearchResult(
                id: "ov_\(el["id"] ?? UUID().uuidString)",
                title: name,
                subtitle: subtitle,
                coordinate: CLLocationCoordinate2D(latitude: latitude, longitude: longitude),
                osmValue: osmVal,
                osmKey: "amenity",
                phone: phone,
                website: website,
                openingHours: hours,
                rating: stars,
                reviewCount: nil
            )
            results.append((item, dist))
        }

        return results.sorted { $0.1 < $1.1 }.map { $0.0 }
    }
}
