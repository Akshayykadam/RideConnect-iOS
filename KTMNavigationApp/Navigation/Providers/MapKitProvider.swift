import Foundation
import MapKit
import Combine
import CoreLocation

/// Native MapKit Navigation companion provider.
///
/// Computes routes using Apple's MKDirections and generates active turn-by-turn
/// instructions based on live GPS location, streaming updates to the NavigationEngine.
final class MapKitProvider: NSObject, NavigationProvider, ObservableObject {
    let name = "MapKit"
    
    @Published var isActive = false
    
    @Published var routePolylineCoordinates: [CLLocationCoordinate2D] = []
    @Published var remainingPolylineCoordinates: [CLLocationCoordinate2D] = []
    @Published var availableRoutes: [NavRoute] = []
    @Published var selectedRouteIndex: Int = 0
    @Published var upcomingTurnCoordinate: CLLocationCoordinate2D? = nil

    private let hybridRouteService = HybridRouteService()
    private let offlineRouteEngine = OfflineMotorcycleRouteEngine()
    
    private let updateSubject = PassthroughSubject<NavigationUpdate, Never>()
    var navigationUpdates: AnyPublisher<NavigationUpdate, Never> {
        updateSubject.eraseToAnyPublisher()
    }
    
    var destinationCoordinate: CLLocationCoordinate2D?
    var destinationTitle: String?
    var originCoordinate: CLLocationCoordinate2D?
    var originTitle: String?
    var waypoints: [WaypointItem] = []
    private(set) var activeRoute: NavRoute?
    private var currentStepIndex = 0
    private var activeTargetStepIndex = 0
    private var remainingDistanceMeters = 0
    private var etaMinutes = 0
    private var lastClosestPolylineIndex = 0
    private var stepPolylineIndices: [Int] = []
    private var isCalculatingRoute = false
    private var offRouteCount = 0
    private var lastTrackedStepIdx = -1
    private var minObservedTurnDist = Double.greatestFiniteMagnitude
    
    private let locationManager = CLLocationManager()
    private var cancellables = Set<AnyCancellable>()
    
    init(destination: CLLocationCoordinate2D? = nil, destinationTitle: String? = nil, origin: CLLocationCoordinate2D? = nil, originTitle: String? = nil, waypoints: [WaypointItem] = []) {
        self.destinationCoordinate = destination
        self.destinationTitle = destinationTitle
        self.originCoordinate = origin
        self.originTitle = originTitle
        self.waypoints = waypoints
        super.init()
        locationManager.delegate = self
        locationManager.desiredAccuracy = kCLLocationAccuracyBestForNavigation
        locationManager.distanceFilter = 5 // Update every 5 meters for tight turn tracking
        locationManager.pausesLocationUpdatesAutomatically = false
    }
    
    func setDestination(_ coordinate: CLLocationCoordinate2D) {
        self.destinationCoordinate = coordinate
    }
    
    func setOrigin(_ coordinate: CLLocationCoordinate2D?) {
        self.originCoordinate = coordinate
    }
    
    func setWaypoints(_ waypoints: [WaypointItem]) {
        self.waypoints = waypoints
    }
    
    @discardableResult
    func calculateRoutes() async -> [NavRoute] {
        guard let dest = destinationCoordinate else { return [] }
        
        let currentLoc = locationManager.location ?? DeviceSensorProvider.shared.location
        let startCoord = originCoordinate ?? currentLoc?.coordinate ?? DeviceSensorProvider.shared.location?.coordinate
        
        guard let start = startCoord else {
            KTMLogCollector.shared.add("[ROUTING] No start coordinate available")
            return []
        }
        
        var foundRoutes: [NavRoute] = []
        let waypointCoords = waypoints.compactMap { $0.coordinate }
        let geoWaypoints = ([start] + waypointCoords + [dest]).map { GeoLatLng(coordinate: $0) }
        
        // Tier 1: Hybrid Consensus Engine (Valhalla Motorcycle + OSRM Highway Fallback in parallel)
        if let hybridRoutes = try? await hybridRouteService.calculateRoutes(waypoints: geoWaypoints), !hybridRoutes.isEmpty {
            foundRoutes = hybridRoutes.map { $0.toNavRoute() }
            KTMLogCollector.shared.add("[ROUTING] Hybrid consensus returned \(foundRoutes.count) route(s), primary: \(foundRoutes.first?.provider ?? "unknown")")
        }
        
        // Tier 2: Try Offline Cached Route for this destination
        if foundRoutes.isEmpty,
           let cached = RouteCacheManager.shared.loadCachedRoute(),
           cached.matches(destination: dest) {
            foundRoutes = [NavRoute(cached: cached)]
        }
        
        // Tier 3: Fail-safe On-Device Offline Motorcycle Router (500m geodesic interpolation + synthetic maneuvers)
        if foundRoutes.isEmpty {
            let title = destinationTitle ?? "Destination"
            if let offlineRoute = offlineRouteEngine.buildGeodesicRoute(waypoints: geoWaypoints, destinationTitle: title) {
                foundRoutes = [offlineRoute.toNavRoute()]
            } else {
                foundRoutes = [NavRoute.createDirectRoute(start: start, dest: dest, title: title)]
            }
        }
        
        await MainActor.run {
            self.availableRoutes = foundRoutes
            self.selectedRouteIndex = 0
        }
        
        if let first = foundRoutes.first {
            await applyCalculatedRoute(first)
        }
        
        return foundRoutes
    }
    
    @discardableResult
    func calculateRoute() async -> NavRoute? {
        let routes = await calculateRoutes()
        return routes.first
    }
    
    func selectRoute(at index: Int) async {
        guard index >= 0 && index < availableRoutes.count else { return }
        await MainActor.run {
            self.selectedRouteIndex = index
        }
        let chosen = availableRoutes[index]
        await applyCalculatedRoute(chosen)
    }
    
    // MARK: - Tier 1: Valhalla Motorcycle Routing Service
    
