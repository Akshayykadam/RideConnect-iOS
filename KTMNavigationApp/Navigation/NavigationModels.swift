import Foundation
import CoreLocation
import MapKit

/// A single step in a navigation route.
struct RouteStep: Codable, Identifiable, Equatable {
    var id: UUID = UUID()
    let turnIcon: TurnIcon
    let distanceMeters: Int
    let instruction: String
    let extraInfo: String
    let roadName: String
}

/// A leg of a navigation route (origin to waypoint, or waypoint to destination).
struct RouteLeg: Codable, Identifiable, Equatable {
    var id: UUID = UUID()
    let steps: [RouteStep]
    let distanceMeters: Int
    let durationSeconds: Int
    let startAddress: String
    let endAddress: String
}

/// An intermediate stop/waypoint along a multi-stop navigation route.
struct WaypointItem: Identifiable, Equatable, Hashable {
    var id: UUID = UUID()
    var coordinate: CLLocationCoordinate2D?
    var title: String = ""
    var subtitle: String = ""
    
    static func == (lhs: WaypointItem, rhs: WaypointItem) -> Bool {
        lhs.id == rhs.id &&
        lhs.coordinate?.latitude == rhs.coordinate?.latitude &&
        lhs.coordinate?.longitude == rhs.coordinate?.longitude &&
        lhs.title == rhs.title
    }
    
    func hash(into hasher: inout Hasher) {
        hasher.combine(id)
        hasher.combine(coordinate?.latitude)
        hasher.combine(coordinate?.longitude)
        hasher.combine(title)
    }
}

/// Complete route result from a navigation provider.
struct RouteResult: Codable, Identifiable, Equatable {
    var id: UUID = UUID()
    let legs: [RouteLeg]
    let totalDistanceMeters: Int
    let totalDurationSeconds: Int
    let provider: NavigationProviderType
}

/// Current progress along a route.
struct TripProgress: Codable, Equatable {
    let currentStepIndex: Int
    let currentLegIndex: Int
    let distanceToNextTurnMeters: Int
    let remainingDistanceMeters: Int
    let etaMinutes: Int
    let currentStep: RouteStep?
}

/// Real-time navigation update pushed to the TFT.
struct NavigationUpdate: Codable, Equatable {
    let turnIcon: TurnIcon
    let distanceToTurnMeters: Int
    let turnInstruction: String
    let turnExtraInfo: String
    let etaMinutes: Int
    let remainingDistanceMeters: Int
    let isActive: Bool
    var providerName: String = "MapKit"
}

/// Supported navigation providers on iOS.
enum NavigationProviderType: String, Codable, CaseIterable {
    case mapKit = "MapKit"
    case simulator = "Simulator"
    
    var displayName: String {
        self.rawValue
    }
}

// MARK: - Unified Route & Step Models (MapKit + OSRM + Fallbacks)

/// A single step in a unified navigation route.
struct NavRouteStep: Equatable {
    let instructions: String
    let distance: Double // meters
    let notice: String?
    let coordinates: [CLLocationCoordinate2D]
    
    var startCoordinate: CLLocationCoordinate2D {
        coordinates.first ?? kCLLocationCoordinate2DInvalid
    }
    
    static func == (lhs: NavRouteStep, rhs: NavRouteStep) -> Bool {
        lhs.instructions == rhs.instructions &&
        lhs.distance == rhs.distance &&
        lhs.notice == rhs.notice
    }
}

/// Unified navigation route model supporting Valhalla, OSRM, cached, and offline geodesic routes.
struct NavRoute: Identifiable, Equatable {
    let id: String
    let name: String
    let distance: Double // meters
    let expectedTravelTime: TimeInterval // seconds
    let polylineCoordinates: [CLLocationCoordinate2D]
    let steps: [NavRouteStep]
    let trafficSpans: [TrafficSpan]
    let provider: String
    
    init(
        id: String = UUID().uuidString,
        name: String,
        distance: Double,
        expectedTravelTime: TimeInterval,
        polylineCoordinates: [CLLocationCoordinate2D],
        steps: [NavRouteStep],
        trafficSpans: [TrafficSpan] = [],
        provider: String = "Valhalla"
    ) {
        self.id = id
        self.name = name
        self.distance = distance
        self.expectedTravelTime = expectedTravelTime
        self.polylineCoordinates = polylineCoordinates
        self.steps = steps
        self.trafficSpans = trafficSpans
        self.provider = provider
    }
    
