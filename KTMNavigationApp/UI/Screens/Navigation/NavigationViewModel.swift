import Foundation
import Combine
import CoreLocation
import UIKit
import SwiftUI

@MainActor
final class NavigationViewModel: NSObject, ObservableObject {
    @Published var navState: NavigationEngine.NavState = .idle
    @Published var currentUpdate: NavigationUpdate?
    @Published var isBluetoothConnected = false
    
    // Address Search & Multi-Stop Waypoint Route Planner
    enum SearchTarget: Equatable {
        case origin
        case destination
        case waypoint(UUID)
    }
    
    @Published var searchQuery = ""
    @Published var originSearchText = ""
    @Published var destSearchText = ""
    @Published var searchResults: [PhotonSearchResult] = []
    @Published var searchHistory: [SearchHistoryItem] = []
    
    // Origin (Start Point)
    @Published var selectedOrigin: CLLocationCoordinate2D? = nil // nil = Current GPS Location
    @Published var selectedOriginTitle: String = "Current Location"
    
    // Destination
    @Published var selectedDestination: CLLocationCoordinate2D?
    @Published var selectedDestinationTitle: String?
    @Published var selectedPlaceInfo: PlaceInfo? = nil
    private var lastInspectedPlace: PlaceInfo? = nil
    
    // Multi-Stop Waypoints
    @Published var waypoints: [WaypointItem] = []
    @Published var activeWaypointId: UUID? = nil
    
    @Published var activeSearchTarget: SearchTarget = .destination
    @Published var isPickingDestinationOnMap = false
    @Published var isPickingOriginOnMap = false
    @Published var isRoutePlannerExpanded = false
    private var autoCollapseTimer: Timer?
    
    // Route & Metrics
    @Published var remainingRouteCoordinates: [CLLocationCoordinate2D] = []
    @Published var availableRoutes: [NavRoute] = []
    @Published var selectedRouteIndex: Int = 0
    @Published var routePreviewDistanceMeters: Int = 0
    @Published var routePreviewDurationSeconds: Int = 0
    @Published var showArrivalDialog = false
    @Published var routingErrorMessage: String? = nil
    @Published var upcomingTurnCoordinate: CLLocationCoordinate2D? = nil
    @Published var poiMarkers: [PhotonSearchResult] = []
    @Published var activePOICategory: POICategory? = nil
    @Published var isSearchingPOIs = false
    
    private let searchHistoryKey = "saved_search_history_items_v1"
    private let navigationEngine = NavigationEngine.shared
    private let bleConnectionManager = BLEConnectionManager.shared
    private var searchTask: Task<Void, Never>?
    private let hybridRouteService = HybridRouteService()
    private var activeProvider: MapKitProvider?
    private var routeCalculationTimeoutTimer: Timer?
    
    private var cancellables = Set<AnyCancellable>()
    
    override init() {
        super.init()
        loadSearchHistory()
        
        navigationEngine.$navState
            .receive(on: RunLoop.main)
            .sink { [weak self] state in
                guard let self = self else { return }
                self.navState = state
                if state == .idle {
                    self.routeCalculationTimeoutTimer?.invalidate()
                    self.routeCalculationTimeoutTimer = nil
                } else if state == .started {
                    self.startRouteCalculationTimeout()
                } else if state == .navigating {
                    self.routeCalculationTimeoutTimer?.invalidate()
                    self.routeCalculationTimeoutTimer = nil
                }
                if state == .arrived {
                    if (self.currentUpdate?.remainingDistanceMeters ?? 0) <= 50 {
                        self.showArrivalDialog = true
                    }
                }
            }
            .store(in: &cancellables)
            
        navigationEngine.$currentUpdate
            .receive(on: RunLoop.main)
            .sink { [weak self] update in
                guard let self = self else { return }
                self.currentUpdate = update
                if update != nil {
                    self.routeCalculationTimeoutTimer?.invalidate()
                    self.routeCalculationTimeoutTimer = nil
                    self.routingErrorMessage = nil
                }
                if update?.turnIcon == .end && update?.remainingDistanceMeters ?? 0 <= 50 {
                    self.showArrivalDialog = true
                }
            }
            .store(in: &cancellables)
            
        navigationEngine.$activePolylineCoordinates
            .receive(on: RunLoop.main)
            .sink { [weak self] coords in
                self?.remainingRouteCoordinates = coords
            }
            .store(in: &cancellables)
            
        if let dest = navigationEngine.activeDestinationCoordinate {
            self.selectedDestination = dest
            self.selectedDestinationTitle = navigationEngine.activeDestinationTitle
            self.destSearchText = navigationEngine.activeDestinationTitle ?? ""
        }
        
        bleConnectionManager.$connectionState
            .receive(on: RunLoop.main)
            .map { $0.isConnected }
            .assign(to: &$isBluetoothConnected)
            
        NotificationCenter.default.publisher(for: .didReceiveSharedLocationUrl)
            .receive(on: RunLoop.main)
            .sink { [weak self] notification in
                if let urlString = notification.object as? String {
                    Task {
                        await self?.handleSharedUrlOrText(urlString)
                    }
                }
            }
            .store(in: &cancellables)
    }
    