    private func calculateValhallaRoutes(start: CLLocationCoordinate2D, dest: CLLocationCoordinate2D, waypoints: [CLLocationCoordinate2D] = []) async -> [NavRoute] {
        var locations: [[String: Any]] = [
            ["lat": start.latitude, "lon": start.longitude]
        ]
        for wp in waypoints {
            locations.append(["lat": wp.latitude, "lon": wp.longitude])
        }
        locations.append(["lat": dest.latitude, "lon": dest.longitude])
        
        let payload: [String: Any] = [
            "locations": locations,
            "costing": "motorcycle",
            "costing_options": [
                "motorcycle": [
                    "use_highways": 1.0,
                    "use_tolls": 1.0,
                    "use_hills": 0.5,
                    "use_trails": 0.0
                ]
            ],
            "directions_options": [
                "units": "km",
                "language": "en-US"
            ]
        ]
        
        guard let jsonData = try? JSONSerialization.data(withJSONObject: payload),
              let jsonString = String(data: jsonData, encoding: .utf8),
              let encodedParam = jsonString.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
              let url = URL(string: "https://valhalla1.openstreetmap.de/route?json=\(encodedParam)") else {
            return []
        }
        
        var request = URLRequest(url: url)
        request.setValue("KTMNavigationApp/1.0", forHTTPHeaderField: "User-Agent")
        
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 3.5
        config.timeoutIntervalForResource = 4.0
        let session = URLSession(configuration: config)
        
        do {
            let (data, response) = try await session.data(for: request)
            guard let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode == 200,
                  let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let trip = json["trip"] as? [String: Any],
                  let summary = trip["summary"] as? [String: Any],
                  let legs = trip["legs"] as? [[String: Any]],
                  !legs.isEmpty else {
                return []
            }
            
            let totalDistMeters = (summary["length"] as? Double ?? 0.0) * 1000.0
            let totalTimeSeconds = summary["time"] as? Double ?? 0.0
            
            var fullGeometry: [CLLocationCoordinate2D] = []
            var steps: [NavRouteStep] = []
            
            for leg in legs {
                let shapeEncoded = leg["shape"] as? String ?? ""
                let legGeometry = Self.decodePolyline6(shapeEncoded)
                guard !legGeometry.isEmpty else { continue }
                
                let baseOffset = fullGeometry.count
                fullGeometry.append(contentsOf: legGeometry)
                
                if let maneuvers = leg["maneuvers"] as? [[String: Any]] {
                    for m in maneuvers {
                        let instr = m["instruction"] as? String ?? "Follow route"
                        let lenMeters = (m["length"] as? Double ?? 0.0) * 1000.0
                        let streetNames = m["street_names"] as? [String]
                        let road = streetNames?.first ?? ""
                        let beginIdx = (m["begin_shape_index"] as? Int ?? 0) + baseOffset
                        let endIdx = (m["end_shape_index"] as? Int ?? (legGeometry.count - 1)) + baseOffset
                        
                        let stepCoords: [CLLocationCoordinate2D]
                        if beginIdx <= endIdx && endIdx < fullGeometry.count {
                            stepCoords = Array(fullGeometry[beginIdx...endIdx])
                        } else {
                            stepCoords = [fullGeometry.last ?? dest]
                        }
                        
                        steps.append(NavRouteStep(
                            instructions: instr,
                            distance: lenMeters,
                            notice: road.isEmpty ? nil : road,
                            coordinates: stepCoords
                        ))
                    }
                }
            }
            
            guard !fullGeometry.isEmpty else { return [] }
            
            if steps.isEmpty {
                steps.append(NavRouteStep(
                    instructions: "Head toward \(destinationTitle ?? "destination")",
                    distance: totalDistMeters,
                    notice: destinationTitle ?? "Destination",
                    coordinates: fullGeometry
                ))
            }
            
            let routeName = waypoints.isEmpty ? "KTM Motorcycle Route" : "KTM Motorcycle Route (\(waypoints.count) stops)"
            let route = NavRoute(
                id: UUID().uuidString,
                name: routeName,
                distance: totalDistMeters,
                expectedTravelTime: totalTimeSeconds,
                polylineCoordinates: fullGeometry,
                steps: steps
            )
            KTMLogCollector.shared.add("[ROUTING] Valhalla motorcycle route calculated: \(Int(totalDistMeters))m, \(steps.count) steps, \(legs.count) legs")
            return [route]
        } catch {
            KTMLogCollector.shared.add("[ROUTING] Valhalla route request failed/timed out: \(error.localizedDescription)")
            return []
        }
    }
    
    /// Decodes polyline6 geometry returned by Valhalla routing engine
    static func decodePolyline6(_ encoded: String) -> [CLLocationCoordinate2D] {
        var coordinates: [CLLocationCoordinate2D] = []
        var index = encoded.startIndex
        var lat: Int64 = 0
        var lng: Int64 = 0
        
        while index < encoded.endIndex {
            var b: Int64 = 0
            var shift: Int64 = 0
            var result: Int64 = 0
            repeat {
                guard index < encoded.endIndex else { break }
                let ascii = Int64(encoded[index].asciiValue ?? 63) - 63
                index = encoded.index(after: index)
                result |= (ascii & 0x1F) << shift
                shift += 5
                b = ascii
            } while b >= 0x20
            
            let dlat = ((result & 1) != 0 ? ~(result >> 1) : (result >> 1))
            lat += dlat
            
            shift = 0
            result = 0
            repeat {
                guard index < encoded.endIndex else { break }
                let ascii = Int64(encoded[index].asciiValue ?? 63) - 63
                index = encoded.index(after: index)
                result |= (ascii & 0x1F) << shift
                shift += 5
                b = ascii
            } while b >= 0x20
            
            let dlng = ((result & 1) != 0 ? ~(result >> 1) : (result >> 1))
            lng += dlng
            
            coordinates.append(CLLocationCoordinate2D(latitude: Double(lat) / 1e6, longitude: Double(lng) / 1e6))
        }
        return coordinates
    }
    
    // MARK: - Tier 2: Native Apple Maps MKDirections (with 3.0s strict timeout)
    
    private func calculateMKDirectionsRoutes(start: CLLocationCoordinate2D?, dest: CLLocationCoordinate2D, waypoints: [CLLocationCoordinate2D] = []) async -> [NavRoute] {
        guard let start = start else { return [] }
        
        if waypoints.isEmpty {
            let request = MKDirections.Request()
            request.source = MKMapItem(placemark: MKPlacemark(coordinate: start))
            request.destination = MKMapItem(placemark: MKPlacemark(coordinate: dest))
            request.transportType = .automobile
            request.requestsAlternateRoutes = true
            
            return await withThrowingTaskGroup(of: [NavRoute].self) { group in
                group.addTask {
                    let directions = MKDirections(request: request)
                    let response = try await directions.calculate()
                    if !response.routes.isEmpty {
                        return response.routes.enumerated().map { (idx, mkRoute) in
                            let fallbackName = idx == 0 ? "KTM Motorcycle Route" : "Motorcycle Route \(idx + 1)"
                            let routeName = mkRoute.name.isEmpty ? fallbackName : "\(mkRoute.name) (Motorcycle)"
                            let baseNav = NavRoute(mkRoute: mkRoute)
                            return NavRoute(
                                id: UUID().uuidString,
                                name: routeName,
                                distance: baseNav.distance,
                                expectedTravelTime: baseNav.expectedTravelTime,
                                polylineCoordinates: baseNav.polylineCoordinates,
                                steps: baseNav.steps
                            )
                        }
                    }
                    return []
                }
                
                group.addTask {
                    try await Task.sleep(nanoseconds: 8_000_000_000) // 8 seconds timeout for directions
                    throw CancellationError()
                }
                
                do {
                    if let first = try await group.next() {
                        group.cancelAll()
                        return first
                    }
                } catch {
                    group.cancelAll()
                }
                return []
            }
        } else {
            // Multi-stop sequential leg calculation
            let allPoints = [start] + waypoints + [dest]
            var totalDistance: Double = 0
            var totalTime: TimeInterval = 0
            var combinedCoordinates: [CLLocationCoordinate2D] = []
            var combinedSteps: [NavRouteStep] = []
            
            for i in 0..<(allPoints.count - 1) {
                let legStart = allPoints[i]
                let legEnd = allPoints[i + 1]
                let isLastLeg = (i == allPoints.count - 2)
                
                let request = MKDirections.Request()
                request.source = MKMapItem(placemark: MKPlacemark(coordinate: legStart))
                request.destination = MKMapItem(placemark: MKPlacemark(coordinate: legEnd))
                request.transportType = .automobile
                
                do {
                    let directions = MKDirections(request: request)
                    let response = try await directions.calculate()
                    if let best = response.routes.first {
                        totalDistance += best.distance
                        totalTime += best.expectedTravelTime
                        let legNav = NavRoute(mkRoute: best)
                        combinedCoordinates.append(contentsOf: legNav.polylineCoordinates)
                        combinedSteps.append(contentsOf: legNav.steps)
                        
                        if !isLastLeg {
                            let stopIndex = i + 1
                            combinedSteps.append(NavRouteStep(
                                instructions: "Arrive at Stop \(stopIndex)",
                                distance: 50.0,
                                notice: "Waypoint \(stopIndex)",
                                coordinates: [legEnd]
                            ))
                        }
                    }
                } catch {
                    KTMLogCollector.shared.add("[ROUTING] MKDirections leg \(i) failed: \(error.localizedDescription)")
                }
            }
            
            guard !combinedCoordinates.isEmpty else { return [] }
            
            let multiRoute = NavRoute(
                id: UUID().uuidString,
                name: "KTM Motorcycle Route (\(waypoints.count) stops)",
                distance: totalDistance,
                expectedTravelTime: totalTime,
                polylineCoordinates: combinedCoordinates,
                steps: combinedSteps
            )
            return [multiRoute]
        }
    }
    
