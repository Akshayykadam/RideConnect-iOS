import Foundation
import CoreLocation
import os.log

/// Parses Google Maps shared links, geo URIs, and coordinate strings into coordinates or search queries on iOS.
/// Ported from Android's GoogleMapsUrlParser.kt for full 100% parity.
enum GoogleMapsUrlParser {
    
    struct ParsedLocation {
        let coordinate: CLLocationCoordinate2D
        let title: String
    }
    
    enum ParseResult {
        case location(ParsedLocation)
        case searchQuery(String)
        case notFound
    }
    
    private static let logger = Logger(subsystem: "com.ktmnav.ios", category: "GoogleMapsUrlParser")
    
    /// Parses any text or URL shared from Google Maps, Apple Maps, or messaging apps.
    static func parseSharedText(_ sharedText: String) async -> ParseResult {
        let trimmed = sharedText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return .notFound }
        
        logger.info("Parsing shared text: \(trimmed)")
        
        // 1. Direct geo: URI (geo:lat,lng)
        if let geoCoords = extractGeoUriCoords(from: trimmed) {
            logger.info("Resolved via geo: URI -> \(geoCoords.latitude), \(geoCoords.longitude)")
            return .location(ParsedLocation(coordinate: geoCoords, title: "Shared Location"))
        }
        
        // 2. Direct coordinate pattern in text (!3d!4d, @lat,lng, ?q=lat,lng)
        if let coords = extractDirectCoords(from: trimmed) {
            let title = extractTitleFromText(trimmed)
            logger.info("Resolved via direct coordinate pattern -> \(coords.latitude), \(coords.longitude) (\(title))")
            return .location(ParsedLocation(coordinate: coords, title: title))
        }
        
        // 3. Extract URL from text and resolve network redirects if short link (maps.app.goo.gl, etc.)
        if let urlString = extractUrlString(from: trimmed), let url = URL(string: urlString) {
            let resolved = await resolveUrl(url)
            if case .location = resolved {
                return resolved
            } else if case .searchQuery = resolved {
                return resolved
            }
        }
        
        // 4. Raw lat,lng regex match
        if let rawCoords = extractRawCoords(from: trimmed) {
            let title = extractTitleFromText(trimmed)
            logger.info("Resolved via raw coordinates -> \(rawCoords.latitude), \(rawCoords.longitude)")
            return .location(ParsedLocation(coordinate: rawCoords, title: title))
        }
        
        // 5. Fallback: clean search text
        let cleanQuery = trimmed
            .replacingOccurrences(of: #"https?://\S+"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"Dropped pin|Near|Check out|I'm at|Look at|See you at"#, with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        
        if cleanQuery.count >= 3 {
            logger.info("Falling back to search query: \(cleanQuery)")
            return .searchQuery(cleanQuery)
        }
        
        return .notFound
    }
    
    // MARK: - Pattern Parsers
    
    private static func extractGeoUriCoords(from text: String) -> CLLocationCoordinate2D? {
        let pattern = #"geo:([-+]?\d{1,3}\.\d{3,15}),([-+]?\d{1,3}\.\d{3,15})"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let nsRange = NSRange(text.startIndex..<text.endIndex, in: text)
        guard let match = regex.firstMatch(in: text, range: nsRange),
              match.numberOfRanges >= 3,
              let latRange = Range(match.range(at: 1), in: text),
              let lngRange = Range(match.range(at: 2), in: text),
              let lat = Double(text[latRange]),
              let lng = Double(text[lngRange]),
              isValidCoordinate(lat: lat, lng: lng) else { return nil }
        
        return CLLocationCoordinate2D(latitude: lat, longitude: lng)
    }
    
    private static func extractDirectCoords(from text: String) -> CLLocationCoordinate2D? {
        // !3d<lat>!4d<lng> protobuf pattern
        let protoPattern = #"!3d([-+]?\d{1,3}\.\d{3,15})!4d([-+]?\d{1,3}\.\d{3,15})"#
        if let coords = matchRegexCoords(pattern: protoPattern, text: text) {
            return coords
        }
        
        // @lat,lng path pattern
        let atPattern = #"@([-+]?\d{1,3}\.\d{3,15}),([-+]?\d{1,3}\.\d{3,15})"#
        if let coords = matchRegexCoords(pattern: atPattern, text: text) {
            return coords
        }
        
        // ?q=lat,lng query pattern
        let queryPattern = #"[?&](?:q|daddr|destination|query|ll)=([-+]?\d{1,3}\.\d{3,15})(?:,|%2C)([-+]?\d{1,3}\.\d{3,15})"#
        if let coords = matchRegexCoords(pattern: queryPattern, text: text) {
            return coords
        }
        
        return nil
    }
    
