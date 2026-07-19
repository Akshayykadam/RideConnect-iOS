import Foundation
import Combine
import CoreLocation
import MapKit

@MainActor
final class NavigationViewModel: NSObject, ObservableObject {
    @Published var navState: NavigationEngine.NavState = .idle
    @Published var currentUpdate: NavigationUpdate?
    @Published var isBluetoothConnected = false
    
    // Address Search
    @Published var searchResults: [MKLocalSearchCompletion] = []
    
    private let navigationEngine = NavigationEngine.shared
    private let bleConnectionManager = BLEConnectionManager.shared
    private var searchCompleter = MKLocalSearchCompleter()
    
    private var cancellables = Set<AnyCancellable>()
    
    override init() {
        super.init()
        navigationEngine.$navState
            .receive(on: RunLoop.main)
            .assign(to: &$navState)
            
        navigationEngine.$currentUpdate
            .receive(on: RunLoop.main)
            .assign(to: &$currentUpdate)
            
        bleConnectionManager.$connectionState
            .receive(on: RunLoop.main)
            .map { $0.isConnected }
            .assign(to: &$isBluetoothConnected)
            
        searchCompleter.delegate = self
        searchCompleter.resultTypes = .address
    }
    
    func updateSearchQuery(_ query: String) {
        searchCompleter.queryFragment = query
    }
    
    func selectSearchResult(_ completion: MKLocalSearchCompletion) {
        let searchRequest = MKLocalSearch.Request(completion: completion)
        let search = MKLocalSearch(request: searchRequest)
        
        search.start { [weak self] response, error in
            guard let self = self,
                  let coordinate = response?.mapItems.first?.placemark.coordinate else { return }
            
            self.startMapKitNavigation(to: coordinate)
        }
    }
    
    func startMapKitNavigation(to coordinate: CLLocationCoordinate2D) {
        let provider = MapKitProvider(destination: coordinate)
        navigationEngine.startNavigation(provider: provider)
    }
    
    func stopNavigation() {
        navigationEngine.stopNavigation()
    }
    
    func startSimulation() {
        // Trigger simulated route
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