    // MARK: - Tier 3: OSRM Driving API (with 3.5s strict timeout)
    
    private func calculateOSRMRoutes(start: CLLocationCoordinate2D, dest: CLLocationCoordinate2D, waypoints: [CLLocationCoordinate2D] = []) async -> [NavRoute] {
        let allPoints = [start] + waypoints + [dest]
        let coordsStr = allPoints.map { "\($0.longitude),\($0.latitude)" }.joined(separator: ";")
        let urlString = "https://router.project-osrm.org/route/v1/driving/\(coordsStr)?overview=full&geometries=geojson&steps=true&alternatives=\(waypoints.isEmpty)"
        guard let url = URL(string: urlString) else { return [] }
        
        var request = URLRequest(url: url)
        request.setValue("KTMNavigationApp/1.0", forHTTPHeaderField: "User-Agent")
        
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 3.5
        config.timeoutIntervalForResource = 4.0
        let session = URLSession(configuration: config)
        
        do {
            let (data, response) = try await session.data(for: request)
            guard let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode == 200 else {
                return []
            }
            guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let code = json["code"] as? String, code == "Ok",
                  let routes = json["routes"] as? [[String: Any]],
                  !routes.isEmpty else {
                return []
            }
            
            var parsedRoutes: [NavRoute] = []
            for (idx, routeDict) in routes.enumerated() {
                if let parsed = parseOSRMRouteDict(routeDict, index: idx) {
                    parsedRoutes.append(parsed)
                }
            }
            return parsedRoutes
        } catch {
            KTMLogCollector.shared.add("[ROUTING] OSRM route request failed: \(error.localizedDescription)")
            return []
        }
    }
    
    private func parseOSRMRouteDict(_ routeDict: [String: Any], index: Int) -> NavRoute? {
        let totalDistance = routeDict["distance"] as? Double ?? 0.0
        let totalDuration = routeDict["duration"] as? Double ?? 0.0
        
        // Extract polyline coordinates
        var polylineCoords: [CLLocationCoordinate2D] = []
        if let geom = routeDict["geometry"] as? [String: Any],
           let rawCoords = geom["coordinates"] as? [[Double]] {
            polylineCoords = rawCoords.compactMap { pt in
                guard pt.count >= 2 else { return nil }
                return CLLocationCoordinate2D(latitude: pt[1], longitude: pt[0])
            }
        }
        
        // Extract steps
        var navSteps: [NavRouteStep] = []
        var routeSummary = index == 0 ? (destinationTitle ?? "Fastest Route") : "Alternative \(index + 1)"
        if let legs = routeDict["legs"] as? [[String: Any]], let firstLeg = legs.first {
            if let legSummary = firstLeg["summary"] as? String, !legSummary.isEmpty {
                routeSummary = "via \(legSummary)"
            }
            if let rawSteps = firstLeg["steps"] as? [[String: Any]] {
                for rawStep in rawSteps {
                    let stepDist = rawStep["distance"] as? Double ?? 0.0
                    let roadName = rawStep["name"] as? String ?? ""
                    let maneuver = rawStep["maneuver"] as? [String: Any]
                    let mType = maneuver?["type"] as? String ?? "turn"
                    let mMod = maneuver?["modifier"] as? String ?? ""
                    
                    var stepCoords: [CLLocationCoordinate2D] = []
                    if let sGeom = rawStep["geometry"] as? [String: Any],
                       let sRawCoords = sGeom["coordinates"] as? [[Double]] {
                        stepCoords = sRawCoords.compactMap { pt in
                            guard pt.count >= 2 else { return nil }
                            return CLLocationCoordinate2D(latitude: pt[1], longitude: pt[0])
                        }
                    }
                    if stepCoords.isEmpty, let loc = maneuver?["location"] as? [Double], loc.count >= 2 {
                        stepCoords = [CLLocationCoordinate2D(latitude: loc[1], longitude: loc[0])]
                    }
                    
                    let instruction = self.buildOSRMInstruction(type: mType, modifier: mMod, roadName: roadName)
                    navSteps.append(NavRouteStep(
                        instructions: instruction,
                        distance: stepDist,
                        notice: roadName.isEmpty ? nil : roadName,
                        coordinates: stepCoords
                    ))
                }
            }
        }
        
        if navSteps.isEmpty && !polylineCoords.isEmpty {
            navSteps.append(NavRouteStep(
                instructions: "Head toward \(destinationTitle ?? "destination")",
                distance: totalDistance,
                notice: routeSummary,
                coordinates: polylineCoords
            ))
            navSteps.append(NavRouteStep(
                instructions: "Arrive at destination",
                distance: 0.0,
                notice: "Destination Reached",
                coordinates: [polylineCoords.last!]
            ))
        }
        
        KTMLogCollector.shared.add("[ROUTING] OSRM route #\(index + 1) calculated: \(Int(totalDistance))m, \(navSteps.count) steps")
        return NavRoute(
            id: UUID().uuidString,
            name: routeSummary,
            distance: totalDistance,
            expectedTravelTime: totalDuration,
            polylineCoordinates: polylineCoords,
            steps: navSteps
        )
    }
    