    /// Initialize from Apple's native MKRoute
    init(mkRoute: MKRoute, id: String = UUID().uuidString) {
        self.id = id
        self.name = mkRoute.name.isEmpty ? "Apple Maps Route" : mkRoute.name
        self.distance = mkRoute.distance
        self.expectedTravelTime = mkRoute.expectedTravelTime
        
        var coords = [CLLocationCoordinate2D](repeating: kCLLocationCoordinate2DInvalid, count: mkRoute.polyline.pointCount)
        mkRoute.polyline.getCoordinates(&coords, range: NSRange(location: 0, length: mkRoute.polyline.pointCount))
        self.polylineCoordinates = coords
        self.trafficSpans = []
        self.provider = "Apple Maps"
        
        self.steps = mkRoute.steps.map { step in
            var stepCoords = [CLLocationCoordinate2D](repeating: kCLLocationCoordinate2DInvalid, count: step.polyline.pointCount)
            step.polyline.getCoordinates(&stepCoords, range: NSRange(location: 0, length: step.polyline.pointCount))
            if stepCoords.isEmpty {
                stepCoords = [step.polyline.coordinate]
            }
            return NavRouteStep(
                instructions: step.instructions,
                distance: step.distance,
                notice: step.notice,
                coordinates: stepCoords
            )
        }
    }
    
    /// Creates a direct navigational bearing route (safety fallback for remote areas)
    static func createDirectRoute(start: CLLocationCoordinate2D, dest: CLLocationCoordinate2D, title: String) -> NavRoute {
        let startLoc = CLLocation(latitude: start.latitude, longitude: start.longitude)
        let destLoc = CLLocation(latitude: dest.latitude, longitude: dest.longitude)
        let dist = startLoc.distance(from: destLoc)
        let estSeconds = max(60, dist / 11.1) // avg ~40 km/h
        
        let step1 = NavRouteStep(
            instructions: "Head toward \(title)",
            distance: dist,
            notice: "Direct Navigation",
            coordinates: [start, dest]
        )
        let step2 = NavRouteStep(
            instructions: "Arrive at \(title)",
            distance: 0,
            notice: "Destination",
            coordinates: [dest]
        )
        
        return NavRoute(
            id: UUID().uuidString,
            name: title,
            distance: dist,
            expectedTravelTime: estSeconds,
            polylineCoordinates: [start, dest],
            steps: [step1, step2]
        )
    }
    
    static func == (lhs: NavRoute, rhs: NavRoute) -> Bool {
        lhs.id == rhs.id || (
            lhs.name == rhs.name &&
            lhs.distance == rhs.distance &&
            lhs.expectedTravelTime == rhs.expectedTravelTime &&
            lhs.steps == rhs.steps
        )
    }
}

// MARK: - Rich Place & POI Information (Apple MapKit)

/// Customer review shown in-app on the Place Details card.
public struct PlaceReview: Identifiable, Equatable {
    public let id: String
    public let author: String
    public let rating: Int
    public let relativeTime: String?
    public let text: String?

    public init(id: String, author: String, rating: Int, relativeTime: String?, text: String?) {
        self.id = id
        self.author = author
        self.rating = rating
        self.relativeTime = relativeTime
        self.text = text
    }
}

/// Rich POI Place Information
struct PlaceInfo: Identifiable, Equatable {
    var id: String
    var name: String
    var coordinate: CLLocationCoordinate2D
    var category: MKPointOfInterestCategory?
    var categoryName: String
    var categoryIcon: String
    var address: String
    var phoneNumber: String?
    var url: URL?
    var openingHours: String? = nil
    var isOpenNow: Bool? = nil
    var statusDetail: String? = nil
    var weeklyHours: [String] = []
    var priceText: String? = nil
    var editorialSummary: String? = nil
    var photoUrls: [String] = []
    var featureId: String? = nil
    var reviews: [PlaceReview] = []
    var isLoadingDetails: Bool = false
    var rating: Double? = nil
    var reviewCount: Int? = nil
    var distanceMeters: CLLocationDistance?
    var travelTimeSeconds: TimeInterval?
    var isLoadingETA: Bool = false
    
