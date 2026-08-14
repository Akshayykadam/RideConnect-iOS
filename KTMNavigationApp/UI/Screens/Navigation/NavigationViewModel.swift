import Foundation
import Combine
import CoreLocation
import MapKit
import UIKit

@MainActor
final class NavigationViewModel: NSObject, ObservableObject {
    @Published var navState: NavigationEngine.NavState = .idle
    @Published var currentUpdate: NavigationUpdate?
    @Published var isBluetoothConnected = false
    
    // Address Search & Destination Selection
    @Published var searchQuery = ""
    @Published var searchResults: [MKLocalSearchCompletion] = []
    @Published var searchHistory: [SearchHistoryItem] = []
    @Published var selectedDestination: CLLocationCoordinate2D?
    @Published var selectedDestinationTitle: String?
    @Published var remainingRouteCoordinates: [CLLocationCoordinate2D] = []
    @Published var showArrivalDialog = false
    @Published var isPickingDestinationOnMap = false
    
    private let searchHistoryKey = "saved_search_history_items_v1"
    private let navigationEngine = NavigationEngine.shared
    private let bleConnectionManager = BLEConnectionManager.shared
    private var searchCompleter = MKLocalSearchCompleter()
    private var activeProvider: MapKitProvider?
    
    private var cancellables = Set<AnyCancellable>()
    