    private func buildOSRMInstruction(type: String, modifier: String, roadName: String) -> String {
        let cleanRoad = roadName.trimmingCharacters(in: .whitespacesAndNewlines)
        let hasRoad = !cleanRoad.isEmpty
        let mod = modifier.trimmingCharacters(in: .whitespacesAndNewlines)
        
        switch type {
        case "depart":
            if mod.isEmpty {
                return hasRoad ? "Head on \(cleanRoad)" : "Head forward on route"
            } else {
                return hasRoad ? "Head \(mod) on \(cleanRoad)" : "Head \(mod)"
            }
            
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
            let dir = mod.isEmpty ? "right" : mod
            return hasRoad ? "Take exit \(dir) onto \(cleanRoad)" : "Take exit \(dir)"
            
        case "merge":
            let dir = mod.isEmpty ? "" : " \(mod)"
            return hasRoad ? "Merge\(dir) onto \(cleanRoad)" : "Merge onto route"
            
        case "end of road":
            let dir = mod.isEmpty ? "ahead" : mod
            return hasRoad ? "Turn \(dir) at end of road onto \(cleanRoad)" : "Turn \(dir) at end of road"
            
        case "new name", "continue":
            return hasRoad ? "Continue onto \(cleanRoad)" : "Continue straight"
            
        case "turn":
            let dir = mod.isEmpty ? "straight" : mod
            return hasRoad ? "Turn \(dir) onto \(cleanRoad)" : "Turn \(dir)"
            
        default:
            if !mod.isEmpty {
                return hasRoad ? "Turn \(mod) onto \(cleanRoad)" : "Turn \(mod)"
            }
            return hasRoad ? "Continue onto \(cleanRoad)" : "Continue on route"
        }
    }
    
    private func applyCalculatedRoute(_ route: NavRoute) async {
        self.activeRoute = route
        self.currentStepIndex = 0
        self.activeTargetStepIndex = 0
        self.lastClosestPolylineIndex = 0
        self.lastTrackedStepIdx = -1
        self.minObservedTurnDist = Double.greatestFiniteMagnitude
        self.remainingDistanceMeters = Int(route.distance)
        self.etaMinutes = Int(route.expectedTravelTime / 60)
        
        let coords = route.polylineCoordinates
        
        var stepIndices: [Int] = []
        var searchIdx = 0
        for step in route.steps {
            let startCoord = self.stepStartCoordinate(step)
            var closest = searchIdx
            var minSqDist = Double.greatestFiniteMagnitude
            if !coords.isEmpty {
                for idx in searchIdx..<coords.count {
                    let dLat = coords[idx].latitude - startCoord.latitude
                    let dLon = coords[idx].longitude - startCoord.longitude
                    let sqDist = dLat * dLat + dLon * dLon
                    if sqDist < minSqDist {
                        minSqDist = sqDist
                        closest = idx
                    }
                }
            }
            stepIndices.append(closest)
            searchIdx = closest
        }
        self.stepPolylineIndices = stepIndices
        
        if let dest = self.destinationCoordinate {
            RouteCacheManager.shared.saveRoute(
                polyline: coords,
                steps: route.steps,
                destination: dest,
                name: route.name
            )
        }
        
        await MainActor.run {
            self.routePolylineCoordinates = coords
            self.remainingPolylineCoordinates = coords
        }
    }
    
    func start() async {
        guard destinationCoordinate != nil else { return }
        
        await MainActor.run {
            self.isActive = true
        }
        
        locationManager.requestWhenInUseAuthorization()
        
        // Use existing activeRoute if pre-calculated, or calculate immediately
        let route: NavRoute?
        if let existing = activeRoute {
            route = existing
        } else {
            route = await calculateRoute()
        }
        
        if let route = route {
            let auth = locationManager.authorizationStatus
            if auth == .authorizedAlways || auth == .authorizedWhenInUse {
                locationManager.allowsBackgroundLocationUpdates = true
                locationManager.showsBackgroundLocationIndicator = true
            }
            locationManager.startUpdatingLocation()
            
            // Determine initial upcoming maneuver step
            let initialTargetIdx: Int
            if let first = route.steps.first, isActionManeuver(first.instructions) {
                initialTargetIdx = 0
            } else if route.steps.count > 1 {
                initialTargetIdx = 1
            } else {
                initialTargetIdx = 0
            }
            self.activeTargetStepIndex = initialTargetIdx
            self.currentStepIndex = max(0, initialTargetIdx - 1)
            self.lastTrackedStepIdx = initialTargetIdx
            
            let targetStep = route.steps[initialTargetIdx]
            let instruction = targetStep.instructions.isEmpty ? "Follow motorcycle route" : targetStep.instructions
            let initialTurnIcon = self.parseTurnDirection(instruction)
            
            let targetPolyIdx = (initialTargetIdx < stepPolylineIndices.count) ? stepPolylineIndices[initialTargetIdx] : 0
            let distToManeuver = distanceAlongPolyline(from: 0, to: targetPolyIdx)
            let firstDist = (initialTargetIdx > 0 && distToManeuver > 0) ? Int(distToManeuver) : (Int(targetStep.distance) > 0 ? Int(targetStep.distance) : Int(route.distance))
            
            let initialUpdate = NavigationUpdate(
                turnIcon: initialTurnIcon,
                distanceToTurnMeters: max(firstDist, 10),
                turnInstruction: cleanInstruction(instruction),
                turnExtraInfo: extractRoadName(from: targetStep.instructions) ?? route.name,
                etaMinutes: self.etaMinutes,
                remainingDistanceMeters: self.remainingDistanceMeters,
                isActive: true,
                providerName: self.name
            )
            self.updateSubject.send(initialUpdate)
        } else {
            await stop()
        }
    }
    
    func stop() async {
        await MainActor.run {
            self.isActive = false
            self.locationManager.stopUpdatingLocation()
            self.locationManager.allowsBackgroundLocationUpdates = false
            NavigationSimulatorManager.shared.stopSimulation()
            self.activeRoute = nil
            self.upcomingTurnCoordinate = nil
            self.activeTargetStepIndex = 0
            self.currentStepIndex = 0
            self.lastTrackedStepIdx = -1
            self.minObservedTurnDist = Double.greatestFiniteMagnitude
        }
    }
    
    /// Resets closest polyline index search position when scrubbed/skipped in Navigation Simulator
    func resetPolylineIndex(to index: Int) {
        guard !routePolylineCoordinates.isEmpty else { return }
        let validIdx = max(0, min(routePolylineCoordinates.count - 1, index))
        self.lastClosestPolylineIndex = validIdx
        let remainingCoords = Array(routePolylineCoordinates[validIdx...])
        Task { @MainActor in
            self.remainingPolylineCoordinates = remainingCoords
        }
        syncActiveStepIndex(forPolylineIndex: validIdx)
    }
    
