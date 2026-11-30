import Foundation
import CoreLocation
import MapKit

public struct EnrichedPlaceMetadata {
    public var name: String?
    public var phoneNumber: String?
    public var websiteURL: URL?
    public var openingHours: String?
    public var isOpenNow: Bool?
    public var statusDetail: String?
    public var weeklyHours: [String] = []
    public var priceText: String?
    public var editorialSummary: String?
    public var photoUrls: [String] = []
    public var featureId: String?
    public var reviews: [PlaceReview] = []
    public var rating: Double?
    public var reviewCount: Int?
    public var categoryIcon: String?
    public var categoryName: String?
    public var address: String?
}

/// Enriches tapped/searched places in-app using Vela's rich place-details & reviews protocol,
/// with Overpass OSM, Nominatim extratags, and MKLocalSearch fallbacks.
public final class PlaceEnrichmentService {
    public static let shared = PlaceEnrichmentService()
    private let session: URLSession

    private init() {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 3.5
        config.timeoutIntervalForResource = 5.0
        self.session = URLSession(configuration: config)
    }

    private func withTimeout<T>(seconds: Double, operation: @escaping () async -> T?) async -> T? {
        await withTaskGroup(of: T?.self) { group in
            group.addTask { await operation() }
            group.addTask {
                try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
                return nil
            }
            let first = await group.next() ?? nil
            group.cancelAll()
            return first
        }
    }

    public func enrich(name: String, addressHint: String? = nil, coordinate: CLLocationCoordinate2D) async -> EnrichedPlaceMetadata {
        let cleanName = (name == "Dropped Pin" || name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) ? nil : name

        async let velaTask = fetchVelaPlaceDetails(name: cleanName, addressHint: addressHint, coordinate: coordinate)
        async let mkTask = lookupMKMapItem(name: name, coordinate: coordinate)

        let (vela, mk) = await (velaTask, mkTask)
        var meta = vela ?? EnrichedPlaceMetadata()

        // Only query OSM fallbacks (with a strict 2.5s cap) if Vela didn't return rich data
        let hasRichVela = (meta.rating != nil || meta.phoneNumber != nil || meta.statusDetail != nil || !meta.weeklyHours.isEmpty || meta.featureId != nil)
        if !hasRichVela {
            async let overpassTask: PhotonSearchResult? = withTimeout(seconds: 2.5) {
                await OverpassPOIService.shared.lookupNearestPlaceDetails(at: coordinate, nameHint: cleanName)
            }
            async let nominatimTask: EnrichedPlaceMetadata? = withTimeout(seconds: 2.5) {
                await self.lookupNominatimExtratags(coordinate: coordinate)
            }
            let (ov, nom) = await (overpassTask, nominatimTask)

            if let ov = ov {
                let (icon, cat) = PlaceInfo.categoryDetails(forOsmValue: ov.osmValue, osmKey: ov.osmKey)
                if meta.categoryIcon == nil { meta.categoryIcon = icon }
                if meta.categoryName == nil { meta.categoryName = cat }
                if meta.phoneNumber == nil { meta.phoneNumber = ov.phone }
                if meta.websiteURL == nil, let web = ov.website { meta.websiteURL = URL(string: web) }
                if meta.openingHours == nil { meta.openingHours = ov.openingHours }
                if meta.rating == nil { meta.rating = ov.rating }
                if meta.address == nil || meta.address?.isEmpty == true { meta.address = ov.subtitle }
            }

            if let nom = nom {
                if meta.phoneNumber == nil { meta.phoneNumber = nom.phoneNumber }
                if meta.websiteURL == nil { meta.websiteURL = nom.websiteURL }
                if meta.openingHours == nil { meta.openingHours = nom.openingHours }
                if meta.rating == nil { meta.rating = nom.rating }
                if meta.address == nil || meta.address?.isEmpty == true { meta.address = nom.address }
            }
        }

        if let mk = mk {
            if meta.phoneNumber == nil { meta.phoneNumber = mk.phoneNumber }
            if meta.websiteURL == nil { meta.websiteURL = mk.url }
            if meta.categoryName == nil, let cat = mk.pointOfInterestCategory {
                let (icon, catName) = PlaceInfo.categoryDetails(for: cat)
                meta.categoryIcon = icon
                meta.categoryName = catName
            }
            if meta.address == nil || meta.address?.isEmpty == true {
                meta.address = PlaceInfo.formatPlacemark(mk.placemark)
            }
        }

        if meta.statusDetail == nil, let hours = meta.openingHours, !hours.isEmpty {
            let (isOpen, detail) = Self.evaluateOpeningHours(hours)
            meta.isOpenNow = isOpen
            meta.statusDetail = detail
        }

        // Fetch customer reviews if we resolved a featureId ("0xHIGH:0xLOW")
        if let fid = meta.featureId, fid.contains(":"), meta.reviews.isEmpty {
            meta.reviews = await fetchReviews(featureId: fid)
        }

        return meta
    }