    private func startRouteCalculationTimeout() {
        routeCalculationTimeoutTimer?.invalidate()
        routeCalculationTimeoutTimer = Timer.scheduledTimer(withTimeInterval: 12.0, repeats: false) { [weak self] _ in
            guard let self = self else { return }
            if self.navState != .idle && self.currentUpdate == nil {
                self.stopNavigation()
                self.routingErrorMessage = KTMString("nav_route_calc_failed")
            }
        }
    }
    
    private func triggerPhotonAutocomplete(_ query: String) {
        searchTask?.cancel()
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 2 else {
            self.searchResults = []
            return
        }
        let bias = DeviceSensorProvider.shared.location?.coordinate
        searchTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 250_000_000)
            guard !Task.isCancelled else { return }
            let results = await PhotonSearchService.shared.search(query: trimmed, bias: bias, limit: 8)
            guard !Task.isCancelled else { return }
            await MainActor.run {
                self?.searchResults = results
            }
        }
    }

    func updateSearchQuery(_ query: String) {
        searchQuery = query
        triggerPhotonAutocomplete(query)
        
        // If query looks like a shared URL or Geo URI, parse immediately
        let lower = query.lowercased()
        if lower.contains("http://") || lower.contains("https://") || lower.contains("geo:") || lower.contains("maps.app.goo.gl") || lower.contains("goo.gl") {
            Task {
                await handleSharedUrlOrText(query)
            }
        }
    }
    
    func updateOriginSearchQuery(_ query: String) {
        originSearchText = query
        searchQuery = query
        activeSearchTarget = .origin
        triggerPhotonAutocomplete(query)
    }
    
    func updateDestSearchQuery(_ query: String) {
        destSearchText = query
        searchQuery = query
        activeSearchTarget = .destination
        triggerPhotonAutocomplete(query)
    }
    
    func handleSearchSubmit() {
        guard !searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        Task {
            await handleSharedUrlOrText(searchQuery)
        }
    }
    
    func handleSharedUrlOrText(_ text: String) async {
        let result = await GoogleMapsUrlParser.parseSharedText(text)
        switch result {
        case .location(let lat, let lon, let title):
            await MainActor.run {
                self.searchQuery = ""
                self.originSearchText = ""
                self.destSearchText = ""
                self.searchResults = []
            }
            let coordinate = CLLocationCoordinate2D(latitude: lat, longitude: lon)
            if activeSearchTarget == .origin {
                self.selectOriginCoordinate(coordinate, title: title)
            } else {
                await self.selectAndStartNavigation(coordinate: coordinate, title: title)
            }
            
        case .searchQuery(let queryText, let biasLocation):
            let bias = biasLocation ?? DeviceSensorProvider.shared.location?.coordinate
            
            // 1. Try MKLocalSearch directly with full string
            if let result = await performMKLocalSearch(query: queryText, bias: bias) {
                if activeSearchTarget == .origin {
                    self.selectOriginCoordinate(result.coordinate, title: result.title)
                } else {
                    await self.selectAndStartNavigation(coordinate: result.coordinate, title: result.title)
                }
                return
            }
            
            // 2. Try CLGeocoder as secondary fallback
            if let result = await performCLGeocode(query: queryText, bias: bias) {
                if activeSearchTarget == .origin {
                    self.selectOriginCoordinate(result.coordinate, title: result.title)
                } else {
                    await self.selectAndStartNavigation(coordinate: result.coordinate, title: result.title)
                }
                return
            }
            
            // 3. Fallback: Parse queryText removing trailing place tags
            let components = queryText.components(separatedBy: ",")
            if components.count > 1 {
                let primaryName = components[0].trimmingCharacters(in: CharacterSet.whitespacesAndNewlines)
                if let coord = await performMKLocalSearch(query: primaryName, bias: bias) {
                    if activeSearchTarget == .origin {
                        self.selectOriginCoordinate(coord.coordinate, title: coord.title)
                    } else {
                        await self.selectAndStartNavigation(coordinate: coord.coordinate, title: coord.title)
                    }
                    return
                }
                
                // 4. CLGeocoder with primary place name
                if let coord = await performCLGeocode(query: primaryName, bias: bias) {
                    if activeSearchTarget == .origin {
                        self.selectOriginCoordinate(coord.coordinate, title: coord.title)
                    } else {
                        await self.selectAndStartNavigation(coordinate: coord.coordinate, title: coord.title)
                    }
                    return
                }
            }
            
        case .notFound:
            break
        }
    }
    
    private struct GeocodeResult {
        let coordinate: CLLocationCoordinate2D
        let title: String
    }
    
    private func performMKLocalSearch(query: String, bias: CLLocationCoordinate2D?) async -> GeocodeResult? {
        let results = await PhotonSearchService.shared.search(query: query, bias: bias, limit: 1)
        if let first = results.first {
            return GeocodeResult(coordinate: first.coordinate, title: first.title)
        }
        return nil
    }
    
    private func performCLGeocode(query: String, bias: CLLocationCoordinate2D?) async -> GeocodeResult? {
        await withCheckedContinuation { continuation in
            let geocoder = CLGeocoder()
            let region: CLRegion? = bias.map {
                CLCircularRegion(center: $0, radius: 50_000, identifier: "searchBias")
            }
            geocoder.geocodeAddressString(query, in: region) { placemarks, _ in
                if let pm = placemarks?.first, let loc = pm.location {
                    let title = pm.name ?? pm.locality ?? query
                    continuation.resume(returning: GeocodeResult(coordinate: loc.coordinate, title: title))
                } else {
                    continuation.resume(returning: nil)
                }
            }
        }
    }
    
    func selectAndStartNavigation(coordinate: CLLocationCoordinate2D, title: String) async {
        dismissKeyboard()
        self.routingErrorMessage = nil
        self.selectedDestination = coordinate
        self.selectedDestinationTitle = title
        self.destSearchText = title
        if title != "Pinned Location" {
            self.addSearchHistory(title: title, subtitle: "", coordinate: coordinate)
        }
        let provider = MapKitProvider(destination: coordinate, destinationTitle: title, origin: selectedOrigin, originTitle: selectedOriginTitle, waypoints: waypoints)
        self.activeProvider = provider
        
        provider.$remainingPolylineCoordinates
            .receive(on: RunLoop.main)
            .assign(to: &$remainingRouteCoordinates)
            
        provider.$availableRoutes
            .receive(on: RunLoop.main)
            .assign(to: &$availableRoutes)
            
        provider.$selectedRouteIndex
            .receive(on: RunLoop.main)
            .assign(to: &$selectedRouteIndex)

        provider.$upcomingTurnCoordinate
            .receive(on: RunLoop.main)
            .assign(to: &$upcomingTurnCoordinate)
            
        let routes = await provider.calculateRoutes()
        if let route = routes.first {
            self.routePreviewDistanceMeters = Int(route.distance)
            self.routePreviewDurationSeconds = Int(route.expectedTravelTime)
            self.navigationEngine.startNavigation(provider: provider)
        } else {
            self.routingErrorMessage = KTMString("nav_route_calc_failed")
            self.stopNavigation()
        }
    }
    
    func pasteFromClipboard() {
        guard UIPasteboard.general.hasStrings,
              let text = UIPasteboard.general.string?.trimmingCharacters(in: .whitespacesAndNewlines),
              !text.isEmpty else { return }
        
        Task {
            await handleSharedUrlOrText(text)
        }
    }
    
    func cancelSearch() {
        searchTask?.cancel()
        searchTask = nil
        searchQuery = ""
        originSearchText = ""
        destSearchText = ""
        searchResults = []
    }

    private func dismissKeyboard() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }
    
    // ─── Multi-Stop Waypoints Management ─────────────────────────────────
    
    @discardableResult
    func addWaypoint() -> UUID? {
        guard waypoints.count < 5 else { return nil }
        let newWaypoint = WaypointItem()
        waypoints.append(newWaypoint)
        activeSearchTarget = .waypoint(newWaypoint.id)
        activeWaypointId = newWaypoint.id
        isRoutePlannerExpanded = true
        return newWaypoint.id
    }
    
    func updateWaypointSearchQuery(id: UUID, query: String) {
        if let idx = waypoints.firstIndex(where: { $0.id == id }) {
            waypoints[idx].title = query
        }
        searchQuery = query
        activeSearchTarget = .waypoint(id)
        activeWaypointId = id
        triggerPhotonAutocomplete(query)
    }
    
    func clearWaypointCoordinate(id: UUID) {
        if let idx = waypoints.firstIndex(where: { $0.id == id }) {
            waypoints[idx].coordinate = nil
            waypoints[idx].title = ""
        }
        searchQuery = ""
        searchResults = []
        recalculateRoutePreview()
    }
    
    func removeWaypoint(id: UUID) {
        waypoints.removeAll { $0.id == id }
        if activeWaypointId == id {
            activeSearchTarget = .destination
            activeWaypointId = nil
            searchQuery = ""
            searchResults = []
        }
        recalculateRoutePreview()
    }
    
    func updateWaypoint(id: UUID, coordinate: CLLocationCoordinate2D, title: String) {
        dismissKeyboard()
        if let idx = waypoints.firstIndex(where: { $0.id == id }) {
            waypoints[idx].coordinate = coordinate
            waypoints[idx].title = title
            addSearchHistory(title: title, subtitle: "Stop \(idx + 1)", coordinate: coordinate)
        }
        activeSearchTarget = .destination
        activeWaypointId = nil
        searchQuery = ""
        searchResults = []
        recalculateRoutePreview()
    }
    
    func moveWaypoint(from source: IndexSet, to destination: Int) {
        waypoints.move(fromOffsets: source, toOffset: destination)
        recalculateRoutePreview()
    }
    
    func clearWaypoints() {
        waypoints = []
        activeWaypointId = nil
        recalculateRoutePreview()
    }
    
    func selectSearchResult(_ result: PhotonSearchResult) {
        searchTask?.cancel()
        searchTask = nil
        routingErrorMessage = nil
        dismissKeyboard()
        searchQuery = ""
        originSearchText = ""
        destSearchText = ""
        searchResults = []

        let coordinate = result.coordinate
        let title = result.title
        let subtitle = result.subtitle

        self.addSearchHistory(title: title, subtitle: subtitle, coordinate: coordinate)

        switch self.activeSearchTarget {
        case .origin:
            self.selectOriginCoordinate(coordinate, title: title)
        case .destination:
            self.selectPhotonPlace(result)
        case .waypoint(let id):
            self.updateWaypoint(id: id, coordinate: coordinate, title: title)
        }
    }
    
    // MARK: - Rich Place & POI Information (Photon / Overpass)
    
    func selectPhotonPlace(_ result: PhotonSearchResult) {
        searchTask?.cancel()
        searchTask = nil
        routingErrorMessage = nil
        dismissKeyboard()
        searchResults = []
        var place = PlaceInfo.from(photonResult: result)
        place.isLoadingDetails = true
        self.lastInspectedPlace = place
        self.selectedPlaceInfo = place
        
        Task {
            await self.enrichPlaceDetailsAndETA(place)
        }
    }

    /// Opens the Google Maps-style Place Info Card when tapping any coordinate on the map (without immediately routing).
    func inspectTappedMapCoordinate(_ coordinate: CLLocationCoordinate2D) {
        routingErrorMessage = nil
        dismissKeyboard()
        let initialPlace = PlaceInfo(
            id: "tap_\(coordinate.latitude)_\(coordinate.longitude)",
            name: "Dropped Pin",
            coordinate: coordinate,
            category: nil,
            categoryName: "Pinned Location",
            categoryIcon: "mappin.and.ellipse",
            address: String(format: "%.5f, %.5f", coordinate.latitude, coordinate.longitude),
            isLoadingDetails: true,
            isLoadingETA: true
        )
        self.lastInspectedPlace = initialPlace
        self.selectedPlaceInfo = initialPlace

        Task {
            await self.enrichPlaceDetailsAndETA(initialPlace)
        }
    }

    func previewDirectionsToPlace(_ place: PlaceInfo) {
        dismissKeyboard()
        self.lastInspectedPlace = place
        self.selectedPlaceInfo = nil
        if activeSearchTarget == .origin {
            selectOriginCoordinate(place.coordinate, title: place.name)
        } else {
            selectDestinationCoordinate(place.coordinate, title: place.name)
        }
    }

    private func enrichPlaceDetailsAndETA(_ place: PlaceInfo) async {
        // Calculate ETA independently so it never blocks place details from appearing
        Task {
            await self.updateETAForPlace(place)
        }
        async let metaTask = PlaceEnrichmentService.shared.enrich(
            name: place.name,
            addressHint: place.address,
            coordinate: place.coordinate
        )
        async let photonTask = PhotonSearchService.shared.reverseGeocode(coordinate: place.coordinate)

        let (meta, photonMatch) = await (metaTask, photonTask)

        await MainActor.run {
            guard var current = self.selectedPlaceInfo, current.id == place.id else { return }
            current.isLoadingDetails = false
            if current.name == "Dropped Pin", let resolvedName = meta.name, !resolvedName.isEmpty {
                current.name = resolvedName
            }
            if let catIcon = meta.categoryIcon { current.categoryIcon = catIcon }
            if let catName = meta.categoryName { current.categoryName = catName }
            if current.phoneNumber == nil { current.phoneNumber = meta.phoneNumber }
            if current.url == nil { current.url = meta.websiteURL }
            if current.openingHours == nil { current.openingHours = meta.openingHours }
            if current.isOpenNow == nil { current.isOpenNow = meta.isOpenNow }
            if current.statusDetail == nil { current.statusDetail = meta.statusDetail }
            if !meta.weeklyHours.isEmpty { current.weeklyHours = meta.weeklyHours }
            if current.priceText == nil { current.priceText = meta.priceText }
            if current.editorialSummary == nil { current.editorialSummary = meta.editorialSummary }
            if !meta.photoUrls.isEmpty { current.photoUrls = meta.photoUrls }
            if current.featureId == nil { current.featureId = meta.featureId }
            if !meta.reviews.isEmpty { current.reviews = meta.reviews }
            if current.rating == nil { current.rating = meta.rating }
            if current.reviewCount == nil { current.reviewCount = meta.reviewCount }

            if let addr = meta.address, !addr.isEmpty {
                current.address = addr
            } else if let ph = photonMatch {
                if current.name == "Dropped Pin" {
                    current.name = ph.title
                }
                if current.address.isEmpty || (current.address.contains(",") && current.address.count < 24) {
                    current.address = ph.subtitle
                }
            }
            self.lastInspectedPlace = current
            self.selectedPlaceInfo = current
        }
    }
    
    func updateETAForPlace(_ place: PlaceInfo) async {
        let userCoord = DeviceSensorProvider.shared.location?.coordinate 
            ?? selectedOrigin 
            ?? CLLocationCoordinate2D(latitude: 18.5204, longitude: 73.8567)
            
        let waypoints = [GeoLatLng(coordinate: userCoord), GeoLatLng(coordinate: place.coordinate)]
        if let routes = try? await hybridRouteService.calculateRoutes(waypoints: waypoints),
           let route = routes.first {
            await MainActor.run {
                if self.selectedPlaceInfo?.id == place.id {
                    self.selectedPlaceInfo?.distanceMeters = route.totalDistanceMeters
                    self.selectedPlaceInfo?.travelTimeSeconds = route.totalDurationSeconds
                    self.selectedPlaceInfo?.isLoadingETA = false
                }
            }
            return
        }

        let loc1 = CLLocation(latitude: userCoord.latitude, longitude: userCoord.longitude)
        let loc2 = CLLocation(latitude: place.coordinate.latitude, longitude: place.coordinate.longitude)
        let dist = loc1.distance(from: loc2)
        let estSeconds = max(60, (dist / 1000.0) / 40.0 * 3600.0)
        await MainActor.run {
            if self.selectedPlaceInfo?.id == place.id {
                self.selectedPlaceInfo?.distanceMeters = dist
                self.selectedPlaceInfo?.travelTimeSeconds = estSeconds
                self.selectedPlaceInfo?.isLoadingETA = false
            }
        }
    }
    
    func startNavigationToPlace(_ place: PlaceInfo) {
        dismissKeyboard()
        self.lastInspectedPlace = place
        self.selectedDestination = place.coordinate
        self.selectedDestinationTitle = place.name
        self.destSearchText = place.name
        self.selectedPlaceInfo = nil
        startSelectedDestinationNavigation()
    }
    
    func addPlaceAsWaypoint(_ place: PlaceInfo) {
        dismissKeyboard()
        guard waypoints.count < 5 else { return }
        let newWaypoint = WaypointItem(coordinate: place.coordinate, title: place.name)
        waypoints.append(newWaypoint)
        isRoutePlannerExpanded = true
        self.selectedPlaceInfo = nil
        recalculateRoutePreview()
    }
    
    func dismissPlaceInfo() {
        self.selectedPlaceInfo = nil
    }
    
    func searchCategory(_ categoryQuery: String) {
        searchQuery = categoryQuery
        triggerPhotonAutocomplete(categoryQuery)
    }

    func togglePOICategory(_ category: POICategory, mapCenter: CLLocationCoordinate2D) {
        if activePOICategory == category {
            activePOICategory = nil
            poiMarkers = []
            return
        }
        activePOICategory = category
        isSearchingPOIs = true
        let routeCoords = remainingRouteCoordinates
        Task {
            let results: [PhotonSearchResult]
            if routeCoords.count >= 2 {
                results = await OverpassPOIService.shared.searchAlongRoute(category: category, routeCoordinates: routeCoords)
            } else {
                results = await OverpassPOIService.shared.searchArea(category: category, center: mapCenter)
            }
            await MainActor.run {
                self.poiMarkers = results
                self.isSearchingPOIs = false
            }
        }
    }

    func clearPOIMarkers() {
        activePOICategory = nil
        poiMarkers = []
    }
    
    // ─── Dual Route Origin & Destination Controls (Uber-style) ───────────
    
    func swapOriginAndDestination() {
        dismissKeyboard()
        let currentLoc = DeviceSensorProvider.shared.location?.coordinate ?? CLLocationCoordinate2D(latitude: 18.5204, longitude: 73.8567)
        let effectiveOriginCoord = selectedOrigin ?? currentLoc
        let effectiveOriginTitle = (selectedOrigin == nil ? "Current Location" : selectedOriginTitle)
        
        guard let currentDestCoord = selectedDestination else { return }
        let currentDestTitle = selectedDestinationTitle ?? "Destination"
        
        // Swap: Destination becomes Origin, Origin becomes Destination
        self.selectedOrigin = currentDestCoord
        self.selectedOriginTitle = currentDestTitle
        self.originSearchText = currentDestTitle
        
        self.selectedDestination = effectiveOriginCoord
        self.selectedDestinationTitle = effectiveOriginTitle
        self.destSearchText = effectiveOriginTitle
        
        // If there are intermediate waypoints, reverse their order!
        if !waypoints.isEmpty {
            waypoints.reverse()
        }
        
        recalculateRoutePreview()
    }
    
    func resetOriginToCurrentLocation() {
        dismissKeyboard()
        self.selectedOrigin = nil
        self.selectedOriginTitle = "Current Location"
        self.originSearchText = ""
        recalculateRoutePreview()
    }
    
    func selectOriginCoordinate(_ coordinate: CLLocationCoordinate2D, title: String = "Custom Start Point") {
        dismissKeyboard()
        self.selectedOrigin = coordinate
        self.selectedOriginTitle = title
        self.originSearchText = title
        if title != "Custom Start Point" && title != "Pinned Location" {
            self.addSearchHistory(title: title, subtitle: "", coordinate: coordinate)
        }
        recalculateRoutePreview()
    }
    
    func selectDestinationCoordinate(_ coordinate: CLLocationCoordinate2D, title: String = "Pinned Location") {
        dismissKeyboard()
        self.selectedDestination = coordinate
        self.selectedDestinationTitle = title
        self.destSearchText = title
        if title != "Pinned Location" {
            self.addSearchHistory(title: title, subtitle: "", coordinate: coordinate)
        }
        recalculateRoutePreview()
    }
    
    func recalculateRoutePreview() {
        routingErrorMessage = nil
        guard let dest = selectedDestination else {
            availableRoutes = []
            selectedRouteIndex = 0
            remainingRouteCoordinates = []
            routePreviewDistanceMeters = 0
            routePreviewDurationSeconds = 0
            return
        }
        
        let provider = MapKitProvider(destination: dest, destinationTitle: selectedDestinationTitle, origin: selectedOrigin, originTitle: selectedOriginTitle, waypoints: waypoints)
        self.activeProvider = provider
        
        provider.$remainingPolylineCoordinates
            .receive(on: RunLoop.main)
            .assign(to: &$remainingRouteCoordinates)
            
        provider.$availableRoutes
            .receive(on: RunLoop.main)
            .assign(to: &$availableRoutes)
            
        provider.$selectedRouteIndex
            .receive(on: RunLoop.main)
            .assign(to: &$selectedRouteIndex)

        provider.$upcomingTurnCoordinate
            .receive(on: RunLoop.main)
            .assign(to: &$upcomingTurnCoordinate)
        
        Task {
            let routes = await provider.calculateRoutes()
            if let first = routes.first {
                await MainActor.run {
                    self.routePreviewDistanceMeters = Int(first.distance)
                    self.routePreviewDurationSeconds = Int(first.expectedTravelTime)
                    self.scheduleAutoCollapseRoutePlanner(delay: 3.5)
                }
            }
        }
    }
    
    func selectRoute(at index: Int) {
        guard index >= 0 && index < availableRoutes.count else { return }
        selectedRouteIndex = index
        let chosen = availableRoutes[index]
        self.routePreviewDistanceMeters = Int(chosen.distance)
        self.routePreviewDurationSeconds = Int(chosen.expectedTravelTime)
        Task {
            await activeProvider?.selectRoute(at: index)
        }
    }
    
    func selectMapCoordinate(_ coordinate: CLLocationCoordinate2D, title: String = "Pinned Location") {
        if isPickingOriginOnMap {
            isPickingOriginOnMap = false
            selectOriginCoordinate(coordinate, title: title)
        } else if case .waypoint(let id) = activeSearchTarget {
            updateWaypoint(id: id, coordinate: coordinate, title: title)
        } else {
            isPickingDestinationOnMap = false
            selectDestinationCoordinate(coordinate, title: title)
        }
    }
    
    // MARK: - Search History Persistence
    
    func loadSearchHistory() {
        if let data = UserDefaults.standard.data(forKey: searchHistoryKey),
           let items = try? JSONDecoder().decode([SearchHistoryItem].self, from: data) {
            self.searchHistory = Array(items.prefix(3))
        }
    }
    
    func addSearchHistory(title: String, subtitle: String = "", coordinate: CLLocationCoordinate2D) {
        guard !title.isEmpty, title != "Pinned Location", title != "Custom Start Point" else { return }
        var current = searchHistory.filter { $0.title != title }
        let newItem = SearchHistoryItem(
            id: UUID().uuidString,
            title: title,
            subtitle: subtitle,
            latitude: coordinate.latitude,
            longitude: coordinate.longitude,
            timestamp: Date()
        )
        current.insert(newItem, at: 0)
        let trimmed = Array(current.prefix(3))
        self.searchHistory = trimmed
        saveSearchHistory(trimmed)
    }
    
    func removeSearchHistoryItem(_ item: SearchHistoryItem) {
        searchHistory.removeAll { $0.id == item.id || $0.title == item.title }
        saveSearchHistory(searchHistory)
    }
    
    func clearAllSearchHistory() {
        searchHistory = []
        UserDefaults.standard.removeObject(forKey: searchHistoryKey)
    }
    
    private func saveSearchHistory(_ items: [SearchHistoryItem]) {
        if let data = try? JSONEncoder().encode(items) {
            UserDefaults.standard.set(data, forKey: searchHistoryKey)
        }
    }
    
    func startSelectedDestinationNavigation() {
        dismissKeyboard()
        self.routingErrorMessage = nil
        self.isRoutePlannerExpanded = false
        cancelAutoCollapseTimer()
        guard let dest = selectedDestination else { return }
        let provider: MapKitProvider
        if let existing = activeProvider {
            existing.setDestination(dest)
            existing.destinationTitle = selectedDestinationTitle
            existing.setOrigin(selectedOrigin)
            existing.originTitle = selectedOriginTitle
            existing.setWaypoints(waypoints)
            provider = existing
        } else {
            let newProvider = MapKitProvider(destination: dest, destinationTitle: selectedDestinationTitle, origin: selectedOrigin, originTitle: selectedOriginTitle, waypoints: waypoints)
            self.activeProvider = newProvider
            provider = newProvider
        }
        navigationEngine.startNavigation(provider: provider)
    }
    
    func startMapKitNavigation(to coordinate: CLLocationCoordinate2D, title: String? = nil) {
        dismissKeyboard()
        self.selectDestinationCoordinate(coordinate, title: title ?? "Destination")
        self.startSelectedDestinationNavigation()
    }
    
    func scheduleAutoCollapseRoutePlanner(delay: TimeInterval = 4.0) {
        autoCollapseTimer?.invalidate()
        autoCollapseTimer = Timer.scheduledTimer(withTimeInterval: delay, repeats: false) { [weak self] _ in
            Task { @MainActor in
                guard let self = self else { return }
                if self.selectedDestination != nil && !self.isPickingDestinationOnMap && !self.isPickingOriginOnMap && self.navState == .idle {
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.75)) {
                        self.isRoutePlannerExpanded = false
                    }
                }
            }
        }
    }
    
    func cancelAutoCollapseTimer() {
        autoCollapseTimer?.invalidate()
        autoCollapseTimer = nil
    }

    /// Full stop — clears destination and all route state (used when tapping clear/X on the route planner row).
    func stopNavigation() {
        cancelAutoCollapseTimer()
        routeCalculationTimeoutTimer?.invalidate()
        routeCalculationTimeoutTimer = nil
        activeProvider = nil
        availableRoutes = []
        selectedRouteIndex = 0
        remainingRouteCoordinates = []
        selectedDestination = nil
        selectedDestinationTitle = nil
        destSearchText = ""
        waypoints = []
        activeWaypointId = nil
        routePreviewDistanceMeters = 0
        routePreviewDurationSeconds = 0
        isRoutePlannerExpanded = false
        navigationEngine.stopNavigation()
    }
    
    /// Cancel active turn-by-turn navigation, clear all route/planner UI, and show only the destination info card.
    func cancelActiveNavigation() {
        routeCalculationTimeoutTimer?.invalidate()
        routeCalculationTimeoutTimer = nil
        
        let savedDest = selectedDestination
        let savedDestTitle = selectedDestinationTitle
        
        // Stop the engine & clear all navigation / route planner state
        navigationEngine.stopNavigation()
        NavigationLiveActivityManager.shared.endActivity()
        activeProvider = nil
        remainingRouteCoordinates = []
        availableRoutes = []
        selectedRouteIndex = 0
        routePreviewDistanceMeters = 0
        routePreviewDurationSeconds = 0
        routingErrorMessage = nil
        
        selectedDestination = nil
        selectedDestinationTitle = nil
        destSearchText = ""
        selectedOrigin = nil
        selectedOriginTitle = "Current Location"
        originSearchText = ""
        waypoints = []
        activeWaypointId = nil
        isRoutePlannerExpanded = false
        
        // Show only the destination info card
        if let dest = savedDest {
            if let cached = lastInspectedPlace,
               abs(cached.coordinate.latitude - dest.latitude) < 0.0005,
               abs(cached.coordinate.longitude - dest.longitude) < 0.0005 {
                self.selectedPlaceInfo = cached
            } else {
                let title = (savedDestTitle?.isEmpty == false) ? savedDestTitle! : "Destination"
                let place = PlaceInfo(
                    id: "dest_\(dest.latitude)_\(dest.longitude)",
                    name: title,
                    coordinate: dest,
                    category: nil,
                    categoryName: "Location",
                    categoryIcon: "mappin.and.ellipse",
                    address: String(format: "%.5f, %.5f", dest.latitude, dest.longitude),
                    isLoadingDetails: true,
                    isLoadingETA: true
                )
                self.lastInspectedPlace = place
                self.selectedPlaceInfo = place
                Task {
                    await self.enrichPlaceDetailsAndETA(place)
                }
            }
        } else {
            self.selectedPlaceInfo = nil
        }
    }
}

// MARK: - SearchHistoryItem

struct SearchHistoryItem: Identifiable, Codable, Equatable, Hashable {
    let id: String
    let title: String
    let subtitle: String
    let latitude: Double
    let longitude: Double
    let timestamp: Date
    
    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }
}