    var formattedDistance: String? {
        guard let dist = distanceMeters else { return nil }
        if dist >= 1000 {
            return String(format: "%.1f km", dist / 1000.0)
        } else {
            return "\(Int(dist)) m"
        }
    }
    
    var formattedTravelTime: String? {
        guard let sec = travelTimeSeconds else { return nil }
        let totalMins = max(1, Int(ceil(sec / 60.0)))
        if totalMins >= 60 {
            let h = totalMins / 60
            let m = totalMins % 60
            return m > 0 ? "\(h) hr \(m) min" : "\(h) hr"
        } else {
            return "\(totalMins) min"
        }
    }
    
    var phoneCallUrl: URL? {
        guard let phone = phoneNumber else { return nil }
        let cleaned = phone.filter { "0123456789+".contains($0) }
        guard !cleaned.isEmpty else { return nil }
        return URL(string: "tel://\(cleaned)")
    }
    
    var googleMapsReviewsUrl: URL? {
        let nameQuery = name.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
        let urlString = "https://www.google.com/maps/search/?api=1&query=\(nameQuery)&center=\(coordinate.latitude),\(coordinate.longitude)"
        return URL(string: urlString)
    }
    
    func openInAppleMaps() {
        let placemark = MKPlacemark(coordinate: coordinate)
        let mapItem = MKMapItem(placemark: placemark)
        mapItem.name = name
        mapItem.phoneNumber = phoneNumber
        mapItem.url = url
        mapItem.pointOfInterestCategory = category
        mapItem.openInMaps(launchOptions: [
            MKLaunchOptionsDirectionsModeKey: MKLaunchOptionsDirectionsModeDriving
        ])
    }
    
    static func from(mapItem: MKMapItem, distance: CLLocationDistance? = nil, travelTime: TimeInterval? = nil) -> PlaceInfo {
        let name = mapItem.name ?? "Selected Location"
        let coord = mapItem.placemark.coordinate
        let cat = mapItem.pointOfInterestCategory
        
        let (icon, catLabel) = Self.categoryDetails(for: cat)
        let addr = Self.formatPlacemark(mapItem.placemark)
        
        let id = "\(coord.latitude),\(coord.longitude)_\(name)"
        return PlaceInfo(
            id: id,
            name: name,
            coordinate: coord,
            category: cat,
            categoryName: catLabel,
            categoryIcon: icon,
            address: addr,
            phoneNumber: mapItem.phoneNumber,
            url: mapItem.url,
            distanceMeters: distance,
            travelTimeSeconds: travelTime,
            isLoadingETA: (distance == nil && travelTime == nil)
        )
    }

    static func from(photonResult: PhotonSearchResult, distance: CLLocationDistance? = nil, travelTime: TimeInterval? = nil) -> PlaceInfo {
        let (icon, catLabel) = Self.categoryDetails(forOsmValue: photonResult.osmValue, osmKey: photonResult.osmKey)
        return PlaceInfo(
            id: photonResult.id,
            name: photonResult.title,
            coordinate: photonResult.coordinate,
            category: nil,
            categoryName: catLabel,
            categoryIcon: icon,
            address: photonResult.subtitle,
            phoneNumber: photonResult.phone,
            url: photonResult.website.flatMap { URL(string: $0) },
            openingHours: photonResult.openingHours,
            rating: photonResult.rating,
            reviewCount: photonResult.reviewCount,
            distanceMeters: distance,
            travelTimeSeconds: travelTime,
            isLoadingETA: (distance == nil && travelTime == nil)
        )
    }