    // MARK: - Vela In-App Rich Place Details & Reviews

    private func fetchVelaPlaceDetails(
        name: String?,
        addressHint: String?,
        coordinate: CLLocationCoordinate2D
    ) async -> EnrichedPlaceMetadata? {
        let query: String
        if let n = name, !n.isEmpty {
            let cleanAddr = addressHint?
                .replacingOccurrences(of: ",", with: " ")
                .components(separatedBy: .whitespaces)
                .filter { !$0.isEmpty }
                .prefix(4)
                .joined(separator: " ")
            query = (cleanAddr?.isEmpty == false) ? "\(n) \(cleanAddr!)" : n
        } else {
            query = String(format: "%.6f,%.6f", coordinate.latitude, coordinate.longitude)
        }

        let pb = "!1s\(query.replacingOccurrences(of: "!", with: " "))!4m8!1m3!1d5000!2d\(coordinate.longitude)!3d\(coordinate.latitude)!3m2!1i1024!2i768!4f13.1!7i20!10b1!12m52!1m5!18b1!30b1!31m1!1b1!34e1!2m4!5m1!6e2!20e3!39b1!6m25!32i1!49b1!63m0!66b1!85b1!114b1!149b1!206b1!209b1!212b1!216b1!222b1!223b1!232b1!234b1!235b1!244b1!246b1!250b1!253b1!260b1!266b1!273b1!281b1!291m0!10b1!12b1!13b1!14b1!16b1!17m1!3e1!20m3!5e2!6b1!14b1!46m1!1b0!96b1!99b1"

        var comps = URLComponents(string: "https://www.google.com/search")!
        comps.queryItems = [
            URLQueryItem(name: "tbm", value: "map"),
            URLQueryItem(name: "authuser", value: "0"),
            URLQueryItem(name: "hl", value: "en"),
            URLQueryItem(name: "gl", value: "us"),
            URLQueryItem(name: "q", value: query),
            URLQueryItem(name: "pb", value: pb)
        ]
        guard let url = comps.url else { return nil }

        var request = URLRequest(url: url)
        request.setValue(
            "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36",
            forHTTPHeaderField: "User-Agent"
        )
        request.setValue("en-US,en;q=0.9", forHTTPHeaderField: "Accept-Language")

        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200,
                  var raw = String(data: data, encoding: .utf8) else {
                return nil
            }
            raw = stripXssGuard(raw)
            guard let jsonData = raw.data(using: .utf8),
                  let root = try? JSONSerialization.jsonObject(with: jsonData) as? [Any] else {
                return nil
            }

            guard let placeNode = extractBestPlaceNode(from: root, targetCoord: coordinate, nameHint: name) else {
                return nil
            }
            return parseVelaPlaceNode(placeNode)
        } catch {
            return nil
        }
    }

    private func extractBestPlaceNode(
        from root: [Any],
        targetCoord: CLLocationCoordinate2D,
        nameHint: String?
    ) -> [Any]? {
        // 1. Multi-result list at root[64]
        if let list = arrAt(root, [64]), !list.isEmpty {
            let candidates = list.compactMap { entry -> ([Any], Double)? in
                guard let entryArr = entry as? [Any],
                      let node = arrAt(entryArr, [1]),
                      let lat = dblAt(node, [9, 2]),
                      let lon = dblAt(node, [9, 3]) else { return nil }
                let dist = CLLocation(latitude: lat, longitude: lon)
                    .distance(from: CLLocation(latitude: targetCoord.latitude, longitude: targetCoord.longitude))
                return (node, dist)
            }
            if let hint = nameHint?.lowercased(),
               let named = candidates.first(where: { (strAt($0.0, [11])?.lowercased().contains(hint) ?? false) && $0.1 < 5000 }) {
                return named.0
            }
            if let closest = candidates.min(by: { $0.1 < $1.1 }), closest.1 < 3000 {
                return closest.0
            }
        }

        // 2. Single focused result at root[0][1][0][14]
        if let single = arrAt(root, [0, 1, 0, 14]) {
            return single
        }

        // 3. "At this place" list at root[0][1][0][14][68]
        if let atPlace = arrAt(root, [0, 1, 0, 14, 68]),
           let first = atPlace.first as? [Any],
           let node = arrAt(first, [0]) {
            return node
        }
        return nil
    }

    private func parseVelaPlaceNode(_ node: [Any]) -> EnrichedPlaceMetadata {
        var meta = EnrichedPlaceMetadata()
        meta.name = strAt(node, [11])
        meta.address = strAt(node, [39])
        if let cat = strAt(node, [13, 0]) {
            meta.categoryName = cat
            meta.categoryIcon = iconForCategoryName(cat)
        }
        meta.rating = dblAt(node, [4, 7])
        meta.reviewCount = intAt(node, [4, 8])
        meta.priceText = strAt(node, [4, 2])
        meta.phoneNumber = strAt(node, [178, 0, 0])
        if let web = strAt(node, [7, 0]), web.hasPrefix("http") {
            meta.websiteURL = URL(string: web)
        }
        meta.featureId = strAt(node, [10])
        meta.editorialSummary = strAt(node, [32, 1, 1]) ?? strAt(node, [154, 0, 0])

        let richStatus = strAt(node, [203, 1, 4, 0])
        let s118 = strAt(node, [118, 0, 3, 1, 4, 0])
        let openStatus = strAt(node, [203, 1, 8, 0])
        let statusStr = richStatus ?? s118 ?? openStatus
        meta.statusDetail = statusStr
        meta.isOpenNow = Self.parseOpenNowStatus(statusStr)

        if let days = arrAt(node, [203, 0]) ?? arrAt(node, [118, 0, 3, 0]) {
            meta.weeklyHours = days.compactMap { dayAny -> String? in
                guard let day = dayAny as? [Any],
                      let dayName = strAt(day, [0]),
                      let ranges = arrAt(day, [3]) else { return nil }
                let hrs = ranges.compactMap { ($0 as? [Any]).flatMap { strAt($0, [0]) } }
                    .filter { !$0.isEmpty }
                    .joined(separator: ", ")
                guard !hrs.isEmpty else { return nil }
                return "\(dayName): \(hrs)"
            }
        }

        if let photosArr = arrAt(node, [72, 0]) {
            meta.photoUrls = photosArr.compactMap { item -> String? in
                guard let arr = item as? [Any],
                      let rawUrl = strAt(arr, [6, 0]),
                      rawUrl.hasPrefix("http") else { return nil }
                return resizeFifeUrl(rawUrl)
            }.prefix(8).map { $0 }
        }

        if meta.photoUrls.isEmpty, let altPhotos = arrAt(node, [75, 0, 0, 2]) {
            meta.photoUrls = altPhotos.compactMap { item -> String? in
                guard let arr = item as? [Any],
                      let rawUrl = strAt(arr, [0, 2, 0]),
                      rawUrl.hasPrefix("http"),
                      !rawUrl.contains("/a-/") else { return nil }
                return resizeFifeUrl(rawUrl)
            }.prefix(8).map { $0 }
        }

        return meta
    }

    public func fetchReviews(featureId: String) async -> [PlaceReview] {
        let parts = featureId.split(separator: ":")
        guard parts.count == 2 else { return [] }
        let hexHigh = String(parts[0]).replacingOccurrences(of: "0x", with: "")
        let hexLow = String(parts[1]).replacingOccurrences(of: "0x", with: "")
        guard let high = UInt64(hexHigh, radix: 16),
              let low = UInt64(hexLow, radix: 16) else { return [] }

        let pb = "!1m2!1y\(high)!2y\(low)!2m2!1i10!2i0!3e1!4m5!3b1!4b1!5b1!6b1!7b1!5m2!1sRideConnect!7e81"
        var comps = URLComponents(string: "https://www.google.com/maps/preview/review/listentitiesreviews")!
        comps.queryItems = [
            URLQueryItem(name: "authuser", value: "0"),
            URLQueryItem(name: "hl", value: "en"),
            URLQueryItem(name: "gl", value: "us"),
            URLQueryItem(name: "pb", value: pb)
        ]
        guard let url = comps.url else { return [] }

        var request = URLRequest(url: url)
        request.setValue(
            "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36",
            forHTTPHeaderField: "User-Agent"
        )

        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200,
                  var raw = String(data: data, encoding: .utf8) else {
                return []
            }
            raw = stripXssGuard(raw)
            guard let jsonData = raw.data(using: .utf8),
                  let root = try? JSONSerialization.jsonObject(with: jsonData) as? [Any],
                  let reviewsArr = arrAt(root, [2]) else {
                return []
            }

            return reviewsArr.enumerated().compactMap { idx, item -> PlaceReview? in
                guard let rv = item as? [Any],
                      let author = strAt(rv, [0, 1]) else { return nil }
                let rating = intAt(rv, [4]) ?? 5
                let relTime = strAt(rv, [1])
                let text = strAt(rv, [3])?.trimmingCharacters(in: .whitespacesAndNewlines)
                return PlaceReview(
                    id: "rev_\(idx)_\(author)",
                    author: author,
                    rating: rating,
                    relativeTime: relTime,
                    text: (text?.isEmpty == false) ? text : nil
                )
            }
        } catch {
            return []
        }
    }

    // MARK: - Fallback Sources (Nominatim + MKLocalSearch)

    private func lookupNominatimExtratags(coordinate: CLLocationCoordinate2D) async -> EnrichedPlaceMetadata? {
        let urlString = String(
            format: "https://nominatim.openstreetmap.org/reverse?format=jsonv2&extratags=1&lat=%.6f&lon=%.6f",
            coordinate.latitude,
            coordinate.longitude
        )
        guard let url = URL(string: urlString) else { return nil }
        var request = URLRequest(url: url)
        request.setValue("RideConnect-iOS/1.0", forHTTPHeaderField: "User-Agent")

        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200,
                  let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                return nil
            }
            let tags = json["extratags"] as? [String: Any] ?? [:]
            var meta = EnrichedPlaceMetadata()
            meta.phoneNumber = (tags["phone"] as? String) ?? (tags["contact:phone"] as? String)
            if let web = (tags["website"] as? String) ?? (tags["contact:website"] as? String) {
                meta.websiteURL = URL(string: web)
            }
            meta.openingHours = tags["opening_hours"] as? String
            if let starsStr = tags["stars"] as? String, let stars = Double(starsStr) {
                meta.rating = stars
            }
            meta.address = json["display_name"] as? String
            return meta
        } catch {
            return nil
        }
    }

    private func lookupMKMapItem(name: String, coordinate: CLLocationCoordinate2D) async -> MKMapItem? {
        guard name != "Dropped Pin", !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return nil
        }
        return await withCheckedContinuation { continuation in
            let request = MKLocalSearch.Request()
            request.naturalLanguageQuery = name
            request.region = MKCoordinateRegion(
                center: coordinate,
                span: MKCoordinateSpan(latitudeDelta: 0.02, longitudeDelta: 0.02)
            )
            let search = MKLocalSearch(request: request)
            search.start { response, _ in
                continuation.resume(returning: response?.mapItems.first)
            }
        }
    }

    // MARK: - Helpers

    private func stripXssGuard(_ body: String) -> String {
        for prefix in [")]}'\n", ")]}',\n", ")]}'", ")]}"] {
            if body.hasPrefix(prefix) {
                return String(body.dropFirst(prefix.count)).trimmingCharacters(in: .newlines)
            }
        }
        return body
    }

    private func resizeFifeUrl(_ url: String) -> String {
        let pattern = #"=[swh]\d[\w-]*$"#
        if let range = url.range(of: pattern, options: .regularExpression) {
            return String(url[..<range.lowerBound]) + "=w600-h400-k-no"
        }
        return url + "=w600-h400-k-no"
    }

    private func iconForCategoryName(_ cat: String) -> String {
        let lower = cat.lowercased()
        if lower.contains("cafe") || lower.contains("coffee") { return "cup.and.saucer.fill" }
        if lower.contains("restaurant") || lower.contains("food") || lower.contains("bakery") { return "fork.knife" }
        if lower.contains("gas") || lower.contains("fuel") || lower.contains("petrol") { return "fuelpump.fill" }
        if lower.contains("repair") || lower.contains("garage") || lower.contains("motorcycle") { return "wrench.and.screwdriver.fill" }
        if lower.contains("hospital") || lower.contains("clinic") { return "cross.case.fill" }
        if lower.contains("hotel") || lower.contains("resort") { return "bed.double.fill" }
        if lower.contains("parking") { return "parkingsign" }
        return "mappin.and.ellipse"
    }

    public static func parseOpenNowStatus(_ status: String?) -> Bool? {
        guard let s = status?.trimmingCharacters(in: .whitespacesAndNewlines), !s.isEmpty else { return nil }
        let closedPrefixes = ["Closed", "Opens", "Opening", "Temporarily", "Permanently"]
        if closedPrefixes.contains(where: { s.hasPrefix($0) }) { return false }
        let openPrefixes = ["Open", "Closes", "Closing"]
        if openPrefixes.contains(where: { s.hasPrefix($0) }) { return true }
        return nil
    }

    public static func evaluateOpeningHours(_ raw: String, now: Date = Date()) -> (isOpen: Bool?, detail: String) {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed == "24/7" { return (true, "Open 24 hours") }
        let pattern = #"(\d{1,2}):(\d{2})\s*-\s*(\d{1,2}):(\d{2})"#
        if let regex = try? NSRegularExpression(pattern: pattern),
           let match = regex.firstMatch(in: trimmed, range: NSRange(trimmed.startIndex..., in: trimmed)),
           let r1 = Range(match.range(at: 1), in: trimmed),
           let r2 = Range(match.range(at: 2), in: trimmed),
           let r3 = Range(match.range(at: 3), in: trimmed),
           let r4 = Range(match.range(at: 4), in: trimmed),
           let openH = Int(trimmed[r1]), let openM = Int(trimmed[r2]),
           let closeH = Int(trimmed[r3]), let closeM = Int(trimmed[r4]) {
            let comps = Calendar.current.dateComponents([.hour, .minute], from: now)
            let currentMins = (comps.hour ?? 12) * 60 + (comps.minute ?? 0)
            let openMins = openH * 60 + openM
            let closeMins = closeH * 60 + closeM
            let isOpen = closeMins > openMins
                ? (currentMins >= openMins && currentMins < closeMins)
                : (currentMins >= openMins || currentMins < closeMins)
            return (isOpen, isOpen ? "Open now • Closes \(formatTime(hour: closeH, minute: closeM))" : "Closed • Opens \(formatTime(hour: openH, minute: openM))")
        }
        return (nil, trimmed)
    }

    private static func formatTime(hour: Int, minute: Int) -> String {
        let h = hour % 24
        let period = h >= 12 ? "PM" : "AM"
        let displayH = h == 0 ? 12 : (h > 12 ? h - 12 : h)
        return minute == 0 ? "\(displayH) \(period)" : String(format: "%d:%02d %@", displayH, minute, period)
    }

    // MARK: - Null-safe Positional JSON Array Walkers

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
}