    override init() {
        super.init()
        loadSearchHistory()
        
        navigationEngine.$navState
            .receive(on: RunLoop.main)
            .sink { [weak self] state in
                self?.navState = state
                if state == .arrived {
                    if (self?.currentUpdate?.remainingDistanceMeters ?? 0) <= 50 {
                        self?.showArrivalDialog = true
                    }
                }
            }
            .store(in: &cancellables)
            
        navigationEngine.$currentUpdate
            .receive(on: RunLoop.main)
            .sink { [weak self] update in
                self?.currentUpdate = update
                if update?.turnIcon == .end && update?.remainingDistanceMeters ?? 0 <= 50 {
                    self?.showArrivalDialog = true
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
        }
        
        bleConnectionManager.$connectionState
            .receive(on: RunLoop.main)
            .map { $0.isConnected }
            .assign(to: &$isBluetoothConnected)
            
        searchCompleter.delegate = self
        searchCompleter.resultTypes = [.address, .pointOfInterest]
        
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
    
    func updateSearchQuery(_ query: String) {
        searchQuery = query
        searchCompleter.queryFragment = query
        
        // If query looks like a shared URL or Geo URI, parse immediately
        let lower = query.lowercased()
        if lower.contains("http://") || lower.contains("https://") || lower.contains("geo:") || lower.contains("maps.app.goo.gl") || lower.contains("goo.gl") {
            Task {
                await handleSharedUrlOrText(query)
            }
        }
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
                self.searchResults = []
            }
            let coordinate = CLLocationCoordinate2D(latitude: lat, longitude: lon)
            await self.selectAndStartNavigation(coordinate: coordinate, title: title)
            
        case .searchQuery(let cleanQuery, let biasLocation):
            await MainActor.run {
                self.searchQuery = cleanQuery
                self.searchResults = []
            }
            
            let bias = biasLocation ?? DeviceSensorProvider.shared.location?.coordinate
            let primaryName = GoogleMapsUrlParser.extractPrimaryPlaceTitle(cleanQuery)
            
            // 1. MKLocalSearch with full clean query
            if let coord = await performMKLocalSearch(query: cleanQuery, bias: bias) {
                await self.selectAndStartNavigation(coordinate: coord.coordinate, title: coord.title)
                return
            }
            
            // 2. CLGeocoder with full clean query
            if let coord = await performCLGeocode(query: cleanQuery, bias: bias) {
                await self.selectAndStartNavigation(coordinate: coord.coordinate, title: coord.title)
                return
            }
            
            // 3. MKLocalSearch with primary place name
            if primaryName != cleanQuery && primaryName.count >= 3 {
                if let coord = await performMKLocalSearch(query: primaryName, bias: bias) {
                    await self.selectAndStartNavigation(coordinate: coord.coordinate, title: coord.title)
                    return
                }
                
                // 4. CLGeocoder with primary place name
                if let coord = await performCLGeocode(query: primaryName, bias: bias) {
                    await self.selectAndStartNavigation(coordinate: coord.coordinate, title: coord.title)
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
        await withCheckedContinuation { continuation in
            let request = MKLocalSearch.Request()
            request.naturalLanguageQuery = query
            if let bias = bias {
                request.region = MKCoordinateRegion(
                    center: bias,
                    span: MKCoordinateSpan(latitudeDelta: 0.35, longitudeDelta: 0.35)
                )
            }
            let search = MKLocalSearch(request: request)
            search.start { response, _ in
                if let item = response?.mapItems.first {
                    let title = item.name ?? query
                    continuation.resume(returning: GeocodeResult(coordinate: item.placemark.coordinate, title: title))
                } else {
                    continuation.resume(returning: nil)
                }
            }
        }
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
        self.selectedDestination = coordinate
        self.selectedDestinationTitle = title
        if title != "Pinned Location" {
            self.addSearchHistory(title: title, subtitle: "", coordinate: coordinate)
        }
        let provider = MapKitProvider(destination: coordinate)
        self.activeProvider = provider
        
        provider.$remainingPolylineCoordinates
            .receive(on: RunLoop.main)
            .assign(to: &$remainingRouteCoordinates)
            
        await provider.calculateRoute()
        self.navigationEngine.startNavigation(provider: provider)
    }
    
    func pasteFromClipboard() {
        guard UIPasteboard.general.hasStrings,
              let text = UIPasteboard.general.string?.trimmingCharacters(in: .whitespacesAndNewlines),
              !text.isEmpty else { return }
        
        Task {
            await handleSharedUrlOrText(text)
        }
    }
    
    private func dismissKeyboard() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }
    
    func selectSearchResult(_ completion: MKLocalSearchCompletion) {
        dismissKeyboard()
        searchQuery = ""
        searchResults = []
        let searchRequest = MKLocalSearch.Request(completion: completion)
        let search = MKLocalSearch(request: searchRequest)
        
        search.start { [weak self] response, error in
            guard let self = self,
                  let item = response?.mapItems.first else { return }
            
            let coordinate = item.placemark.coordinate
            let title = item.name ?? completion.title
            let subtitle = completion.subtitle
            
            self.addSearchHistory(title: title, subtitle: subtitle, coordinate: coordinate)
            self.previewMapCoordinate(coordinate, title: title)
        }
    }
    
    func searchCategory(_ categoryQuery: String) {
        searchQuery = categoryQuery
        searchCompleter.queryFragment = categoryQuery
    }
    
    func selectMapCoordinate(_ coordinate: CLLocationCoordinate2D, title: String = "Pinned Location") {
        dismissKeyboard()
        if title != "Pinned Location" {
            self.addSearchHistory(title: title, subtitle: "", coordinate: coordinate)
        }
        self.previewMapCoordinate(coordinate, title: title)
    }
    
    func previewMapCoordinate(_ coordinate: CLLocationCoordinate2D, title: String = "Pinned Location") {
        self.selectedDestination = coordinate
        self.selectedDestinationTitle = title
        
        let provider = MapKitProvider(destination: coordinate)
        self.activeProvider = provider
        
        provider.$remainingPolylineCoordinates
            .receive(on: RunLoop.main)
            .assign(to: &$remainingRouteCoordinates)
        
        Task {
            await provider.calculateRoute()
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
        guard !title.isEmpty, title != "Pinned Location" else { return }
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
        guard let dest = selectedDestination else { return }
        if activeProvider == nil {
            activeProvider = MapKitProvider(destination: dest)
        }
        if let provider = activeProvider {
            navigationEngine.startNavigation(provider: provider)
        }
    }
    
    func startMapKitNavigation(to coordinate: CLLocationCoordinate2D, title: String? = nil) {
        dismissKeyboard()
        self.previewMapCoordinate(coordinate, title: title ?? "Destination")
        self.startSelectedDestinationNavigation()
    }
    
    func stopNavigation() {
        activeProvider = nil
        remainingRouteCoordinates = []
        selectedDestination = nil
        selectedDestinationTitle = nil
        showArrivalDialog = false
        navigationEngine.stopNavigation()
    }
    
    func dismissArrivalDialog() {
        showArrivalDialog = false
        stopNavigation()
    }
    
    func startSimulation() {
        let provider = SimulatorProvider()
        navigationEngine.startNavigation(provider: provider)
    }
}

// MARK: - MKLocalSearchCompleterDelegate

extension NavigationViewModel: MKLocalSearchCompleterDelegate {
    nonisolated func completerDidUpdateResults(_ completer: MKLocalSearchCompleter) {
        let results = completer.results
        Task { @MainActor in
            self.searchResults = results
        }
    }
    
    nonisolated func completer(_ completer: MKLocalSearchCompleter, didFailWithError error: Error) {
        // Log: print("Search completion failed: \(error.localizedDescription)")
    }
}

// MARK: - Search History Item Model

struct SearchHistoryItem: Codable, Identifiable, Equatable {
    var id: String
    let title: String
    let subtitle: String
    let latitude: Double
    let longitude: Double
    let timestamp: Date
    
    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }
}
