import Foundation
import CoreLocation

public enum OfflineRegionType: String, Codable {
    case ridingZone
    case state
    case country
    case customArea
}

public enum OfflineDownloadStatus: String, Codable {
    case notDownloaded
    case downloading
    case downloaded
    case failed
}

public struct OfflineRegion: Identifiable, Codable, Equatable {
    public let id: String
    public let name: String
    public let type: OfflineRegionType
    public let sizeMb: Int
    public let minLat: Double
    public let maxLat: Double
    public let minLon: Double
    public let maxLon: Double
    public let minZoom: Double
    public let maxZoom: Double
    public var status: OfflineDownloadStatus
    public var progressPercent: Int
    public var downloadedBytes: Int64
    public var completedResourceCount: UInt64
    public var requiredResourceCount: UInt64
    public let isCustomArea: Bool
    public let countryCode: String

    public init(
        id: String,
        name: String,
        type: OfflineRegionType,
        sizeMb: Int,
        minLat: Double,
        maxLat: Double,
        minLon: Double,
        maxLon: Double,
        minZoom: Double = 6.0,
        maxZoom: Double = 12.0,
        status: OfflineDownloadStatus = .notDownloaded,
        progressPercent: Int = 0,
        downloadedBytes: Int64 = 0,
        completedResourceCount: UInt64 = 0,
        requiredResourceCount: UInt64 = 0,
        isCustomArea: Bool = false,
        countryCode: String = ""
    ) {
        self.id = id
        self.name = name
        self.type = type
        self.sizeMb = sizeMb
        self.minLat = minLat
        self.maxLat = maxLat
        self.minLon = minLon
        self.maxLon = maxLon
        self.minZoom = minZoom
        self.maxZoom = maxZoom
        self.status = status
        self.progressPercent = progressPercent
        self.downloadedBytes = downloadedBytes
        self.completedResourceCount = completedResourceCount
        self.requiredResourceCount = requiredResourceCount
        self.isCustomArea = isCustomArea
        self.countryCode = countryCode
    }
}

public enum PreconfiguredOfflineRegions {
    public struct CountryOption: Identifiable, Equatable {
        public let code: String
        public let name: String
        public let flag: String
        public var id: String { code }
    }

    public static let supportedCountries: [CountryOption] = [
        CountryOption(code: "IN", name: "India", flag: "🇮🇳"),
        CountryOption(code: "DE", name: "Germany", flag: "🇩🇪"),
        CountryOption(code: "AT", name: "Austria", flag: "🇦🇹"),
        CountryOption(code: "IT", name: "Italy", flag: "🇮🇹"),
        CountryOption(code: "CH", name: "Switzerland", flag: "🇨🇭"),
        CountryOption(code: "US", name: "United States", flag: "🇺🇸"),
        CountryOption(code: "GB", name: "United Kingdom", flag: "🇬🇧")
    ]

    public static func detectCountryCode(lat: Double?, lon: Double?, locale: Locale = .current) -> String {
        if let lat = lat, let lon = lon {
            if (6.7...37.5).contains(lat) && (68.0...97.5).contains(lon) { return "IN" }
            if (47.2...55.1).contains(lat) && (5.8...15.2).contains(lon) { return "DE" }
            if (46.3...49.1).contains(lat) && (9.5...17.2).contains(lon) { return "AT" }
            if (45.8...47.9).contains(lat) && (5.9...10.6).contains(lon) { return "CH" }
            if (36.6...47.1).contains(lat) && (6.6...18.6).contains(lon) { return "IT" }
            if (49.9...59.0).contains(lat) && (-8.7...1.9).contains(lon) { return "GB" }
            if (24.0...50.0).contains(lat) && (-125.0 ... -66.0).contains(lon) { return "US" }
        }
        let code = (locale.region?.identifier ?? "IN").uppercased()
        return supportedCountries.contains(where: { $0.code == code }) ? code : "IN"
    }

