import Foundation
import CoreLocation
import os.log

/// Robust, production-safe Google Maps coordinate extractor and shared link resolver.
/// Full parity with Android's GoogleMapsUrlParser.kt 6-tier cascade:
///   Tier 0: Direct URL Extraction (Protobuf !3d!4d pin priority > !2d!3d > query params > /@ viewport)
///   Tier 1: Short URL Network Resolution (maps.app.goo.gl, goo.gl, g.co, consent continue=)
///   Tier 2: HTML Metadata & JSON-LD Structured Data Inspection (Staticmap markers, GeoCoordinates, og:url, al:ios:url)
///   Tier 3: Offline Non-URL Extractors (Geo URIs, Full & Short Plus Codes, DMS/DD raw coords)
///   Tier 4: Clean Place Name Extraction with Proximity Bias for MapKit Geocoding Fallback
///   Tier 5: Strict Failure Return (never guess or return invalid coordinates)
public enum GoogleMapsUrlParser {
    
    public enum ParseResult {
        case location(lat: Double, lon: Double, title: String)
        case searchQuery(query: String, biasLocation: CLLocationCoordinate2D? = nil)
        case notFound
        
        public var coordinate: CLLocationCoordinate2D? {
            if case .location(let lat, let lon, _) = self {
                return CLLocationCoordinate2D(latitude: lat, longitude: lon)
            }
            return nil
        }
        
        public var title: String? {
            if case .location(_, _, let title) = self {
                return title
            }
            return nil
        }
    }
    
    private static let logger = Logger(subsystem: "com.ktmnav.ios", category: "GoogleMapsUrlParser")
    
    private static let userAgent =
        "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36"
    
    // MARK: - Regex Patterns
    
    // Geo URI: geo:lat,lng or geo:0,0?q=lat,lng(Label) or geo:lat,lng?z=17
    private static let geoUriDirect = try! NSRegularExpression(
        pattern: #"geo:([-+]?\d{1,3}\.\d+),([-+]?\d{1,3}\.\d+)"#,
        options: .caseInsensitive
    )
    private static let geoUriQuery = try! NSRegularExpression(
        pattern: #"geo:.*?[?&]q=(?:loc:)?([-+]?\d{1,3}\.\d+)(?:,|%2[cC]|\+|%20|\s+)([-+]?\d{1,3}\.\d+)"#,
        options: .caseInsensitive
    )
    
    // Protobuf !3d<lat>!4d<lng> markers in data params (EXACT marker/pin coordinate - highest precision)
    private static let proto3d4d = try! NSRegularExpression(
        pattern: #"!3d([-+]?\d{1,3}\.\d+)!4d([-+]?\d{1,3}\.\d+)"#
    )
    
    // Protobuf !2d<lng>!3d<lat> or !1d<lng>!2d<lat> markers (route waypoints / destination markers)
    private static let proto2d3d = try! NSRegularExpression(
        pattern: #"!2d([-+]?\d{1,3}\.\d+)!3d([-+]?\d{1,3}\.\d+)"#
    )
    private static let proto1d2d = try! NSRegularExpression(
        pattern: #"!1d([-+]?\d{1,3}\.\d+)!2d([-+]?\d{1,3}\.\d+)"#
    )
    
    // Camera Viewport Center in URL path: /@lat,lng,zoom
    private static let atViewportCoords = try! NSRegularExpression(
        pattern: #"@([-+]?\d{1,3}\.\d+),([-+]?\d{1,3}\.\d+)"#
    )
    
    // Standard coordinate query parameters in URL or text (?q=, ?ll=, ?daddr=, ?destination=, ?saddr=)
    private static let queryParamCoords = try! NSRegularExpression(
        pattern: #"[?&](?:q|daddr|destination|query|ll|saddr|center|point)=(?:loc:)?([-+]?\d{1,3}\.\d+)(?:,|%2[cC]|\+|%20|\s+)([-+]?\d{1,3}\.\d+)"#,
        options: .caseInsensitive
    )
    
    // Apple Maps & ComGoogleMaps URL coordinates
    private static let appleMapsCoords = try! NSRegularExpression(
        pattern: #"(?:maps\.apple\.com|apple\.com/maps|comgooglemaps://)[^"'>]*?[?&](?:ll|daddr|saddr|q|center)=([-+]?\d{1,3}\.\d+)(?:,|%2[cC])([-+]?\d{1,3}\.\d+)"#,
        options: .caseInsensitive
    )
    
    // URL path coordinates e.g. /search/18.5204,73.8567 or /dir//18.5204,73.8567
    private static let pathCoords = try! NSRegularExpression(
        pattern: #"/(?:search|dir|place|maps)/+([-+]?\d{1,3}\.\d+)(?:,|%2[cC])([-+]?\d{1,3}\.\d+)"#,
        options: .caseInsensitive
    )
    
    // Raw Decimal Coordinates: lat, lng bounded by boundaries (avoiding random ID numbers)
    private static let rawDdCoords = try! NSRegularExpression(
        pattern: #"(?<![\d.])([-+]?(?:[1-8]?\d(?:\.\d{3,15})|90(?:\.0{1,15})))\s*,\s*([-+]?(?:180(?:\.0{1,15})|(?:(?:1[0-7]\d)|(?:[1-9]?\d))(?:\.\d{3,15})))(?![\d.])"#
    )
    