    /// Checks whether an instruction string represents an actionable maneuver (turn, exit, roundabout, fork, etc.)
    private func isActionManeuver(_ instruction: String) -> Bool {
        let lower = instruction.lowercased()
        return lower.contains("turn") || lower.contains("exit") || lower.contains("fork") ||
               lower.contains("keep") || lower.contains("sharp") || lower.contains("bear") ||
               lower.contains("slight") || lower.contains("u-turn") || lower.contains("uturn") ||
               lower.contains("roundabout") || lower.contains("rotary")
    }
    
    /// Re-syncs the active maneuver target step index when scrubbing to a new polyline position
    private func syncActiveStepIndex(forPolylineIndex polyIdx: Int) {
        guard let route = activeRoute, !stepPolylineIndices.isEmpty else { return }
        for i in 0..<stepPolylineIndices.count {
            let stepStart = stepPolylineIndices[i]
            if polyIdx <= stepStart {
                activeTargetStepIndex = i
                currentStepIndex = max(0, i - 1)
                lastTrackedStepIdx = i
                minObservedTurnDist = Double.greatestFiniteMagnitude
                return
            } else {
                let pastDist = distanceAlongPolyline(from: stepStart, to: min(polyIdx, routePolylineCoordinates.count - 1))
                if pastDist < 25.0 {
                    activeTargetStepIndex = i
                    currentStepIndex = max(0, i - 1)
                    lastTrackedStepIdx = i
                    minObservedTurnDist = Double.greatestFiniteMagnitude
                    return
                }
            }
        }
        activeTargetStepIndex = max(0, route.steps.count - 1)
        currentStepIndex = max(0, activeTargetStepIndex - 1)
        lastTrackedStepIdx = activeTargetStepIndex
        minObservedTurnDist = Double.greatestFiniteMagnitude
    }
    
    /// Computes physical route distance in meters between two indices along the polyline path
    private func distanceAlongPolyline(from startIdx: Int, to endIdx: Int) -> Double {
        guard startIdx < endIdx, endIdx < routePolylineCoordinates.count else { return 0.0 }
        var total = 0.0
        for i in startIdx..<endIdx {
            let c1 = routePolylineCoordinates[i]
            let c2 = routePolylineCoordinates[i + 1]
            let l1 = CLLocation(latitude: c1.latitude, longitude: c1.longitude)
            let l2 = CLLocation(latitude: c2.latitude, longitude: c2.longitude)
            total += l1.distance(from: l2)
        }
        return total
    }
    
    private func stepStartCoordinate(_ step: NavRouteStep) -> CLLocationCoordinate2D {
        step.startCoordinate
    }
    
    func updateNavigation(with location: CLLocation) {
        guard let route = activeRoute else { return }
        
        let locLat = location.coordinate.latitude
        let locLon = location.coordinate.longitude
        let totalCount = routePolylineCoordinates.count
        
        var closestIdx = lastClosestPolylineIndex
        if totalCount > 0 {
            let searchStart = max(0, lastClosestPolylineIndex - 5)
            let searchEnd = min(totalCount - 1, lastClosestPolylineIndex + 150)
            
            var minSqDist = Double.greatestFiniteMagnitude
            
            for idx in searchStart...searchEnd {
                let coord = routePolylineCoordinates[idx]
                let dLat = coord.latitude - locLat
                let dLon = coord.longitude - locLon
                let sqDist = dLat * dLat + dLon * dLon
                if sqDist < minSqDist {
                    minSqDist = sqDist
                    closestIdx = idx
                }
            }
            
            if minSqDist > 0.0001 { // ~100m fallback search
                for (idx, coord) in routePolylineCoordinates.enumerated() {
                    let dLat = coord.latitude - locLat
                    let dLon = coord.longitude - locLon
                    let sqDist = dLat * dLat + dLon * dLon
                    if sqDist < minSqDist {
                        minSqDist = sqDist
                        closestIdx = idx
                    }
                }
            }
            
            if abs(closestIdx - lastClosestPolylineIndex) >= 3 || remainingPolylineCoordinates.isEmpty {
                lastClosestPolylineIndex = closestIdx
                let remainingCoords = Array(routePolylineCoordinates[closestIdx...])
                Task { @MainActor in
                    self.remainingPolylineCoordinates = remainingCoords
                }
            }
            
            let closestCoord = routePolylineCoordinates[closestIdx]
            let closestLoc = CLLocation(latitude: closestCoord.latitude, longitude: closestCoord.longitude)
            let offRouteDistance = location.distance(from: closestLoc)
            
            if offRouteDistance > 75.0 {
                offRouteCount += 1
                if offRouteCount >= 3 && !isCalculatingRoute {
                    offRouteCount = 0
                    isCalculatingRoute = true
                    let rerouteUpdate = NavigationUpdate(
                        turnIcon: .goStraight,
                        distanceToTurnMeters: 0,
                        turnInstruction: "Recalculating route...",
                        turnExtraInfo: "Off Route Rerouting",
                        etaMinutes: etaMinutes,
                        remainingDistanceMeters: remainingDistanceMeters,
                        isActive: true,
                        providerName: name
                    )
                    updateSubject.send(rerouteUpdate)
                    Task {
                        await self.calculateRoute()
                        self.isCalculatingRoute = false
                    }
                    return
                }
            } else {
                offRouteCount = 0
            }
        }
        
        // 1. Calculate remaining distance along route polyline smoothly
        var remainingMeters = 0.0
        if totalCount > 0 {
            let closestCoord = routePolylineCoordinates[closestIdx]
            let closestLoc = CLLocation(latitude: closestCoord.latitude, longitude: closestCoord.longitude)
            remainingMeters += location.distance(from: closestLoc)
            
            if closestIdx < totalCount - 1 {
                remainingMeters += distanceAlongPolyline(from: closestIdx, to: totalCount - 1)
            }
        } else {
            remainingMeters = route.distance
        }
        
        let remainingInt = Int(remainingMeters)
        self.remainingDistanceMeters = remainingInt
        
        // 2. Advance activeTargetStepIndex when rider has passed the maneuver point and progressed 25m into the new street
        while activeTargetStepIndex + 1 < route.steps.count {
            let maneuverPolyIdx = (activeTargetStepIndex < stepPolylineIndices.count) ? stepPolylineIndices[activeTargetStepIndex] : (totalCount - 1)
            if closestIdx > maneuverPolyIdx {
                let distPast = distanceAlongPolyline(from: maneuverPolyIdx, to: closestIdx)
                if distPast >= 25.0 {
                    activeTargetStepIndex += 1
                    minObservedTurnDist = Double.greatestFiniteMagnitude
                } else {
                    break
                }
            } else {
                break
            }
        }
        
        currentStepIndex = max(0, activeTargetStepIndex - 1)
        let currentStep = route.steps[currentStepIndex]
        let targetStep = route.steps[activeTargetStepIndex]
        DispatchQueue.main.async { [weak self] in
            self?.upcomingTurnCoordinate = targetStep.startCoordinate
        }
        
        // 3. Target upcoming maneuver step & calculate distance to turn along route polyline
        let maneuverPolyIdx = (activeTargetStepIndex < stepPolylineIndices.count) ? stepPolylineIndices[activeTargetStepIndex] : (totalCount - 1)
        var distanceToTurnMeters = 0.0
        
        if closestIdx <= maneuverPolyIdx {
            let closestCoord = routePolylineCoordinates[closestIdx]
            let distToClosest = location.distance(from: CLLocation(latitude: closestCoord.latitude, longitude: closestCoord.longitude))
            let distAlong = distanceAlongPolyline(from: closestIdx, to: maneuverPolyIdx)
            distanceToTurnMeters = distToClosest + distAlong
        } else {
            // Within the 0-25m execution zone at the intersection: lock to 0m (or <= 10m)
            let distPast = distanceAlongPolyline(from: maneuverPolyIdx, to: closestIdx)
            distanceToTurnMeters = max(0.0, 10.0 - distPast)
        }
        
        // Anti-jitter filtering: prevents small GPS micro-drift from bouncing distance backwards
        if activeTargetStepIndex != lastTrackedStepIdx {
            lastTrackedStepIdx = activeTargetStepIndex
            minObservedTurnDist = distanceToTurnMeters
        } else {
            if distanceToTurnMeters < minObservedTurnDist {
                minObservedTurnDist = distanceToTurnMeters
            } else if distanceToTurnMeters > minObservedTurnDist + 25.0 {
                // Legitimate move away or missed turn
                minObservedTurnDist = distanceToTurnMeters
            } else {
                distanceToTurnMeters = minObservedTurnDist
            }
        }
        
        let quantizedTurnDist = DistanceQuantizer.quantizeTurnDistance(Int(distanceToTurnMeters))
        let quantizedRemaining = DistanceQuantizer.quantizeRemainingDistance(remainingInt)
        self.remainingDistanceMeters = quantizedRemaining
        
        // 4. Update ETA
        let progressRatio = route.distance > 0 ? remainingMeters / route.distance : 0
        let eta = Int((route.expectedTravelTime * progressRatio) / 60)
        self.etaMinutes = eta
        
        // 5. Direct geographic distance check for destination arrival
        let destCoord = destinationCoordinate ?? (routePolylineCoordinates.last ?? (route.steps.last.map { stepStartCoordinate($0) } ?? kCLLocationCoordinate2DInvalid))
        let destLoc = CLLocation(latitude: destCoord.latitude, longitude: destCoord.longitude)
        let distToDest = location.distance(from: destLoc)
        
        if distToDest <= 35.0 && remainingMeters <= 35.0 {
            let update = NavigationUpdate(
                turnIcon: .end,
                distanceToTurnMeters: 0,
                turnInstruction: "Arrived at destination",
                turnExtraInfo: "Destination Reached",
                etaMinutes: 0,
                remainingDistanceMeters: 0,
                isActive: true,
                providerName: name
            )
            VoiceGuidanceManager.shared.speak(instruction: "Arrived at destination", distanceMeters: 0, isArrival: true)
            updateSubject.send(update)
            return
        }
        
        sendUpdate(targetStep: targetStep, currentStep: currentStep, distance: quantizedTurnDist, remaining: quantizedRemaining, eta: eta)
    }
    