    private static func extractRawCoords(from text: String) -> CLLocationCoordinate2D? {
        let rawPattern = #"([-+]?\d{1,2}\.\d{4,15})\s*,\s*([-+]?\d{1,3}\.\d{4,15})"#
        return matchRegexCoords(pattern: rawPattern, text: text)
    }
    
    private static func matchRegexCoords(pattern: String, text: String) -> CLLocationCoordinate2D? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) else { return nil }
        let nsRange = NSRange(text.startIndex..<text.endIndex, in: text)
        guard let match = regex.firstMatch(in: text, range: nsRange),
              match.numberOfRanges >= 3,
              let latRange = Range(match.range(at: 1), in: text),
              let lngRange = Range(match.range(at: 2), in: text),
              let lat = Double(text[latRange]),
              let lng = Double(text[lngRange]),
              isValidCoordinate(lat: lat, lng: lng) else { return nil }
        
        return CLLocationCoordinate2D(latitude: lat, longitude: lng)
    }
    
    private static func resolveUrl(_ url: URL) async -> ParseResult {
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15", forHTTPHeaderField: "User-Agent")
        
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            if let httpResp = response as? HTTPURLResponse, let finalUrl = httpResp.url {
                let urlString = finalUrl.absoluteString
                if let coords = extractDirectCoords(from: urlString) {
                    let title = extractPlaceNameFromUrl(urlString)
                    return .location(ParsedLocation(coordinate: coords, title: title))
                }
            }
            
            if let html = String(data: data, encoding: .utf8) {
                // 1. Canonical URL in link tag
                let canonicalPattern = #"href="(https://www\.google\.[a-z\.]+/maps/[^"]+)""#
                if let regex = try? NSRegularExpression(pattern: canonicalPattern, options: .caseInsensitive),
                   let match = regex.firstMatch(in: html, range: NSRange(html.startIndex..., in: html)),
                   let range = Range(match.range(at: 1), in: html) {
                    let canonicalUrl = String(html[range])
                    if let coords = extractDirectCoords(from: canonicalUrl) {
                        let title = extractPlaceNameFromUrl(canonicalUrl)
                        return .location(ParsedLocation(coordinate: coords, title: title))
                    }
                }
                
                // 2. Try center=lat%2Clon inside meta staticmap tag
                let metaPattern = #"center=([-+]?\d{1,3}\.\d{4,15})%2C([-+]?\d{1,3}\.\d{4,15})"#
                if let coords = matchRegexCoords(pattern: metaPattern, text: html) {
                    return .location(ParsedLocation(coordinate: coords, title: "Shared Destination"))
                }
                
                // 3. Try !3d!4d protobuf inside html source
                let protoPattern = #"!3d([-+]?\d{1,3}\.\d{3,15})!4d([-+]?\d{1,3}\.\d{3,15})"#
                if let coords = matchRegexCoords(pattern: protoPattern, text: html) {
                    return .location(ParsedLocation(coordinate: coords, title: "Google Maps Destination"))
                }
            }
        } catch {
            logger.warning("Failed to resolve URL: \(error.localizedDescription)")
        }
        
        return .notFound
    }
    
    private static func extractUrlString(from text: String) -> String? {
        let pattern = #"https?://\S+"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let nsRange = NSRange(text.startIndex..<text.endIndex, in: text)
        guard let match = regex.firstMatch(in: text, range: nsRange),
              let range = Range(match.range, in: text) else { return nil }
        
        return String(text[range]).trimmingCharacters(in: CharacterSet(charactersIn: ".,()"))
    }
    
    private static func extractPlaceNameFromUrl(_ urlString: String) -> String {
        let decoded = urlString.removingPercentEncoding ?? urlString
        for prefix in ["/place/", "/search/"] {
            if let range = decoded.range(of: prefix) {
                let segment = decoded[range.upperBound...]
                    .components(separatedBy: "/@").first?
                    .components(separatedBy: "/data").first?
                    .components(separatedBy: "?").first?
                    .replacingOccurrences(of: "+", with: " ")
                    .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                if !segment.isEmpty {
                    return segment
                }
            }
        }
        return "Google Maps Destination"
    }
    
    private static func extractTitleFromText(_ text: String) -> String {
        let clean = text
            .replacingOccurrences(of: #"https?://\S+"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"[-+]?\d{1,2}\.\d{4,15}\s*,\s*[-+]?\d{1,3}\.\d{4,15}"#, with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        
        let firstLine = clean.components(separatedBy: .newlines).first?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return firstLine.isEmpty ? "Shared Location" : firstLine
    }
    
    private static func isValidCoordinate(lat: Double, lng: Double) -> Bool {
        return lat >= -90.0 && lat <= 90.0 && lng >= -180.0 && lng <= 180.0
    }
}
