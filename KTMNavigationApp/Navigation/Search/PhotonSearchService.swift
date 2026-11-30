import Foundation
import CoreLocation

public struct PhotonSearchResult: Identifiable, Equatable, Hashable {
    public let id: String
    public let title: String
    public let subtitle: String
    public let coordinate: CLLocationCoordinate2D
    public let osmValue: String?
    public let osmKey: String?
    public var phone: String? = nil
    public var website: String? = nil
    public var openingHours: String? = nil
    public var rating: Double? = nil
    public var reviewCount: Int? = nil

    public func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }

    public static func == (lhs: PhotonSearchResult, rhs: PhotonSearchResult) -> Bool {
        lhs.id == rhs.id &&
        lhs.title == rhs.title &&
        lhs.coordinate.latitude == rhs.coordinate.latitude &&
        lhs.coordinate.longitude == rhs.coordinate.longitude
    }
}

/// Komoot Photon OSM Autocomplete + Reverse Geocoding + Overpass Corridor POI Search
public final class PhotonSearchService {
    public static let shared = PhotonSearchService()
    private let session: URLSession

    private init() {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 4.0
        config.timeoutIntervalForResource = 5.0
        self.session = URLSession(configuration: config)
    }

    public func search(query: String, bias: CLLocationCoordinate2D?, limit: Int = 8) async -> [PhotonSearchResult] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }

        // 1. Primary: Google Maps (Vela) live autocomplete + place search
        let velaResults = await searchVela(query: trimmed, bias: bias, limit: limit)
        if !velaResults.isEmpty {
            return velaResults
        }

        // 2. Fallback: Komoot Photon OSM search
        return await searchPhotonOSM(query: trimmed, bias: bias, limit: limit)
    }

    private func searchPhotonOSM(query trimmed: String, bias: CLLocationCoordinate2D?, limit: Int) async -> [PhotonSearchResult] {
        var components = URLComponents(string: "https://photon.komoot.io/api/")!
        var items = [
            URLQueryItem(name: "q", value: trimmed),
            URLQueryItem(name: "limit", value: String(limit)),
            URLQueryItem(name: "lang", value: "en")
        ]
        if let bias = bias {
            items.append(URLQueryItem(name: "lat", value: String(format: "%.6f", bias.latitude)))
            items.append(URLQueryItem(name: "lon", value: String(format: "%.6f", bias.longitude)))
        }
        components.queryItems = items

        guard let url = components.url else { return [] }
        var request = URLRequest(url: url)
        request.setValue("RideConnect-iOS/1.0", forHTTPHeaderField: "User-Agent")

        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else { return [] }
            return parsePhotonGeoJSON(data)
        } catch {
            return []
        }
    }

    // MARK: - Vela (Google Maps) Live Autocomplete + Place Search

    private func searchVela(query: String, bias: CLLocationCoordinate2D?, limit: Int) async -> [PhotonSearchResult] {
        let center = bias ?? CLLocationCoordinate2D(latitude: 18.5204, longitude: 73.8567)

        async let suggestTask = fetchVelaSuggest(query: query, center: center)
        async let placesTask = fetchVelaPlaces(query: query, center: center)

        let (suggests, places) = await (suggestTask, placesTask)

        var merged: [PhotonSearchResult] = []
        for item in suggests + places {
            let isDup = merged.contains { existing in
                let sameName = existing.title.caseInsensitiveCompare(item.title) == .orderedSame
                let dLat = abs(existing.coordinate.latitude - item.coordinate.latitude)
                let dLon = abs(existing.coordinate.longitude - item.coordinate.longitude)
                return sameName && dLat < 0.001 && dLon < 0.001
            }
            if !isDup {
                merged.append(item)
                if merged.count >= limit { break }
            }
        }
        return merged
    }

    /// Fetches nearby Google Maps shops, cafes, restaurants, and landmarks for map label overlay.
    public func fetchVelaViewportPOIs(center: CLLocationCoordinate2D) async -> [PhotonSearchResult] {
        async let shopsTask = fetchVelaPlaces(query: "shops restaurants cafes", center: center)
        async let landmarksTask = fetchVelaPlaces(query: "places", center: center)
        let (shops, landmarks) = await (shopsTask, landmarksTask)

        var merged: [PhotonSearchResult] = []
        for item in shops + landmarks {
            let isDup = merged.contains { existing in
                let sameName = existing.title.caseInsensitiveCompare(item.title) == .orderedSame
                let dLat = abs(existing.coordinate.latitude - item.coordinate.latitude)
                let dLon = abs(existing.coordinate.longitude - item.coordinate.longitude)
                return sameName && dLat < 0.0008 && dLon < 0.0008
            }
            if !isDup {
                merged.append(item)
                if merged.count >= 35 { break }
            }
        }
        return merged
    }

    /// Google Maps `/s?tbm=map` live autocomplete (handles partial prefixes, roads, buildings, POIs).
    private func fetchVelaSuggest(query: String, center: CLLocationCoordinate2D) async -> [PhotonSearchResult] {
        let pb = "!2i10!4m8!1m3!1d50000!2d\(center.longitude)!3d\(center.latitude)!3m2!1i1024!2i768!4f13.1!7i20!10b1"
        var comps = URLComponents(string: "https://www.google.com/s")!
        comps.queryItems = [
            URLQueryItem(name: "tbm", value: "map"),
            URLQueryItem(name: "gs_ri", value: "maps"),
            URLQueryItem(name: "suggest", value: "p"),
            URLQueryItem(name: "authuser", value: "0"),
            URLQueryItem(name: "hl", value: "en"),
            URLQueryItem(name: "gl", value: "in"),
            URLQueryItem(name: "pb", value: pb),
            URLQueryItem(name: "q", value: query)
        ]
        guard let url = comps.url else { return [] }

        var request = URLRequest(url: url)
        request.setValue(
            "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36",
            forHTTPHeaderField: "User-Agent"
        )
        request.setValue("en-US,en;q=0.9", forHTTPHeaderField: "Accept-Language")

        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200,
                  var raw = String(data: data, encoding: .utf8) else { return [] }
            raw = stripXssGuard(raw)
            guard let jsonData = raw.data(using: .utf8),
                  let root = try? JSONSerialization.jsonObject(with: jsonData) as? [Any],
                  let entries = arrAt(root, [0, 1]) else { return [] }

            var results: [PhotonSearchResult] = []
            for (idx, entry) in entries.enumerated() {
                guard let ac = arrAt(entry, [22]),
                      let title = strAt(ac, [1, 0]), !title.isEmpty,
                      let lat = dblAt(ac, [11, 2]),
                      let lon = dblAt(ac, [11, 3]) else {
                    continue
                }
                let subtitle = strAt(ac, [2, 0]) ?? strAt(ac, [0, 0]) ?? String(format: "%.4f, %.4f", lat, lon)
                results.append(PhotonSearchResult(
                    id: "vela_ac_\(idx)_\(lat)_\(lon)",
                    title: title,
                    subtitle: subtitle,
                    coordinate: CLLocationCoordinate2D(latitude: lat, longitude: lon),
                    osmValue: nil,
                    osmKey: nil
                ))
            }
            return results
        } catch {
            return []
        }
    }

    /// Google Maps `/search?tbm=map` place search (handles categories, brands, full place nodes with ratings).
    private func fetchVelaPlaces(query: String, center: CLLocationCoordinate2D) async -> [PhotonSearchResult] {
        let cleanQ = query.replacingOccurrences(of: "!", with: " ")
        let pb = "!1s\(cleanQ)!4m8!1m3!1d5000!2d\(center.longitude)!3d\(center.latitude)!3m2!1i1024!2i768!4f13.1!7i20!10b1!12m52!1m5!18b1!30b1!31m1!1b1!34e1!2m4!5m1!6e2!20e3!39b1!6m25!32i1!49b1!63m0!66b1!85b1!114b1!149b1!206b1!209b1!212b1!216b1!222b1!223b1!232b1!234b1!235b1!244b1!246b1!250b1!253b1!260b1!266b1!273b1!281b1!291m0!10b1!12b1!13b1!14b1!16b1!17m1!3e1!20m3!5e2!6b1!14b1!46m1!1b0!96b1!99b1"
        var comps = URLComponents(string: "https://www.google.com/search")!
        comps.queryItems = [
            URLQueryItem(name: "tbm", value: "map"),
            URLQueryItem(name: "authuser", value: "0"),
            URLQueryItem(name: "hl", value: "en"),
            URLQueryItem(name: "gl", value: "in"),
            URLQueryItem(name: "q", value: query),
            URLQueryItem(name: "pb", value: pb)
        ]
        guard let url = comps.url else { return [] }

        var request = URLRequest(url: url)
        request.setValue(
            "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36",
            forHTTPHeaderField: "User-Agent"
        )
        request.setValue("en-US,en;q=0.9", forHTTPHeaderField: "Accept-Language")

        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200,
                  var raw = String(data: data, encoding: .utf8) else { return [] }
            raw = stripXssGuard(raw)
            guard let jsonData = raw.data(using: .utf8),
                  let root = try? JSONSerialization.jsonObject(with: jsonData) as? [Any] else { return [] }

            var nodes: [[Any]] = []
            if let list = arrAt(root, [0, 1]) {
                for item in list {
                    if let node = arrAt(item, [14]) {
                        nodes.append(node)
                    }
                }
            }
            if nodes.isEmpty, let list64 = arrAt(root, [64]) {
                for item in list64 {
                    if let node = arrAt(item, [1]) {
                        nodes.append(node)
                    }
                }
            }

            var results: [PhotonSearchResult] = []
            for (idx, node) in nodes.enumerated() {
                guard let title = strAt(node, [11]), !title.isEmpty,
                      let lat = dblAt(node, [9, 2]),
                      let lon = dblAt(node, [9, 3]) else {
                    continue
                }
                let address = strAt(node, [39]) ?? strAt(node, [18]) ?? String(format: "%.4f, %.4f", lat, lon)
                let category = strAt(node, [13, 0])
                let featureId = strAt(node, [10])
                let rating = dblAt(node, [4, 7])
                let reviewCount = intAt(node, [4, 8])
                let phone = strAt(node, [178, 0, 0])
                let website = strAt(node, [7, 0])

                results.append(PhotonSearchResult(
                    id: "vela_\(featureId ?? "\(idx)")_\(lat)_\(lon)",
                    title: title,
                    subtitle: address,
                    coordinate: CLLocationCoordinate2D(latitude: lat, longitude: lon),
                    osmValue: mapVelaCategoryToOsmValue(category),
                    osmKey: nil,
                    phone: phone,
                    website: website,
                    openingHours: nil,
                    rating: rating,
                    reviewCount: reviewCount
                ))
            }
            return results
        } catch {
            return []
        }
    }

    private func mapVelaCategoryToOsmValue(_ cat: String?) -> String? {
        guard let lower = cat?.lowercased() else { return nil }
        if lower.contains("petrol") || lower.contains("fuel") || lower.contains("gas station") { return "fuel" }
        if lower.contains("ev ") || lower.contains("electric vehicle") || lower.contains("charging") { return "charging_station" }
        if lower.contains("cafe") || lower.contains("coffee") { return "cafe" }
        if lower.contains("restaurant") || lower.contains("dining") || lower.contains("fast food") || lower.contains("bakery") { return "restaurant" }
        if lower.contains("hotel") || lower.contains("resort") || lower.contains("hostel") { return "hotel" }
        if lower.contains("parking") { return "parking" }
        if lower.contains("hospital") || lower.contains("clinic") { return "hospital" }
        if lower.contains("pharmacy") || lower.contains("chemist") { return "pharmacy" }
        if lower.contains("police") { return "police" }
        if lower.contains("repair") || lower.contains("garage") || lower.contains("motorcycle") { return "motorcycle_repair" }
        return nil
    }

    private func stripXssGuard(_ body: String) -> String {
        for prefix in [")]}'\n", ")]}',\n", ")]}'", ")]}"] {
            if body.hasPrefix(prefix) {
                return String(body.dropFirst(prefix.count)).trimmingCharacters(in: .newlines)
            }
        }
        return body
    }

    private func valAt(_ root: Any?, _ path: [Int]) -> Any? {
        var cur: Any? = root
        for idx in path {
            guard let arr = cur as? [Any], idx >= 0, idx < arr.count else { return nil }
            cur = arr[idx]
        }
        return (cur is NSNull) ? nil : cur
    }

    private func arrAt(_ root: Any?, _ path: [Int]) -> [Any]? { valAt(root, path) as? [Any] }
    private func strAt(_ root: Any?, _ path: [Int]) -> String? { valAt(root, path) as? String }
    private func dblAt(_ root: Any?, _ path: [Int]) -> Double? {
        if let d = valAt(root, path) as? Double { return d }
        if let n = valAt(root, path) as? NSNumber { return n.doubleValue }
        return nil
    }
    private func intAt(_ root: Any?, _ path: [Int]) -> Int? {
        if let i = valAt(root, path) as? Int { return i }
        if let n = valAt(root, path) as? NSNumber { return n.intValue }
        return nil
    }

    public func reverseGeocode(coordinate: CLLocationCoordinate2D) async -> PhotonSearchResult? {
        var components = URLComponents(string: "https://photon.komoot.io/reverse")!
        components.queryItems = [
            URLQueryItem(name: "lat", value: String(format: "%.6f", coordinate.latitude)),
            URLQueryItem(name: "lon", value: String(format: "%.6f", coordinate.longitude)),
            URLQueryItem(name: "lang", value: "en")
        ]
        guard let url = components.url else { return nil }
        var request = URLRequest(url: url)
        request.setValue("RideConnect-iOS/1.0", forHTTPHeaderField: "User-Agent")

        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else { return nil }
            return parsePhotonGeoJSON(data).first
        } catch {
            return nil
        }
    }

    private func parsePhotonGeoJSON(_ data: Data) -> [PhotonSearchResult] {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let features = json["features"] as? [[String: Any]] else {
            return []
        }

        var results: [PhotonSearchResult] = []
        for (idx, feature) in features.enumerated() {
            guard let geometry = feature["geometry"] as? [String: Any],
                  let coords = geometry["coordinates"] as? [Double],
                  coords.count >= 2,
                  let props = feature["properties"] as? [String: Any] else {
                continue
            }

            let lon = coords[0]
            let lat = coords[1]
            let name = props["name"] as? String
            let street = props["street"] as? String
            let houseNumber = props["housenumber"] as? String
            let district = props["district"] as? String
            let city = props["city"] as? String ?? props["town"] as? String ?? props["village"] as? String
            let state = props["state"] as? String
            let country = props["country"] as? String

            let streetFull = [houseNumber, street].compactMap { $0 }.joined(separator: " ")
            let title = name ?? (!streetFull.isEmpty ? streetFull : (city ?? "Selected Location"))
            let subtitleParts = [
                name != nil && !streetFull.isEmpty ? streetFull : nil,
                district,
                city != title ? city : nil,
                state,
                country
            ].compactMap { $0 }.filter { !$0.isEmpty }

            let subtitle = subtitleParts.isEmpty ? String(format: "%.4f, %.4f", lat, lon) : subtitleParts.joined(separator: ", ")
            let osmId = props["osm_id"].map { "\($0)" } ?? "\(idx)"

            results.append(PhotonSearchResult(
                id: "\(osmId)_\(lat)_\(lon)",
                title: title,
                subtitle: subtitle,
                coordinate: CLLocationCoordinate2D(latitude: lat, longitude: lon),
                osmValue: props["osm_value"] as? String,
                osmKey: props["osm_key"] as? String
            ))
        }
        return results
    }
}