    // Degrees Minutes Seconds (DMS) coordinates: e.g. 18°31'13.5"N 73°51'24.3"E or 18 31 13.5 N, 73 51 24.3 E
    private static let dmsCoords = try! NSRegularExpression(
        pattern: #"(\d{1,3})[°\s]+(\d{1,2})['′\s]+(\d{1,2}(?:\.\d+)?)["″\s]*([NSEWnsew])\s*[,/ ]+\s*(\d{1,3})[°\s]+(\d{1,2})['′\s]+(\d{1,2}(?:\.\d+)?)["″\s]*([NSEWnsew])"#
    )
    
    // HTML Metadata StaticMap Pin Marker (Exact Pin location)
    private static let htmlMetaImageMarker = try! NSRegularExpression(
        pattern: #"(?:staticmap|og:image|itemprop="image")[^"'>]*?[?&]markers=(?:[^&"'>]*?(?:%7C|\|))?([-+]?\d{1,3}\.\d+)(?:%2C|,)([-+]?\d{1,3}\.\d+)"#,
        options: .caseInsensitive
    )
    
    // HTML Metadata StaticMap Viewport Center (Rough City/Region centroid - used ONLY as search bias)
    private static let htmlMetaImageCenter = try! NSRegularExpression(
        pattern: #"(?:staticmap|og:image|itemprop="image")[^"'>]*?[?&]center=([-+]?\d{1,3}\.\d+)(?:%2C|,)([-+]?\d{1,3}\.\d+)"#,
        options: .caseInsensitive
    )
    
    // JSON-LD Schema.org GeoCoordinates (Exact structured data)
    private static let jsonLdGeoCoords = try! NSRegularExpression(
        pattern: #""latitude"\s*:\s*"?([-+]?\d{1,3}\.\d+)"?\s*,\s*"longitude"\s*:\s*"?([-+]?\d{1,3}\.\d+)"?"#,
        options: .caseInsensitive
    )
    
    // Canonical link tag in HTML
    private static let htmlCanonicalLink = try! NSRegularExpression(
        pattern: #"<link\s+[^>]*?rel=["']canonical["'][^>]*?href=["']([^"']+)["']"#,
        options: .caseInsensitive
    )
    
    // OpenGraph & App Meta tags in HTML (og:url, al:ios:url, al:android:url, twitter:url)
    private static let htmlMetaUrls = try! NSRegularExpression(
        pattern: #"<meta\s+[^>]*?(?:property|name)=["'](?:og:url|al:ios:url|al:android:url|twitter:url|twitter:app:url:googleplay)["'][^>]*?content=["']([^"']+)["']"#,
        options: .caseInsensitive
    )
    
    // HTML meta refresh redirect
    private static let htmlMetaRefresh = try! NSRegularExpression(
        pattern: #"<meta\s+[^>]*?http-equiv=["']refresh["'][^>]*?content=["'][^"']*?url=([^"'\s>]+)["']"#,
        options: .caseInsensitive
    )
    
    // HTML data-desktop-link fallback
    private static let htmlDesktopLink = try! NSRegularExpression(
        pattern: #"data-(?:desktop-link|url|href)=["']([^"']+)["']"#,
        options: .caseInsensitive
    )
    
    // All URL patterns in text or HTML
    private static let urlPattern = try! NSRegularExpression(
        pattern: #"(?:https?://|comgooglemaps://)[^\s"'<>]+"#,
        options: .caseInsensitive
    )
    
    // Whitelisted domains for HTTP redirect resolution
    private static let allowedDomains = [
        "maps.app.goo.gl",
        "goo.gl",
        "google.com",
        "maps.google.com",
        "www.google.com",
        "g.co",
        "bit.ly",
        "tinyurl.com",
        "t.co",
        "page.link",
        "apple.com",
        "maps.apple.com"
    ]
    
    // MARK: - Main Parsing Entry Point
    
    /// Main entry point. Accepts any text shared from Google Maps, browser, or clipboard.
    /// Returns exact coordinates, search query fallback, or notFound.
    public static func parseSharedText(_ sharedText: String) async -> ParseResult {
        let trimmed = sharedText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return .notFound }
        
        logger.info("GoogleMapsUrlParser: parsing shared text: \(trimmed)")
        
        // 1. Check for Geo URIs first (no URL scheme, purely geo:)
        if trimmed.lowercased().hasPrefix("geo:") {
            if let coords = matchCoords(text: trimmed, regex: geoUriQuery), isValid(lat: coords.lat, lon: coords.lon) {
                logger.info("Resolved via geo: query URI -> \(coords.lat), \(coords.lon)")
                return .location(lat: coords.lat, lon: coords.lon, title: extractTitleFromText(trimmed))
            }
            if let coords = matchCoords(text: trimmed, regex: geoUriDirect), isValid(lat: coords.lat, lon: coords.lon) {
                logger.info("Resolved via geo: direct URI -> \(coords.lat), \(coords.lon)")
                return .location(lat: coords.lat, lon: coords.lon, title: extractTitleFromText(trimmed))
            }
        }
        