    public static let ridingZones: [OfflineRegion] = [
        OfflineRegion(id: "zone_ghats", name: "Western Ghats & Sahyadri", type: .ridingZone, sizeMb: 24, minLat: 17.5, maxLat: 19.3, minLon: 73.0, maxLon: 74.5, minZoom: 7.0, maxZoom: 12.0),
        OfflineRegion(id: "zone_ladakh", name: "Ladakh & Spiti Circuit", type: .ridingZone, sizeMb: 28, minLat: 31.5, maxLat: 35.0, minLon: 76.0, maxLon: 79.5, minZoom: 6.0, maxZoom: 11.0),
        OfflineRegion(id: "zone_south", name: "Nilgiris & Munnar Passes", type: .ridingZone, sizeMb: 22, minLat: 9.8, maxLat: 11.8, minLon: 76.2, maxLon: 77.5, minZoom: 7.0, maxZoom: 12.0),
        OfflineRegion(id: "zone_alps_at", name: "Grossglockner Alpine", type: .ridingZone, sizeMb: 18, minLat: 46.8, maxLat: 47.6, minLon: 11.8, maxLon: 13.2, minZoom: 7.0, maxZoom: 12.0),
        OfflineRegion(id: "zone_alps_it", name: "Stelvio & Dolomites", type: .ridingZone, sizeMb: 22, minLat: 46.2, maxLat: 46.8, minLon: 10.2, maxLon: 12.5, minZoom: 7.0, maxZoom: 12.0),
        OfflineRegion(id: "zone_blackforest", name: "Black Forest (B500)", type: .ridingZone, sizeMb: 16, minLat: 47.5, maxLat: 48.8, minLon: 7.8, maxLon: 8.6, minZoom: 7.0, maxZoom: 12.0),
        OfflineRegion(id: "zone_us_tail", name: "Tail of the Dragon", type: .ridingZone, sizeMb: 20, minLat: 35.2, maxLat: 36.2, minLon: -84.2, maxLon: -82.5, minZoom: 7.0, maxZoom: 12.0)
    ]