    static func categoryDetails(forOsmValue osmValue: String?, osmKey: String?) -> (icon: String, name: String) {
        switch osmValue?.lowercased() {
        case "fuel":
            return ("fuelpump.fill", "Petrol Station")
        case "charging_station":
            return ("bolt.car.fill", "EV Charger")
        case "cafe":
            return ("cup.and.saucer.fill", "Cafe")
        case "restaurant", "fast_food":
            return ("fork.knife", "Restaurant")
        case "hotel", "motel", "guest_house", "hostel":
            return ("bed.double.fill", "Hotel / Stay")
        case "parking":
            return ("parkingsign", "Parking")
        case "hospital", "clinic":
            return ("cross.case.fill", "Hospital")
        case "pharmacy":
            return ("pills.fill", "Pharmacy")
        case "police":
            return ("shield.fill", "Police Station")
        case "motorcycle", "car_repair", "motorcycle_repair":
            return ("wrench.and.screwdriver.fill", "Auto & Bike Repair")
        default:
            return ("mappin.and.ellipse", "Location")
        }
    }
    
    static func categoryDetails(for category: MKPointOfInterestCategory?) -> (icon: String, name: String) {
        guard let cat = category else {
            return ("mappin.and.ellipse", "Location")
        }
        switch cat {
        case .gasStation:
            return ("fuelpump.fill", "Petrol Station")
        case .evCharger:
            return ("bolt.car.fill", "EV Charger")
        case .cafe:
            return ("cup.and.saucer.fill", "Cafe")
        case .restaurant:
            return ("fork.knife", "Restaurant")
        case .bakery:
            return ("birthday.cake.fill", "Bakery")
        case .hotel:
            return ("bed.double.fill", "Hotel / Stay")
        case .parking:
            return ("parkingsign", "Parking")
        case .hospital:
            return ("cross.case.fill", "Hospital")
        case .pharmacy:
            return ("pills.fill", "Pharmacy")
        case .police:
            return ("shield.fill", "Police Station")
        case .nationalPark:
            return ("tree.fill", "National Park")
        case .campground:
            return ("tent.fill", "Campground")
        case .atm, .bank:
            return ("banknote.fill", "ATM / Bank")
        case .store, .foodMarket:
            return ("cart.fill", "Shop / Store")
        case .publicTransport:
            return ("tram.fill", "Transit")
        default:
            if cat.rawValue.contains("Automotive") || cat.rawValue.contains("Repair") {
                return ("wrench.and.screwdriver.fill", "Auto & Bike Repair")
            }
            return ("mappin.and.ellipse", "Place of Interest")
        }
    }
    
    static func formatPlacemark(_ pm: MKPlacemark) -> String {
        var parts: [String] = []
        if let subThoro = pm.subThoroughfare, let thoro = pm.thoroughfare {
            parts.append("\(subThoro) \(thoro)")
        } else if let thoro = pm.thoroughfare {
            parts.append(thoro)
        }
        if let subLoc = pm.subLocality, !parts.contains(subLoc) {
            parts.append(subLoc)
        }
        if let loc = pm.locality, !parts.contains(loc) {
            parts.append(loc)
        }
        if let admin = pm.administrativeArea, !parts.contains(admin) {
            parts.append(admin)
        }
        if parts.isEmpty {
            return pm.title ?? "Nearby"
        }
        return parts.joined(separator: ", ")
    }
    
    static func == (lhs: PlaceInfo, rhs: PlaceInfo) -> Bool {
        lhs.id == rhs.id &&
        lhs.name == rhs.name &&
        lhs.address == rhs.address &&
        lhs.phoneNumber == rhs.phoneNumber &&
        lhs.openingHours == rhs.openingHours &&
        lhs.isOpenNow == rhs.isOpenNow &&
        lhs.statusDetail == rhs.statusDetail &&
        lhs.weeklyHours == rhs.weeklyHours &&
        lhs.priceText == rhs.priceText &&
        lhs.editorialSummary == rhs.editorialSummary &&
        lhs.photoUrls == rhs.photoUrls &&
        lhs.featureId == rhs.featureId &&
        lhs.reviews == rhs.reviews &&
        lhs.isLoadingDetails == rhs.isLoadingDetails &&
        lhs.rating == rhs.rating &&
        lhs.reviewCount == rhs.reviewCount &&
        lhs.distanceMeters == rhs.distanceMeters &&
        lhs.travelTimeSeconds == rhs.travelTimeSeconds &&
        lhs.isLoadingETA == rhs.isLoadingETA
    }
}