        // 2. If text contains a URL, prioritize URL extraction pipeline
        let extractedUrl = extractFirstUrl(from: trimmed)
        if let urlStr = extractedUrl {
            // 2.1 Direct Long URL Protobuf & Path Extraction (0ms, 0 Network)
            let decodedUrl = urlDecode(urlStr)
            for candidate in [urlStr, decodedUrl] {
                if let extracted = extractCoordsFromUrlString(candidate) {
                    logger.info("Resolved via direct URL string patterns -> \(extracted.lat), \(extracted.lon) (\(extracted.title))")
                    let finalTitle = extracted.title.isEmpty ? extractTitleFromText(trimmed) : extracted.title
                    return .location(lat: extracted.lat, lon: extracted.lon, title: finalTitle)
                }
            }
            
            // 2.2 Short URL Network Resolution (maps.app.goo.gl, goo.gl, etc.)
            logger.info("GoogleMapsUrlParser: resolving network URL: \(urlStr)")
            let networkResult = await resolveUrlViaNetwork(url: urlStr, originalSharedText: trimmed)
            if networkResult != .notFound {
                return networkResult
            }
        }
        
        // 3. Offline Non-URL Extractors (DMS, Plus Codes, Raw decimal coordinates)
        // 3.1 DMS (Degrees Minutes Seconds) coordinates
        if let dms = parseDmsCoords(trimmed), isValid(lat: dms.lat, lon: dms.lon) {
            logger.info("Resolved via DMS coordinates -> \(dms.lat), \(dms.lon)")
            return .location(lat: dms.lat, lon: dms.lon, title: extractTitleFromText(trimmed))
        }
        
        // 3.2 Offline Full Plus Code (Open Location Code)
        if let code = PlusCodeDecoder.findFullCode(in: trimmed),
           let area = PlusCodeDecoder.decode(code),
           isValid(lat: area.centerLatitude, lon: area.centerLongitude) {
            logger.info("Resolved via offline Full Plus Code (\(code)) -> \(area.centerLatitude), \(area.centerLongitude)")
            let rawTitle = extractTitleFromText(trimmed)
            let title = (rawTitle != "Shared Location" && !rawTitle.contains(code)) ? rawTitle : "Plus Code: \(code)"
            return .location(lat: area.centerLatitude, lon: area.centerLongitude, title: title)
        }
        
        // 3.3 Raw Decimal Coordinates (DD) in text
        if let raw = matchCoords(text: trimmed, regex: rawDdCoords), isValid(lat: raw.lat, lon: raw.lon) {
            logger.info("Resolved via raw DD coordinates -> \(raw.lat), \(raw.lon)")
            return .location(lat: raw.lat, lon: raw.lon, title: extractTitleFromText(trimmed))
        }
        
        // 4. Clean Place Name Search Fallback
        let cleanQuery = cleanSharedSearchText(trimmed)
        if cleanQuery.count >= 3 && !cleanQuery.lowercased().hasPrefix("http") {
            logger.info("Falling back to place name search: \(cleanQuery)")
            return .searchQuery(query: cleanQuery)
        }
        