    public static let states: [OfflineRegion] = [
        // India
        OfflineRegion(id: "in_mh", name: "Maharashtra", type: .state, sizeMb: 35, minLat: 15.6, maxLat: 22.0, minLon: 72.6, maxLon: 80.9, minZoom: 6.0, maxZoom: 10.0, countryCode: "IN"),
        OfflineRegion(id: "in_ka", name: "Karnataka", type: .state, sizeMb: 30, minLat: 11.5, maxLat: 18.4, minLon: 74.0, maxLon: 78.6, minZoom: 6.0, maxZoom: 10.0, countryCode: "IN"),
        OfflineRegion(id: "in_ga", name: "Goa", type: .state, sizeMb: 15, minLat: 14.9, maxLat: 15.8, minLon: 73.6, maxLon: 74.4, minZoom: 7.0, maxZoom: 12.0, countryCode: "IN"),
        OfflineRegion(id: "in_gj", name: "Gujarat", type: .state, sizeMb: 32, minLat: 20.1, maxLat: 24.7, minLon: 68.1, maxLon: 74.5, minZoom: 6.0, maxZoom: 10.0, countryCode: "IN"),
        OfflineRegion(id: "in_dl", name: "Delhi NCR", type: .state, sizeMb: 18, minLat: 28.4, maxLat: 28.9, minLon: 76.8, maxLon: 77.4, minZoom: 7.0, maxZoom: 13.0, countryCode: "IN"),
        OfflineRegion(id: "in_tn", name: "Tamil Nadu", type: .state, sizeMb: 32, minLat: 8.0, maxLat: 13.5, minLon: 76.2, maxLon: 80.3, minZoom: 6.0, maxZoom: 10.0, countryCode: "IN"),
        OfflineRegion(id: "in_kl", name: "Kerala", type: .state, sizeMb: 24, minLat: 8.3, maxLat: 12.8, minLon: 74.8, maxLon: 77.5, minZoom: 6.0, maxZoom: 10.0, countryCode: "IN"),
        OfflineRegion(id: "in_hp", name: "Himachal Pradesh", type: .state, sizeMb: 22, minLat: 30.3, maxLat: 33.2, minLon: 75.5, maxLon: 79.0, minZoom: 6.0, maxZoom: 10.0, countryCode: "IN"),
        OfflineRegion(id: "in_lk", name: "Ladakh & Kashmir", type: .state, sizeMb: 28, minLat: 32.0, maxLat: 35.5, minLon: 74.0, maxLon: 79.5, minZoom: 6.0, maxZoom: 10.0, countryCode: "IN"),
        OfflineRegion(id: "in_uk", name: "Uttarakhand", type: .state, sizeMb: 20, minLat: 28.7, maxLat: 31.4, minLon: 77.5, maxLon: 81.1, minZoom: 6.0, maxZoom: 10.0, countryCode: "IN"),
        OfflineRegion(id: "in_rj", name: "Rajasthan", type: .state, sizeMb: 38, minLat: 23.3, maxLat: 30.2, minLon: 69.5, maxLon: 78.2, minZoom: 6.0, maxZoom: 10.0, countryCode: "IN"),
        // Germany
        OfflineRegion(id: "de_by", name: "Bavaria (Bayern)", type: .state, sizeMb: 36, minLat: 47.2, maxLat: 50.6, minLon: 8.9, maxLon: 13.9, minZoom: 6.0, maxZoom: 10.0, countryCode: "DE"),
        OfflineRegion(id: "de_bw", name: "Baden-Württemberg", type: .state, sizeMb: 32, minLat: 47.5, maxLat: 49.8, minLon: 7.5, maxLon: 10.5, minZoom: 6.0, maxZoom: 10.0, countryCode: "DE"),
        OfflineRegion(id: "de_nw", name: "North Rhine-Westphalia", type: .state, sizeMb: 34, minLat: 50.3, maxLat: 52.6, minLon: 5.8, maxLon: 9.5, minZoom: 6.0, maxZoom: 10.0, countryCode: "DE"),
        // Austria
        OfflineRegion(id: "at_tr", name: "Tyrol (Tirol)", type: .state, sizeMb: 24, minLat: 46.6, maxLat: 47.8, minLon: 10.0, maxLon: 12.9, minZoom: 6.0, maxZoom: 11.0, countryCode: "AT"),
        OfflineRegion(id: "at_sz", name: "Salzburg", type: .state, sizeMb: 20, minLat: 46.9, maxLat: 48.0, minLon: 12.0, maxLon: 13.8, minZoom: 6.0, maxZoom: 11.0, countryCode: "AT"),
        // Italy
        OfflineRegion(id: "it_ta", name: "Trentino-Alto Adige (Dolomites)", type: .state, sizeMb: 28, minLat: 45.6, maxLat: 47.1, minLon: 10.4, maxLon: 12.5, minZoom: 6.0, maxZoom: 11.0, countryCode: "IT"),
        OfflineRegion(id: "it_lm", name: "Lombardy (Stelvio, Como)", type: .state, sizeMb: 30, minLat: 44.6, maxLat: 46.7, minLon: 8.4, maxLon: 11.5, minZoom: 6.0, maxZoom: 10.0, countryCode: "IT"),
        // Switzerland
        OfflineRegion(id: "ch_vs", name: "Valais (Wallis)", type: .state, sizeMb: 20, minLat: 45.9, maxLat: 46.7, minLon: 6.8, maxLon: 8.5, minZoom: 7.0, maxZoom: 12.0, countryCode: "CH"),
        OfflineRegion(id: "ch_gr", name: "Graubünden", type: .state, sizeMb: 22, minLat: 46.2, maxLat: 47.1, minLon: 9.1, maxLon: 10.5, minZoom: 7.0, maxZoom: 12.0, countryCode: "CH"),
        // US
        OfflineRegion(id: "us_ca", name: "California", type: .state, sizeMb: 38, minLat: 32.5, maxLat: 42.0, minLon: -124.4, maxLon: -114.1, minZoom: 5.0, maxZoom: 9.0, countryCode: "US"),
        OfflineRegion(id: "us_co", name: "Colorado", type: .state, sizeMb: 32, minLat: 36.9, maxLat: 41.1, minLon: -109.1, maxLon: -102.0, minZoom: 6.0, maxZoom: 10.0, countryCode: "US"),
        // UK
        OfflineRegion(id: "gb_eng", name: "England (Lake District & Dales)", type: .state, sizeMb: 34, minLat: 50.0, maxLat: 55.8, minLon: -5.7, maxLon: 1.8, minZoom: 6.0, maxZoom: 10.0, countryCode: "GB"),
        OfflineRegion(id: "gb_sct", name: "Scotland (Highlands & NC500)", type: .state, sizeMb: 32, minLat: 54.6, maxLat: 58.7, minLon: -7.5, maxLon: -1.7, minZoom: 6.0, maxZoom: 10.0, countryCode: "GB")
    ]

