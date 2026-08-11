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
        
        // If query looks like a shared URL or coordinate, parse directly
        if query.contains("http") || query.contains("geo:") || query.contains(",") {
            Task {
                await handleSharedUrlOrText(query)
            }
        }
    }
    
    func handleSharedUrlOrText(_ text: String) async {
        let result = await GoogleMapsUrlParser.parseSharedText(text)
        switch result {
        case .location(let location):
            self.searchQuery = ""
            self.searchResults = []
            await self.selectAndStartNavigation(coordinate: location.coordinate, title: location.title)
        case .searchQuery(let cleanQuery):
            self.searchQuery = cleanQuery
            self.searchResults = []
            let searchRequest = MKLocalSearch.Request()
            searchRequest.naturalLanguageQuery = cleanQuery
            if let currentLoc = DeviceSensorProvider.shared.location {
                searchRequest.region = MKCoordinateRegion(center: currentLoc.coordinate, span: MKCoordinateSpan(latitudeDelta: 0.2, longitudeDelta: 0.2))
            }
            let search = MKLocalSearch(request: searchRequest)
            search.start { [weak self] response, error in
                guard let self = self, let item = response?.mapItems.first else { return }
                let title = item.name ?? cleanQuery
                Task {
                    await self.selectAndStartNavigation(coordinate: item.placemark.coordinate, title: title)
                }
            }
        case .notFound:
            break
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