        // 5. Strict Failure Return (never guess coordinates)
        logger.warning("GoogleMapsUrlParser: could not resolve coordinates for input: \(trimmed)")
        return .notFound
    }
    
    // MARK: - Direct URL Pattern Extraction
    
    public struct UrlCoordResult {
        public let lat: Double
        public let lon: Double
        public let title: String
    }
    
    public static func extractCoordsFromUrlString(_ url: String) -> UrlCoordResult? {
        let decoded = urlDecode(url)
        let rawPlaceName = extractPlaceNameFromUrl(url)
        let placeTitle = extractPrimaryPlaceTitle(rawPlaceName)
        
        // 1. Exact Pin: !3d<lat>!4d<lng> (Strict Priority 1)
        for src in [url, decoded] {
            if let c = matchCoords(text: src, regex: proto3d4d), isValid(lat: c.lat, lon: c.lon) {
                return UrlCoordResult(lat: c.lat, lon: c.lon, title: placeTitle)
            }
        }
        
        // 2. Route Waypoints: !2d<lng>!3d<lat> or !1d<lng>!2d<lat>
        for src in [url, decoded] {
            if let c = matchCoords(text: src, regex: proto2d3d), isValid(lat: c.lon, lon: c.lat) {
                return UrlCoordResult(lat: c.lon, lon: c.lat, title: placeTitle)
            }
            if let c = matchCoords(text: src, regex: proto1d2d), isValid(lat: c.lon, lon: c.lat) {
                return UrlCoordResult(lat: c.lon, lon: c.lat, title: placeTitle)
            }
        }
        
        // 3. Query Param coordinates (?q=lat,lng, ?destination=lat,lng, etc.)
        for src in [url, decoded] {
            if let c = matchCoords(text: src, regex: queryParamCoords), isValid(lat: c.lat, lon: c.lon) {
                return UrlCoordResult(lat: c.lat, lon: c.lon, title: placeTitle)
            }
            if let c = matchCoords(text: src, regex: appleMapsCoords), isValid(lat: c.lat, lon: c.lon) {
                return UrlCoordResult(lat: c.lat, lon: c.lon, title: placeTitle)
            }
        }
        
        // 4. URL path coordinates e.g. /search/18.5204,73.8567 or /dir//18.5204,73.8567
        for src in [url, decoded] {
            if let c = matchCoords(text: src, regex: pathCoords), isValid(lat: c.lat, lon: c.lon) {
                return UrlCoordResult(lat: c.lat, lon: c.lon, title: placeTitle)
            }
        }
        
        // 5. Viewport center: /@lat,lng
        for src in [url, decoded] {
            if let c = matchCoords(text: src, regex: atViewportCoords), isValid(lat: c.lat, lon: c.lon) {
                return UrlCoordResult(lat: c.lat, lon: c.lon, title: placeTitle)
            }
        }
        
        // 6. Full Plus code in URL path or query
        for src in [url, decoded] {
            if let code = PlusCodeDecoder.findFullCode(in: src),
               let area = PlusCodeDecoder.decode(code),
               isValid(lat: area.centerLatitude, lon: area.centerLongitude) {
                let finalTitle = placeTitle.isEmpty ? "Plus Code: \(code)" : placeTitle
                return UrlCoordResult(lat: area.centerLatitude, lon: area.centerLongitude, title: finalTitle)
            }
        }
        
        return nil
    }
    
    // MARK: - Redirect Tracking Delegate
    
    private final class RedirectTracker: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
        var collectedUrls: [String] = []
        
        func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
            if let newUrl = request.url?.absoluteString {
                collectedUrls.append(newUrl)
            }
            if let loc = response.allHeaderFields["Location"] as? String ?? response.allHeaderFields["location"] as? String {
                collectedUrls.append(loc)
            }
            
            var mutableRequest = request
            mutableRequest.setValue(GoogleMapsUrlParser.userAgent, forHTTPHeaderField: "User-Agent")
            mutableRequest.setValue("text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8", forHTTPHeaderField: "Accept")
            mutableRequest.setValue("en-US,en;q=0.9", forHTTPHeaderField: "Accept-Language")
            completionHandler(mutableRequest)
        }
    }
    
    // MARK: - Network URL Resolution
    
    private static func resolveUrlViaNetwork(url: String, originalSharedText: String) async -> ParseResult {
        guard isDomainAllowed(url) else {
            logger.warning("GoogleMapsUrlParser: domain not allowed for redirect resolution: \(url)")
            return .notFound
        }
        
        var collectedUrls: [String] = [url]
        var htmlBody = ""
        
        guard let initialUrl = URL(string: url) else { return .notFound }
        
        let tracker = RedirectTracker()
        let config = URLSessionConfiguration.default
        config.httpShouldSetCookies = true
        config.httpCookieAcceptPolicy = .always
        config.timeoutIntervalForRequest = 12.0
        config.timeoutIntervalForResource = 15.0
        
        let session = URLSession(configuration: config, delegate: tracker, delegateQueue: nil)
        
        var request = URLRequest(url: initialUrl, cachePolicy: .reloadIgnoringLocalAndRemoteCacheData, timeoutInterval: 12.0)
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue("text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8", forHTTPHeaderField: "Accept")
        request.setValue("en-US,en;q=0.9", forHTTPHeaderField: "Accept-Language")
        
        do {
            let (data, response) = try await session.data(for: request)
            
            for u in tracker.collectedUrls {
                collectedUrls.append(u)
                if let consentTarget = checkConsentContinueUrl(u) {
                    collectedUrls.append(consentTarget)
                }
            }
            
            if let finalUrl = response.url?.absoluteString {
                collectedUrls.append(finalUrl)
                if let consentTarget = checkConsentContinueUrl(finalUrl) {
                    collectedUrls.append(consentTarget)
                }
            }
            
            htmlBody = String(data: data, encoding: .utf8) ?? ""
            
            // Collect any meta URLs (canonical, og:url, al:ios:url, refresh, etc.)
            let nsRange = NSRange(htmlBody.startIndex..<htmlBody.endIndex, in: htmlBody)
            
            let metaMatches = htmlMetaUrls.matches(in: htmlBody, range: nsRange)
            for m in metaMatches {
                if let r = Range(m.range(at: 1), in: htmlBody) {
                    let metaUrl = String(htmlBody[r]).replacingOccurrences(of: "&amp;", with: "&")
                    collectedUrls.append(metaUrl)
                }
            }
            
            let refreshMatches = htmlMetaRefresh.matches(in: htmlBody, range: nsRange)
            for m in refreshMatches {
                if let r = Range(m.range(at: 1), in: htmlBody) {
                    let refreshUrl = String(htmlBody[r]).replacingOccurrences(of: "&amp;", with: "&")
                    collectedUrls.append(refreshUrl)
                }
            }
            
            let canonicalMatches = htmlCanonicalLink.matches(in: htmlBody, range: nsRange)
            for m in canonicalMatches {
                if let r = Range(m.range(at: 1), in: htmlBody) {
                    let canUrl = String(htmlBody[r]).replacingOccurrences(of: "&amp;", with: "&")
                    collectedUrls.append(canUrl)
                }
            }
            
            let desktopMatches = htmlDesktopLink.matches(in: htmlBody, range: nsRange)
            for m in desktopMatches {
                if let r = Range(m.range(at: 1), in: htmlBody) {
                    let deskUrl = String(htmlBody[r]).replacingOccurrences(of: "&amp;", with: "&")
                    collectedUrls.append(deskUrl)
                }
            }
            
            logger.info("GoogleMapsUrlParser: collected \(collectedUrls.count) URLs in chain, final=\(collectedUrls.last ?? ""), htmlLen=\(htmlBody.count)")
        } catch {
            logger.error("GoogleMapsUrlParser: network resolution error for \(url): \(error.localizedDescription)")
            return .notFound
        }
        
        // 1. Check all collected hop URLs for coordinates (Tier 1 extractor)
        for hopUrl in collectedUrls {
            if let extracted = extractCoordsFromUrlString(hopUrl) {
                logger.info("Resolved via redirect hop URL (\(hopUrl.prefix(60))) -> \(extracted.lat), \(extracted.lon)")
                let rawName = extractPlaceNameFromUrls(collectedUrls)
                let finalTitle = !extracted.title.isEmpty ? extracted.title : (!rawName.isEmpty ? extractPrimaryPlaceTitle(rawName) : extractTitleFromText(originalSharedText))
                return .location(lat: extracted.lat, lon: extracted.lon, title: finalTitle)
            }
        }
        
        // 2. Check HTML JSON-LD & StaticMap Markers (Tier 2)
        var searchBias: CLLocationCoordinate2D? = nil
        if !htmlBody.isEmpty {
            // Check JSON-LD GeoCoordinates (exact place coordinate)
            if let coords = matchCoords(text: htmlBody, regex: jsonLdGeoCoords), isValid(lat: coords.lat, lon: coords.lon) {
                let rawName = extractPlaceNameFromUrls(collectedUrls)
                let title = !rawName.isEmpty ? extractPrimaryPlaceTitle(rawName) : extractTitleFromText(originalSharedText)
                logger.info("Resolved via JSON-LD GeoCoordinates -> \(coords.lat), \(coords.lon) (\(title))")
                return .location(lat: coords.lat, lon: coords.lon, title: title)
            }
            
            // Check Meta Image staticmap PIN markers (exact marker coordinate)
            if let coords = matchCoords(text: htmlBody, regex: htmlMetaImageMarker), isValid(lat: coords.lat, lon: coords.lon) {
                let rawName = extractPlaceNameFromUrls(collectedUrls)
                let title = !rawName.isEmpty ? extractPrimaryPlaceTitle(rawName) : extractTitleFromText(originalSharedText)
                logger.info("Resolved via StaticMap marker coordinates -> \(coords.lat), \(coords.lon) (\(title))")
                return .location(lat: coords.lat, lon: coords.lon, title: title)
            }
            
            // Check Meta Image staticmap viewport center (ONLY as proximity search bias hint, NEVER as exact location)
            if let center = matchCoords(text: htmlBody, regex: htmlMetaImageCenter), isValid(lat: center.lat, lon: center.lon) {
                searchBias = CLLocationCoordinate2D(latitude: center.lat, longitude: center.lon)
                logger.info("Extracted StaticMap viewport center as search bias hint -> \(center.lat), \(center.lon)")
            }
        }
        
        // 3. Scan HTML for any embedded Google Maps URLs
        let allHtmlUrls = extractAllUrls(from: htmlBody)
        for embeddedUrl in allHtmlUrls {
            if let extracted = extractCoordsFromUrlString(embeddedUrl) {
                logger.info("Resolved via embedded HTML URL (\(embeddedUrl.prefix(60))) -> \(extracted.lat), \(extracted.lon)")
                let rawName = extractPlaceNameFromUrls(collectedUrls + [embeddedUrl])
                let finalTitle = !extracted.title.isEmpty ? extracted.title : (!rawName.isEmpty ? extractPrimaryPlaceTitle(rawName) : extractTitleFromText(originalSharedText))
                return .location(lat: extracted.lat, lon: extracted.lon, title: finalTitle)
            }
        }
        
        // 4. Check for Full and Short Plus Codes in collected URLs and query params (Tier 3)
        let extractedRawName = extractPlaceNameFromUrls(collectedUrls)
        var candidateSources: [String] = [extractedRawName]
        for u in collectedUrls {
            candidateSources.append(u)
            candidateSources.append(preservePlusInCodes(u))
        }
        
        let uniqueCandidates = Array(NSOrderedSet(array: candidateSources)) as! [String]
        for src in uniqueCandidates {
            // Full Plus Code (8+2)
            if let fullCode = PlusCodeDecoder.findFullCode(in: src),
               let area = PlusCodeDecoder.decode(fullCode),
               isValid(lat: area.centerLatitude, lon: area.centerLongitude) {
                let rawTitle = extractPrimaryPlaceTitle(extractedRawName)
                let finalTitle = !rawTitle.isEmpty ? rawTitle : (!extractTitleFromText(originalSharedText).isEmpty ? extractTitleFromText(originalSharedText) : "Plus Code: \(fullCode)")
                logger.info("Resolved via Full Plus Code (\(fullCode)) in network response -> \(area.centerLatitude), \(area.centerLongitude) (\(finalTitle))")
                return .location(lat: area.centerLatitude, lon: area.centerLongitude, title: finalTitle)
            }
            
            // Short Plus Code with searchBias
            if let bias = searchBias,
               let shortCode = PlusCodeDecoder.findShortCode(in: src),
               let area = PlusCodeDecoder.recoverNearest(shortCode: shortCode, referenceLat: bias.latitude, referenceLng: bias.longitude),
               isValid(lat: area.centerLatitude, lon: area.centerLongitude) {
                let rawTitle = extractPrimaryPlaceTitle(extractedRawName)
                let finalTitle = !rawTitle.isEmpty ? rawTitle : (!extractTitleFromText(originalSharedText).isEmpty ? extractTitleFromText(originalSharedText) : "Location")
                logger.info("Resolved via Short Plus Code (\(shortCode)) with searchBias -> \(area.centerLatitude), \(area.centerLongitude) (\(finalTitle))")
                return .location(lat: area.centerLatitude, lon: area.centerLongitude, title: finalTitle)
            }
        }
        
        // 5. Fallback to clean place name search (Tier 4)
        if !extractedRawName.isEmpty && extractedRawName != "Google Maps Destination" {
            let cleanQuery = cleanSearchQuery(extractedRawName)
            if cleanQuery.count >= 3 {
                logger.info("Falling back to extracted place name search: \(cleanQuery) (bias=\(String(describing: searchBias)))")
                return .searchQuery(query: cleanQuery, biasLocation: searchBias)
            }
        }
        
        return .notFound
    }
    
    // MARK: - Helpers & Regex Extractors
    
    private static func checkConsentContinueUrl(_ url: String) -> String? {
        if url.localizedCaseInsensitiveContains("consent.google.com") && url.localizedCaseInsensitiveContains("continue=") {
            if let encodedTarget = url.components(separatedBy: "continue=").last?.components(separatedBy: "&").first {
                let target = urlDecode(encodedTarget)
                if !target.isEmpty && target.lowercased().hasPrefix("http") {
                    logger.info("Unescaped consent.google.com continue URL: \(target.prefix(80))")
                    return target
                }
            }
        }
        return nil
    }
    
    private static func isDomainAllowed(_ url: String) -> Bool {
        return allowedDomains.contains { domain in
            url.localizedCaseInsensitiveContains("://\(domain)") || url.localizedCaseInsensitiveContains(".\(domain)")
        }
    }
    
    private static func extractFirstUrl(from text: String) -> String? {
        let nsRange = NSRange(text.startIndex..<text.endIndex, in: text)
        guard let match = urlPattern.firstMatch(in: text, range: nsRange),
              let range = Range(match.range, in: text) else { return nil }
        return String(text[range]).trimmingCharacters(in: CharacterSet(charactersIn: ".,()>\"'"))
    }
    
    private static func extractAllUrls(from text: String) -> [String] {
        let nsRange = NSRange(text.startIndex..<text.endIndex, in: text)
        let matches = urlPattern.matches(in: text, range: nsRange)
        var result: [String] = []
        for m in matches {
            if let r = Range(m.range, in: text) {
                let u = String(text[r]).trimmingCharacters(in: CharacterSet(charactersIn: ".,()>\"'"))
                if !u.isEmpty {
                    result.append(u)
                }
            }
        }
        return result
    }
    
    private static func parseDmsCoords(_ text: String) -> (lat: Double, lon: Double)? {
        let nsRange = NSRange(text.startIndex..<text.endIndex, in: text)
        guard let match = dmsCoords.firstMatch(in: text, range: nsRange),
              match.numberOfRanges >= 9,
              let r1 = Range(match.range(at: 1), in: text),
              let r2 = Range(match.range(at: 2), in: text),
              let r3 = Range(match.range(at: 3), in: text),
              let r4 = Range(match.range(at: 4), in: text),
              let r5 = Range(match.range(at: 5), in: text),
              let r6 = Range(match.range(at: 6), in: text),
              let r7 = Range(match.range(at: 7), in: text),
              let r8 = Range(match.range(at: 8), in: text) else { return nil }
        
        guard let d1 = Double(text[r1]), let m1 = Double(text[r2]), let s1 = Double(text[r3]),
              let d2 = Double(text[r5]), let m2 = Double(text[r6]), let s2 = Double(text[r7]) else { return nil }
        
        let dir1 = String(text[r4]).uppercased()
        let dir2 = String(text[r8]).uppercased()
        
        var lat = d1 + (m1 / 60.0) + (s1 / 3600.0)
        if dir1 == "S" { lat = -lat }
        
        var lon = d2 + (m2 / 60.0) + (s2 / 3600.0)
        if dir2 == "W" { lon = -lon }
        
        if (dir1 == "E" || dir1 == "W") && (dir2 == "N" || dir2 == "S") {
            let temp = lat
            lat = lon
            lon = temp
        }
        
        return (lat, lon)
    }
    
    private static func matchCoords(text: String, regex: NSRegularExpression) -> (lat: Double, lon: Double)? {
        let nsRange = NSRange(text.startIndex..<text.endIndex, in: text)
        guard let match = regex.firstMatch(in: text, range: nsRange),
              match.numberOfRanges >= 3,
              let r1 = Range(match.range(at: 1), in: text),
              let r2 = Range(match.range(at: 2), in: text),
              let lat = Double(text[r1]),
              let lon = Double(text[r2]) else { return nil }
        return (lat, lon)
    }
    
    private static func isValid(lat: Double, lon: Double) -> Bool {
        return lat >= -90.0 && lat <= 90.0 && lon >= -180.0 && lon <= 180.0 && (abs(lat) > 0.000001 || abs(lon) > 0.000001)
    }
    
    private static func urlDecode(_ input: String) -> String {
        return (input.removingPercentEncoding ?? input)
            .replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&#39;", with: "'")
            .replacingOccurrences(of: "&quot;", with: "\"")
    }
    
    private static func preservePlusInCodes(_ text: String) -> String {
        guard let regex = try? NSRegularExpression(pattern: #"([23456789CFGHJMPQRVWX]{2,8})(?:\+|%2B|%2b)([23456789CFGHJMPQRVWX]{2,6})"#, options: .caseInsensitive) else {
            return urlDecode(text).replacingOccurrences(of: "+", with: " ")
        }
        
        var result = text
        var plusCodes: [String] = []
        let nsString = text as NSString
        let matches = regex.matches(in: text, range: NSRange(location: 0, length: nsString.length))
        
        for match in matches.reversed() {
            let g1 = nsString.substring(with: match.range(at: 1))
            let g2 = nsString.substring(with: match.range(at: 2))
            let canonical = "\(g1)+\(g2)".uppercased()
            plusCodes.append(canonical)
            let placeholder = "__PLUS_CODE_\(plusCodes.count - 1)__"
            result = (result as NSString).replacingCharacters(in: match.range, with: placeholder)
        }
        
        var unescaped = urlDecode(result).replacingOccurrences(of: "+", with: " ")
        for (idx, code) in plusCodes.enumerated() {
            unescaped = unescaped.replacingOccurrences(of: "__PLUS_CODE_\(idx)__", with: code)
        }
        return unescaped
    }
    
    private static func extractPlaceNameFromUrls(_ urls: [String]) -> String {
        for url in urls {
            let name = extractPlaceNameFromUrl(url)
            if !name.isEmpty && name != "Google Maps Destination" {
                return name
            }
        }
        return "Google Maps Destination"
    }
    
    private static func extractPlaceNameFromUrl(_ url: String) -> String {
        let withPreservedPlus = preservePlusInCodes(url)
        
        // 1. Path prefixes (/place/, /search/)
        for prefix in ["/place/", "/search/"] {
            if let range = withPreservedPlus.range(of: prefix) {
                let segment = withPreservedPlus[range.upperBound...]
                    .components(separatedBy: "/@").first?
                    .components(separatedBy: "/data").first?
                    .components(separatedBy: "?").first?
                    .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                
                if !segment.isEmpty && !segment.contains("http") && segment.count > 1 {
                    let cleaned = cleanSearchQuery(segment)
                    if !cleaned.isEmpty { return cleaned }
                }
            }
        }
        
        // 2. Query param (q= or query=)
        var qVal = ""
        if withPreservedPlus.contains("?q=") {
            qVal = withPreservedPlus.components(separatedBy: "?q=").last ?? ""
        } else if withPreservedPlus.contains("&q=") {
            qVal = withPreservedPlus.components(separatedBy: "&q=").last ?? ""
        } else if withPreservedPlus.contains("?query=") {
            qVal = withPreservedPlus.components(separatedBy: "?query=").last ?? ""
        } else if withPreservedPlus.contains("&query=") {
            qVal = withPreservedPlus.components(separatedBy: "&query=").last ?? ""
        }
        
        qVal = qVal.components(separatedBy: "&").first?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !qVal.isEmpty && qVal.range(of: #"^[-+]?\d{1,3}\.\d+,\s*[-+]?\d{1,3}\.\d+$"#, options: .regularExpression) == nil {
            let cleaned = cleanSearchQuery(qVal)
            if !cleaned.isEmpty { return cleaned }
        }
        
        return ""
    }
    
    /// Extracts the primary establishment/place title from a full address string.
    /// E.g. "CQ78+C48 One 8 Lodge, Girinagar, Gorhe Bk..." -> "One 8 Lodge"
    /// E.g. "Sinhagad Fort, Sinhagad Ghat Rd, Ghera Sinhagad..." -> "Sinhagad Fort"
    public static func extractPrimaryPlaceTitle(_ text: String) -> String {
        let cleaned = cleanAddressPrefix(text)
        let firstPart = cleaned.components(separatedBy: ",").first?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let strippedPlus = firstPart
            .replacingOccurrences(
                of: #"^[23456789CFGHJMPQRVWX]{2,8}(?:\+|%2B|%2b|\s+)[23456789CFGHJMPQRVWX]{2,6}\s*"#,
                with: "",
                options: [.regularExpression, .caseInsensitive]
            )
            .trimmingCharacters(in: .whitespacesAndNewlines)
        
        if strippedPlus.count >= 3 && !strippedPlus.lowercased().hasPrefix("http") {
            return strippedPlus
        } else if !firstPart.isEmpty && !firstPart.lowercased().hasPrefix("http") {
            return firstPart
        } else {
            return text
        }
    }
    
    private static func cleanAddressPrefix(_ text: String) -> String {
        var res = text
        let patterns = [
            #"^(?:Gat|Gut|Survey|Sr\.?\s*No|S\.?\s*No|Sr|CTS|Khasra|Plot|Shop|Unit|Flat|Gala|Door|Office|Bldg|Building|Milkat)\s*(?:No\.?|Num\.?|Number)?\s*[:\-\s#0-9A-Za-z/.]*?,\s*"#,
            #"^(?:Ground|1st|2nd|3rd|[0-9]+th|[0-9]+st|[0-9]+nd|[0-9]+rd)\s+(?:&\s+[0-9]+th\s+)?Floor\s*,\s*"#,
            #"^(?:Opp\.?|Opposite|Near|Nr\.?|Landmark:?)\s+[^,]+,\s*"#
        ]
        
        for p in patterns {
            res = res.replacingOccurrences(of: p, with: "", options: [.regularExpression, .caseInsensitive]).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return res
    }
    
    private static func cleanSearchQuery(_ text: String) -> String {
        let withoutPrefix = cleanAddressPrefix(text)
        return withoutPrefix
            // Strip Indian & International postal codes (5 or 6 digits)
            .replacingOccurrences(of: #"\b\d{5,6}\b"#, with: "", options: .regularExpression)
            // Strip "Unnamed Road" and generic place artifacts
            .replacingOccurrences(of: #",?\s*Unnamed Road\s*"#, with: "", options: [.regularExpression, .caseInsensitive])
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .replacingOccurrences(of: #",\s*,"#, with: ",", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet(charactersIn: ", -"))
    }
    
    private static func cleanSharedSearchText(_ text: String) -> String {
        let clean = text
            .replacingOccurrences(of: #"(?:https?://|comgooglemaps://)[^\s"'<>]+"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"(?<![\d.])([-+]?(?:[1-8]?\d(?:\.\d{3,15})|90(?:\.0{1,15})))\s*,\s*([-+]?(?:180(?:\.0{1,15})|(?:(?:1[0-7]\d)|(?:[1-9]?\d))(?:\.\d{3,15})))(?![\d.])"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"(\d{1,3})[°\s]+(\d{1,2})['′\s]+(\d{1,2}(?:\.\d+)?)["″\s]*([NSEWnsew])\s*[,/ ]+\s*(\d{1,3})[°\s]+(\d{1,2})['′\s]+(\d{1,2}(?:\.\d+)?)["″\s]*([NSEWnsew])"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"(?i)Check out this place on Google Maps:?"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"(?i)Dropped pin|Near|I'm at|Look at|See you at"#, with: "", options: .regularExpression)
        
        let firstLine = clean.components(separatedBy: CharacterSet(charactersIn: "|\n")).first?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return cleanSearchQuery(firstLine)
    }
    
    private static func extractTitleFromText(_ text: String) -> String {
        if text.lowercased().hasPrefix("geo:") {
            if let start = text.range(of: "("), let end = text.range(of: ")", range: start.upperBound..<text.endIndex) {
                let label = String(text[start.upperBound..<end.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
                if !label.isEmpty { return label }
            }
            return "Shared Location"
        }
        let cleaned = cleanSharedSearchText(text)
        return !cleaned.isEmpty ? extractPrimaryPlaceTitle(cleaned) : "Shared Location"
    }
}

extension GoogleMapsUrlParser.ParseResult: Equatable {
    public static func == (lhs: GoogleMapsUrlParser.ParseResult, rhs: GoogleMapsUrlParser.ParseResult) -> Bool {
        switch (lhs, rhs) {
        case (.notFound, .notFound):
            return true
        case (.location(let lat1, let lon1, let title1), .location(let lat2, let lon2, let title2)):
            return abs(lat1 - lat2) < 0.000001 && abs(lon1 - lon2) < 0.000001 && title1 == title2
        case (.searchQuery(let q1, let b1), .searchQuery(let q2, let b2)):
            if q1 != q2 { return false }
            if let b1 = b1, let b2 = b2 {
                return abs(b1.latitude - b2.latitude) < 0.000001 && abs(b1.longitude - b2.longitude) < 0.000001
            }
            return (b1 == nil && b2 == nil)
        default:
            return false
        }
    }
}