    public static let countries: [OfflineRegion] = [
        OfflineRegion(id: "cnt_in", name: "India (Full Basemap)", type: .country, sizeMb: 65, minLat: 6.7, maxLat: 35.5, minLon: 68.1, maxLon: 97.4, minZoom: 4.0, maxZoom: 8.0, countryCode: "IN"),
        OfflineRegion(id: "cnt_de", name: "Germany", type: .country, sizeMb: 45, minLat: 47.3, maxLat: 55.1, minLon: 5.9, maxLon: 15.0, minZoom: 5.0, maxZoom: 9.0, countryCode: "DE"),
        OfflineRegion(id: "cnt_at", name: "Austria", type: .country, sizeMb: 30, minLat: 46.4, maxLat: 49.0, minLon: 9.5, maxLon: 17.2, minZoom: 5.0, maxZoom: 9.0, countryCode: "AT"),
        OfflineRegion(id: "cnt_ch", name: "Switzerland", type: .country, sizeMb: 25, minLat: 45.8, maxLat: 47.8, minLon: 5.9, maxLon: 10.5, minZoom: 5.0, maxZoom: 9.0, countryCode: "CH"),
        OfflineRegion(id: "cnt_it", name: "Italy", type: .country, sizeMb: 40, minLat: 36.6, maxLat: 47.1, minLon: 6.6, maxLon: 18.5, minZoom: 5.0, maxZoom: 9.0, countryCode: "IT"),
        OfflineRegion(id: "cnt_fr", name: "France", type: .country, sizeMb: 45, minLat: 41.3, maxLat: 51.1, minLon: -5.1, maxLon: 9.6, minZoom: 5.0, maxZoom: 9.0, countryCode: "FR"),
        OfflineRegion(id: "cnt_uk", name: "United Kingdom", type: .country, sizeMb: 35, minLat: 49.9, maxLat: 58.7, minLon: -8.6, maxLon: 1.8, minZoom: 5.0, maxZoom: 9.0, countryCode: "GB"),
        OfflineRegion(id: "cnt_us", name: "United States", type: .country, sizeMb: 85, minLat: 24.5, maxLat: 49.4, minLon: -125.0, maxLon: -66.9, minZoom: 4.0, maxZoom: 8.0, countryCode: "US"),
        OfflineRegion(id: "cnt_ae", name: "United Arab Emirates", type: .country, sizeMb: 20, minLat: 22.5, maxLat: 26.1, minLon: 51.5, maxLon: 56.4, minZoom: 5.0, maxZoom: 9.0, countryCode: "AE")
    ]

    public static func getAll() -> [OfflineRegion] {
        ridingZones + states + countries
    }
}
