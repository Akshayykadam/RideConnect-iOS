import Foundation
import Combine
import CoreLocation
import SwiftData

@MainActor
final class DashboardViewModel: ObservableObject {
    @Published var connectionState: ConnectionState = .disconnected
    @Published var bikeModel: String?
    @Published var isStreamingTelemetry = false
    @Published var rpm = 0
    @Published var voltage: Float = 0.0
    @Published var currentTemp: Int?
    
    @Published var heading = 0
    @Published var altitude = 0
    
    @Published var isNavigating = false
    @Published var currentUpdate: NavigationUpdate?
    
    @Published var isRecordingRide = false
    @Published var currentRideDistance = 0.0
    @Published var currentRideDuration: Int64 = 0
    
    @Published var recentRides: [RideModel] = []
    @Published var totalDistanceKm = 0.0
    @Published var totalRides = 0
    @Published var totalHours = 0.0
    
    private let bleConnectionManager = BLEConnectionManager.shared
    private let telemetryManager = TelemetryManager.shared
    private let weatherEngine = WeatherEngine.shared
    private let navigationEngine = NavigationEngine.shared
    private let rideRecorder = RideRecorder.shared
    private let context = PersistenceController.shared.containerContext
    
    private var cancellables = Set<AnyCancellable>()
    
    init() {
        // Monitor BLE state
        bleConnectionManager.$connectionState
            .receive(on: RunLoop.main)
            .assign(to: &$connectionState)
        
        bleConnectionManager.$bikeModel
            .receive(on: RunLoop.main)
            .assign(to: &$bikeModel)
        
        // Monitor telemetry
        telemetryManager.$telemetryState
            .receive(on: RunLoop.main)
            .sink { [weak self] state in
                self?.isStreamingTelemetry = state.isStreaming
                self?.rpm = state.rpm
                self?.voltage = state.voltage
            }
            .store(in: &cancellables)
        
        // Monitor weather
        weatherEngine.$currentWeatherTemp
            .receive(on: RunLoop.main)
            .assign(to: &$currentTemp)
            
        // Monitor heading and altitude
        DeviceSensorProvider.shared.$heading
            .receive(on: RunLoop.main)
            .assign(to: &$heading)
            
        DeviceSensorProvider.shared.$altitude
            .receive(on: RunLoop.main)
            .assign(to: &$altitude)
            
        // Monitor active navigation
        navigationEngine.$navState
            .receive(on: RunLoop.main)
            .sink { [weak self] state in
                self?.isNavigating = (state == .navigating || state == .started || state == .rerouting)
            }
            .store(in: &cancellables)
            
        navigationEngine.$currentUpdate
            .receive(on: RunLoop.main)
            .assign(to: &$currentUpdate)
            
        // Monitor ride recorder
        rideRecorder.$isRecording
            .receive(on: RunLoop.main)
            .assign(to: &$isRecordingRide)
            
        rideRecorder.$currentStats
            .receive(on: RunLoop.main)
            .sink { [weak self] stats in
                if let stats = stats {
                    self?.currentRideDistance = stats.distanceMeters
                    self?.currentRideDuration = stats.durationSeconds
                } else {
                    self?.currentRideDistance = 0.0
                    self?.currentRideDuration = 0
                }
            }
            .store(in: &cancellables)
    }
    
    func startRideRecording() {
        let activeMac = bleConnectionManager.connectionState.isConnected ? bleConnectionManager.bikeModel : nil
        _ = rideRecorder.startRecording(deviceMac: activeMac)
    }
    
    func stopRideRecording() {
        _ = rideRecorder.stopRecording()
    }
    
    func triggerConnect() {
        bleConnectionManager.startScan()
    }
    
    func fetchRidesAndStats() {
        var descriptor = FetchDescriptor<RideModel>(
            sortBy: [SortDescriptor(\.startTime, order: .reverse)]
        )
        descriptor.predicate = #Predicate<RideModel> { $0.endTime != nil }
        
        do {
            let allRides = try context.fetch(descriptor)
            self.recentRides = Array(allRides.prefix(5))
            self.totalRides = allRides.count
            
            let totalMeters = allRides.reduce(0.0) { $0 + $1.totalDistanceMeters }
            self.totalDistanceKm = totalMeters / 1000.0
            
            let totalDurationSeconds = allRides.reduce(0.0) { result, ride in
                if let end = ride.endTime {
                    return result + end.timeIntervalSince(ride.startTime)
                }
                return result
            }
            self.totalHours = totalDurationSeconds / 3600.0
        } catch {
            print("Failed to fetch dashboard stats: \(error)")
        }
    }
}
