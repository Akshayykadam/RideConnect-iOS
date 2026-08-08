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
    @Published var selectedDestination: CLLocationCoordinate2D?
    @Published var selectedDestinationTitle: String?
    @Published var remainingRouteCoordinates: [CLLocationCoordinate2D] = []
    @Published var showArrivalDialog = false
    @Published var isPickingDestinationOnMap = false
    
    // Google Maps Clipboard Link Detection
    @Published var detectedClipboardUrl: String?
    @Published var detectedClipboardTitle: String?
    private var lastCheckedClipboard: String?
    
    private let navigationEngine = NavigationEngine.shared
    private let bleConnectionManager = BLEConnectionManager.shared
    private var searchCompleter = MKLocalSearchCompleter()
    private var activeProvider: MapKitProvider?
    
    private var cancellables = Set<AnyCancellable>()
    
    override init() {
        super.init()
        navigationEngine.$navState
            .receive(on: RunLoop.main)
            .sink { [weak self] state in
                self?.navState = state
                if state == .arrived {
                    self?.showArrivalDialog = true
                }
            }
            .store(in: &cancellables)
            
        navigationEngine.$currentUpdate
            .receive(on: RunLoop.main)
            .sink { [weak self] update in
                self?.currentUpdate = update
                if update?.turnIcon == .end {
                    self?.showArrivalDialog = true
                }
            }
            .store(in: &cancellables)
            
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
            self.selectMapCoordinate(location.coordinate, title: location.title)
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
                self.selectMapCoordinate(item.placemark.coordinate, title: title)
            }
        case .notFound:
            break
        }
    }
    
    func checkClipboard() {
        guard UIPasteboard.general.hasStrings,
              let text = UIPasteboard.general.string?.trimmingCharacters(in: .whitespacesAndNewlines),
              !text.isEmpty,
              text != lastCheckedClipboard else { return }
        
        if text.contains("http") || text.contains("geo:") || text.contains("maps") {
            Task {
                let result = await GoogleMapsUrlParser.parseSharedText(text)
                if case .location(let loc) = result {
                    await MainActor.run {
                        self.detectedClipboardUrl = text
                        self.detectedClipboardTitle = loc.title
                    }
                }
            }
        }
    }
    
    func useDetectedClipboardLocation() {
        guard let url = detectedClipboardUrl else { return }
        lastCheckedClipboard = url
        detectedClipboardUrl = nil
        detectedClipboardTitle = nil
        Task {
            await handleSharedUrlOrText(url)
        }
    }
    
    func dismissClipboardBanner() {
        if let url = detectedClipboardUrl {
            lastCheckedClipboard = url
        }
        detectedClipboardUrl = nil
        detectedClipboardTitle = nil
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
            
            self.previewMapCoordinate(coordinate, title: title)
        }
    }
    
    func searchCategory(_ categoryQuery: String) {
        searchQuery = categoryQuery
        searchCompleter.queryFragment = categoryQuery
    }
    
    func selectMapCoordinate(_ coordinate: CLLocationCoordinate2D, title: String = "Pinned Location") {
        dismissKeyboard()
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
        let message = error.localizedDescription
        print("Search completion failed: \(message)")
    }
}