    private func projectPointOntoSegment(_ p: CLLocationCoordinate2D, segmentStart a: CLLocationCoordinate2D, segmentEnd b: CLLocationCoordinate2D) -> CLLocationCoordinate2D {
        let apLat = p.latitude - a.latitude
        let apLon = p.longitude - a.longitude
        let abLat = b.latitude - a.latitude
        let abLon = b.longitude - a.longitude
        
        let abSq = abLat * abLat + abLon * abLon
        if abSq == 0 { return a }
        
        let t = max(0, min(1, (apLat * abLat + apLon * abLon) / abSq))
        return CLLocationCoordinate2D(latitude: a.latitude + t * abLat, longitude: a.longitude + t * abLon)
    }
    
    private func extractRoadName(from instruction: String) -> String? {
        let clean = instruction.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return nil }
        
        let pattern = #"(?:onto|on|towards?|at|into|for|to)\s+([A-Z0-9\s/.-]+)"#
        if let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive),
           let match = regex.firstMatch(in: clean, options: [], range: NSRange(clean.startIndex..., in: clean)),
           let roadRange = Range(match.range(at: 1), in: clean) {
            let candidate = String(clean[roadRange]).trimmingCharacters(in: .whitespacesAndNewlines)
            if !candidate.isEmpty && candidate.count < 32 {
                return candidate
            }
        }
        
        // If string does not contain leading action verbs, it is likely a direct road/place name
        let lower = clean.lowercased()
        let isActionInstruction = lower.hasPrefix("turn") || lower.hasPrefix("take") || lower.hasPrefix("keep") || lower.hasPrefix("head") || lower.hasPrefix("continue") || lower.hasPrefix("slight") || lower.hasPrefix("sharp") || lower.hasPrefix("make") || lower.hasPrefix("bear") || lower.hasPrefix("follow") || lower.hasPrefix("merge")
        
        if !isActionInstruction && clean.count <= 30 {
            return clean
        }
        
        return nil
    }
    
    private func calculateBearing(from start: CLLocationCoordinate2D, to end: CLLocationCoordinate2D) -> Double {
        let lat1 = start.latitude * .pi / 180.0
        let lon1 = start.longitude * .pi / 180.0
        let lat2 = end.latitude * .pi / 180.0
        let lon2 = end.longitude * .pi / 180.0
        
        let dLon = lon2 - lon1
        let y = sin(dLon) * cos(lat2)
        let x = cos(lat1) * sin(lat2) - sin(lat1) * cos(lat2) * cos(dLon)
        let radians = atan2(y, x)
        return (radians * 180.0 / .pi + 360.0).truncatingRemainder(dividingBy: 360.0)
    }
    
    private func stepDirectionBearing(_ step: NavRouteStep, isTarget: Bool) -> Double? {
        let count = step.coordinates.count
        guard count >= 2 else { return nil }
        if isTarget {
            let endIdx = min(count - 1, 3)
            let start = step.coordinates[0]
            let end = step.coordinates[endIdx]
            return calculateBearing(from: start, to: end)
        } else {
            let startIdx = max(0, count - 4)
            let start = step.coordinates[startIdx]
            let end = step.coordinates[count - 1]
            return calculateBearing(from: start, to: end)
        }
    }
    
    private func cleanInstruction(_ text: String) -> String {
        var clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        clean = clean.replacingOccurrences(of: "Bear left", with: "Keep left", options: .caseInsensitive)
        clean = clean.replacingOccurrences(of: "Bear right", with: "Keep right", options: .caseInsensitive)
        clean = clean.replacingOccurrences(of: "Slight left", with: "Keep left", options: .caseInsensitive)
        clean = clean.replacingOccurrences(of: "Slight right", with: "Keep right", options: .caseInsensitive)
        
        let pattern = #"^(?:(?:\b(?:in\s+)?\d+(?:[.,]\d+)?\s*(?:m|km|mi|ft|miles|feet)\b)\s*[•·\-\|:]\s*)+"#
        if let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) {
            let range = NSRange(clean.startIndex..., in: clean)
            clean = regex.stringByReplacingMatches(in: clean, options: [], range: range, withTemplate: "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return clean
    }

    private func sendUpdate(targetStep: NavRouteStep, currentStep: NavRouteStep, distance: Int, remaining: Int? = nil, eta: Int? = nil) {
        var instruction = cleanInstruction(targetStep.instructions)
        if instruction.isEmpty {
            let fallback = cleanInstruction(currentStep.instructions)
            instruction = fallback.isEmpty ? "Continue on route" : fallback
        }
        var turnIcon = parseTurnDirection(instruction)
        
        let isRoundabout = TurnIcon.isRoundabout(code: turnIcon.rawValue)
        let isArrival = turnIcon == .end || instruction.lowercased().contains("destination") || instruction.lowercased().contains("arrive")
        let isExplicitTurn = turnIcon == .turnLeft || turnIcon == .turnRight || turnIcon == .sharpLeft ||
                             turnIcon == .uturnLeft || turnIcon == .uturnRight || turnIcon == .exitRight ||
                             turnIcon == .laneForkLeft || turnIcon == .laneForkRight || turnIcon == .forkThreeWay ||
                             turnIcon == .keepLeft || turnIcon == .keepRight || isRoundabout || isArrival
        
        // Polyline Geometry Verification: Disambiguate when maneuver icon is generic (.goStraight, .headTo, .none)
        let targetStepIdx = activeTargetStepIndex
        if !isExplicitTurn && targetStepIdx < stepPolylineIndices.count {
            let mIdx = stepPolylineIndices[targetStepIdx]
            if mIdx > 0 && mIdx < routePolylineCoordinates.count {
                let pBefore = routePolylineCoordinates[max(0, mIdx - min(4, mIdx))]
                let pAt = routePolylineCoordinates[mIdx]
                let pAfter = routePolylineCoordinates[min(routePolylineCoordinates.count - 1, mIdx + min(4, routePolylineCoordinates.count - 1 - mIdx))]
                
                let bearingIn = calculateBearing(from: pBefore, to: pAt)
                let bearingOut = calculateBearing(from: pAt, to: pAfter)
                let turnAngle = (bearingOut - bearingIn + 540.0).truncatingRemainder(dividingBy: 360.0) - 180.0
                
                // Classify geometry turns without overriding explicit instructions
                if turnAngle <= -30.0 && turnAngle >= -165.0 {
                    turnIcon = .turnLeft
                } else if turnAngle >= 30.0 && turnAngle <= 165.0 {
                    turnIcon = .turnRight
                } else if turnAngle > -30.0 && turnAngle <= -10.0 {
                    turnIcon = .keepLeft
                } else if turnAngle >= 10.0 && turnAngle < 30.0 {
                    turnIcon = .keepRight
                } else if abs(turnAngle) > 165.0 {
                    turnIcon = isLeftHandTraffic() ? .uturnRight : .uturnLeft
                }
            }
        }
        
        // Fallback for straight maneuvers using step direction bearings
        if turnIcon == .goStraight && !isExplicitTurn, let currentBearing = stepDirectionBearing(currentStep, isTarget: false), let targetBearing = stepDirectionBearing(targetStep, isTarget: true) {
            let diff = (targetBearing - currentBearing + 540.0).truncatingRemainder(dividingBy: 360.0) - 180.0
            if diff >= -165.0 && diff <= -35.0 {
                turnIcon = .turnLeft
            } else if diff > -35.0 && diff <= -10.0 {
                turnIcon = .keepLeft
            } else if diff >= 10.0 && diff < 35.0 {
                turnIcon = .keepRight
            } else if diff >= 35.0 && diff <= 165.0 {
                turnIcon = .turnRight
            } else if abs(diff) > 165.0 {
                turnIcon = isLeftHandTraffic() ? .uturnRight : .uturnLeft
            }
        }
        
        // Resolve street name from target maneuver or current street
        let targetRoad = extractRoadName(from: targetStep.instructions)
        let currentRoad = extractRoadName(from: currentStep.instructions)
        let extraInfo = targetRoad ?? currentRoad ?? (targetStep.notice?.isEmpty == false ? targetStep.notice! : (activeRoute?.name ?? "KTM Navigation"))
        
        let update = NavigationUpdate(
            turnIcon: turnIcon,
            distanceToTurnMeters: max(distance, 10),
            turnInstruction: instruction,
            turnExtraInfo: extraInfo,
            etaMinutes: eta ?? self.etaMinutes,
            remainingDistanceMeters: remaining ?? self.remainingDistanceMeters,
            isActive: true,
            providerName: name
        )
        
        VoiceGuidanceManager.shared.speak(instruction: instruction, distanceMeters: max(distance, 10))
        updateSubject.send(update)
    }
    
    private func isLeftHandTraffic() -> Bool {
        let lhtCountries: Set<String> = [
            "IN", "GB", "UK", "AU", "NZ", "JP", "ZA", "IE", "TH", "ID", "MY", "SG", "PK", "BD", "LK", "NP", "CY", "MT", "KE", "JM", "BS"
        ]
        if let country = Locale.current.region?.identifier.uppercased(), lhtCountries.contains(country) {
            return true
        }
        for lang in Locale.preferredLanguages {
            let components = lang.components(separatedBy: "-")
            if components.count > 1, lhtCountries.contains(components.last!.uppercased()) {
                return true
            }
        }
        return false
    }

    private func parseTurnDirection(_ instruction: String) -> TurnIcon {
        let lower = instruction.lowercased()
        
        // 1. Destination side turn checks for non-arrival cases
        if lower.contains("destination is on the left") || lower.contains("destination on the left") {
            return .turnLeft
        }
        if lower.contains("destination is on the right") || lower.contains("destination on the right") {
            return .turnRight
        }
        if lower.contains("destination") || lower.contains("arrive") {
            if lower.contains("left") { return .keepLeft }
            if lower.contains("right") { return .keepRight }
            return .headTo
        }
        
        // 2. U-turns (use word boundary regex to prevent substring collisions)
        let isUturn = lower.range(of: #"\bu-?turn\b"#, options: .regularExpression) != nil
        if isUturn {
            if lower.contains("left") { return .uturnLeft }
            if lower.contains("right") { return .uturnRight }
            return isLeftHandTraffic() ? .uturnRight : .uturnLeft
        }
        
        // 3. Roundabouts
        // Only classify as roundabout if explicit roundabout keywords are present, or explicit ordinal roundabout exit phrasing
        let hasRoundaboutKeyword = lower.contains("roundabout") || lower.contains("rotary") || lower.contains("traffic circle") || lower.contains("round-about") || lower.contains("round about")
        let hasRoundaboutExitPhrase = lower.range(of: #"(?:\btake\s+(?:the\s+)?(?:\d+(?:st|nd|rd|th)?|first|second|third|fourth|fifth|sixth)\s+exit\b)"#, options: .regularExpression) != nil &&
            (hasRoundaboutKeyword || (!lower.contains("highway") && !lower.contains("freeway") && !lower.contains("expressway") && !lower.contains("motorway") && !lower.contains("off-ramp") && !lower.contains("off ramp")))
        
        if hasRoundaboutKeyword || hasRoundaboutExitPhrase {
            let isLht = isLeftHandTraffic()
            
            // Check for explicit directional clauses inside roundabout instruction first
            if lower.contains("turn left") || (lower.contains("left") && !lower.contains("right") && !lower.contains("straight") && !lower.contains("exit")) {
                return isLht ? TurnIcon.forRoundabout(exitNumber: 1, isLht: true) : TurnIcon.forRoundabout(exitNumber: 3, isLht: false)
            }
            if lower.contains("turn right") || (lower.contains("right") && !lower.contains("left") && !lower.contains("straight") && !lower.contains("exit")) {
                return isLht ? TurnIcon.forRoundabout(exitNumber: 3, isLht: true) : TurnIcon.forRoundabout(exitNumber: 1, isLht: false)
            }
            if lower.contains("continue straight") || lower.contains("go straight") || lower.contains("straight") {
                return TurnIcon.forRoundabout(exitNumber: 2, isLht: isLht)
            }
            
            let pattern = #"(?:take\s+(?:the\s+)?(\d+)(?:st|nd|rd|th)?\s+exit|take\s+(\d+)\s+exit|(\d+)(?:st|nd|rd|th)?\s+exit|exit\s+(\d+))"#
            var exitNum = 2 // default to straight-ahead exit 2 (Sector 8 / 180°)
            if let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive),
                let match = regex.firstMatch(in: lower, options: [], range: NSRange(lower.startIndex..., in: lower)) {
                
                var exitStr: String?
                if let r1 = Range(match.range(at: 1), in: lower), !lower[r1].isEmpty {
                    exitStr = String(lower[r1])
                } else if let r2 = Range(match.range(at: 2), in: lower), !lower[r2].isEmpty {
                    exitStr = String(lower[r2])
                } else if let r3 = Range(match.range(at: 3), in: lower), !lower[r3].isEmpty {
                    exitStr = String(lower[r3])
                } else if let r4 = Range(match.range(at: 4), in: lower), !lower[r4].isEmpty {
                    exitStr = String(lower[r4])
                }
                
                if let rawExit = exitStr.flatMap(Int.init) {
                    exitNum = rawExit
                }
            } else if lower.contains("1st") || lower.contains("first") || lower.contains(" 1 exit") {
                exitNum = 1
            } else if lower.contains("2nd") || lower.contains("second") || lower.contains(" 2 exit") {
                exitNum = 2
            } else if lower.contains("3rd") || lower.contains("third") || lower.contains(" 3 exit") {
                exitNum = 3
            } else if lower.contains("4th") || lower.contains("fourth") || lower.contains(" 4 exit") {
                exitNum = 4
            } else if lower.contains("5th") || lower.contains("fifth") || lower.contains(" 5 exit") {
                exitNum = 5
            } else if lower.contains("6th") || lower.contains("sixth") || lower.contains(" 6 exit") {
                exitNum = 6
            }
            
            return TurnIcon.forRoundabout(exitNumber: exitNum, isLht: isLht)
        }
        
        // 4. Highway Exits & Highway Forks
        if lower.contains("exit right") || lower.contains("take exit on the right") || lower.contains("take exit on right") || lower.contains("off-ramp") || lower.contains("off ramp") || lower.contains("take exit") || lower.contains("take the exit") || lower.range(of: #"\bexit\s+\d+\b"#, options: .regularExpression) != nil {
            if lower.contains("left") {
                return lower.contains("keep") || lower.contains("bear") ? .keepLeft : .turnLeft
            }
            return .exitRight
        }
        if lower.contains("exit left") || lower.contains("take exit on the left") || lower.contains("take exit on left") {
            return lower.contains("keep") || lower.contains("bear") ? .keepLeft : .turnLeft
        }
        if lower.contains("fork left") || lower.contains("lane fork left") {
            return .laneForkLeft
        }
        if lower.contains("fork right") || lower.contains("lane fork right") {
            return .laneForkRight
        }
        if lower.contains("three-way fork") || lower.contains("3-way fork") {
            return .forkThreeWay
        }
        
        // 5. Sharp turn checks
        if lower.contains("sharp left") || lower.contains("hard left") { return .sharpLeft }
        if lower.contains("sharp right") || lower.contains("hard right") { return .turnRight }
        
        // 6. Slight / Keep / Ramp checks
        if lower.contains("slight left") || lower.contains("keep left") || lower.contains("stay left") || lower.contains("bear left") || lower.contains("ramp left") {
            return .keepLeft
        }
        if lower.contains("slight right") || lower.contains("keep right") || lower.contains("stay right") || lower.contains("bear right") || lower.contains("ramp right") {
            return .keepRight
        }
        
        // 7. General Left turn checks (e.g. "turn left", "take 2nd left", "left onto")
        if lower.contains("turn left") || lower.contains("take left") || lower.contains("make left") || lower.contains("take a left") || lower.contains("take the left") || lower.contains("left onto") || lower.contains("left on ") || lower.contains("left at") || lower.contains("left towards") || lower.contains("left turn") || lower.range(of: #"(\b|\d+(?:st|nd|rd|th)?\s+)left\b"#, options: .regularExpression) != nil {
            return .turnLeft
        }
        
        // 8. General Right turn checks (e.g. "turn right", "take 2nd right", "right onto")
        if lower.contains("turn right") || lower.contains("take right") || lower.contains("make right") || lower.contains("take a right") || lower.contains("take the right") || lower.contains("right onto") || lower.contains("right on ") || lower.contains("right at") || lower.contains("right towards") || lower.contains("right turn") || lower.range(of: #"(\b|\d+(?:st|nd|rd|th)?\s+)right\b"#, options: .regularExpression) != nil {
            return .turnRight
        }
        
        // 9. Standalone 'left' or 'right' keyword fallback
        if lower.contains("left") && !lower.contains("right") && !lower.contains("straight") {
            return .turnLeft
        }
        if lower.contains("right") && !lower.contains("left") && !lower.contains("straight") {
            return .turnRight
        }
        
        // 10. Merge / Lane / Head / Straight / Ferry
        if lower.contains("merge") || lower.contains("lane") || lower.contains("switch lane") { return .switchLane }
        if lower.contains("head") { return .headTo }
        if lower.contains("ferry") { return .ferry }
        if lower.contains("straight") || lower.contains("continue") || lower.contains("follow") { return .goStraight }
        
        return .goStraight
    }
}

// MARK: - CLLocationManagerDelegate

extension MapKitProvider: CLLocationManagerDelegate {
    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last, isActive else { return }
        updateNavigation(with: location)
    }
    
    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        // Log: print("Location manager failed: \(error.localizedDescription)")
    }
}
