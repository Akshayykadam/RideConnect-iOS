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
        
        // 3. Extract URL from text and resolve network redirects (maps.app.goo.gl, etc.)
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
    
    // MARK: - Redirect Session Delegate
    
    private final class RedirectSessionDelegate: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
        var collectedUrls: [URL] = []
        
        func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
            if let newUrl = request.url {
                collectedUrls.append(newUrl)
            }
            completionHandler(request)
        }
    }
    
    // MARK: - Pattern Parsers
    
    private static func extractGeoUriCoords(from text: String) -> CLLocationCoordinate2D? {
        let pattern = #"geo:([-+]?\d{1,3}\.\d{1,15}),([-+]?\d{1,3}\.\d{1,15})"#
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
        let decoded = text.removingPercentEncoding ?? text
        let targets = [text, decoded]
        
        for t in targets {
            // !3d<lat>!4d<lng> protobuf pattern
            let protoPattern = #"!3d([-+]?\d{1,3}\.\d{1,15})!4d([-+]?\d{1,3}\.\d{1,15})"#
            if let coords = matchRegexCoords(pattern: protoPattern, text: t) {
                return coords
            }
            
            // @lat,lng path pattern
            let atPattern = #"@([-+]?\d{1,3}\.\d{1,15}),([-+]?\d{1,3}\.\d{1,15})"#
            if let coords = matchRegexCoords(pattern: atPattern, text: t) {
                return coords
            }
            
            // ?q=lat,lng query pattern (Apple Maps & Google Maps)
            let queryPattern = #"[?&](?:q|daddr|destination|query|ll|center|sll|near|loc)=([-+]?\d{1,3}\.\d{1,15})(?:,|%2C)([-+]?\d{1,3}\.\d{1,15})"#
            if let coords = matchRegexCoords(pattern: queryPattern, text: t) {
                return coords
            }
            
            // Raw lat,lng pattern
            let rawPattern = #"([-+]?\d{1,3}\.\d{1,15})\s*(?:,|%2C)\s*([-+]?\d{1,3}\.\d{1,15})"#
            if let coords = matchRegexCoords(pattern: rawPattern, text: t) {
                return coords
            }
        }
        
        return nil
    }
    
    private static func extractRawCoords(from text: String) -> CLLocationCoordinate2D? {
        let decoded = text.removingPercentEncoding ?? text
        let rawPattern = #"([-+]?\d{1,3}\.\d{1,15})\s*(?:,|%2C)\s*([-+]?\d{1,3}\.\d{1,15})"#
        return matchRegexCoords(pattern: rawPattern, text: text) ?? matchRegexCoords(pattern: rawPattern, text: decoded)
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
    
    private static func extractQueryParam(from url: URL) -> String? {
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: true),
              let queryItems = components.queryItems else { return nil }
        
        for item in queryItems {
            if ["q", "daddr", "destination", "query", "address", "place", "loc", "near"].contains(item.name.lowercased()),
               let val = item.value?.trimmingCharacters(in: .whitespacesAndNewlines),
               !val.isEmpty {
                return val
            }
        }
        return nil
    }
    
    private static func resolveUrl(_ url: URL) async -> ParseResult {
        let urlStr = url.absoluteString
        if let coords = extractDirectCoords(from: urlStr) {
            let title = extractPlaceNameFromUrl(urlStr)
            return .location(ParsedLocation(coordinate: coords, title: title))
        }
        
        let delegate = RedirectSessionDelegate()
        delegate.collectedUrls.append(url)
        
        let session = URLSession(configuration: .default, delegate: delegate, delegateQueue: nil)
        
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue("Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36", forHTTPHeaderField: "User-Agent")
        
        do {
            let (data, response) = try await session.data(for: request)
            
            var allUrls = delegate.collectedUrls
            if let finalUrl = response.url {
                allUrls.append(finalUrl)
            }
            
            for u in allUrls {
                let str = u.absoluteString
                // 1. Direct coordinates in redirect URL
                if let coords = extractDirectCoords(from: str) {
                    let title = extractPlaceNameFromUrl(str)
                    return .location(ParsedLocation(coordinate: coords, title: title))
                }
                
                // 2. Query parameter in redirect URL (q=TRENDS, DTC/93/5-A...)
                if let queryParam = extractQueryParam(from: u) {
                    if let coords = extractRawCoords(from: queryParam) {
                        return .location(ParsedLocation(coordinate: coords, title: "Shared Location"))
                    } else if queryParam.count >= 3 {
                        let cleanTitle = queryParam.replacingOccurrences(of: "+", with: " ")
                        logger.info("Resolved short link to address query via 302 Location header: \(cleanTitle)")
                        return .searchQuery(cleanTitle)
                    }
                }
            }
            
            // 3. Direct coordinates inside HTML body
            if let html = String(data: data, encoding: .utf8) {
                let decodedHtml = html.removingPercentEncoding ?? html
                if let coords = extractDirectCoords(from: html) ?? extractDirectCoords(from: decodedHtml) {
                    let title = extractPlaceNameFromUrl(urlStr)
                    return .location(ParsedLocation(coordinate: coords, title: title))
                }
            }
        } catch {
            logger.warning("Failed to resolve URL: \(error.localizedDescription)")
        }
        
        let fallbackTitle = extractPlaceNameFromUrl(urlStr)
        if !fallbackTitle.isEmpty && fallbackTitle != "Google Maps Destination" {
            return .searchQuery(fallbackTitle)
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
