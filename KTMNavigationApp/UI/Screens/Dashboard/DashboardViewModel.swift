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
    
    // Lean Angle Telemetry
    @Published var currentLeanAngle: Double = 0.0
    @Published var maxLeanLeft: Double = 0.0
    @Published var maxLeanRight: Double = 0.0
    @Published var isMotionAvailable: Bool = false
    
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
            
        // Monitor real-time lean angle telemetry
        DeviceSensorProvider.shared.$currentLeanAngle
            .receive(on: RunLoop.main)
            .assign(to: &$currentLeanAngle)
            
        DeviceSensorProvider.shared.$maxLeanLeft
            .receive(on: RunLoop.main)
            .assign(to: &$maxLeanLeft)
            
        DeviceSensorProvider.shared.$maxLeanRight
            .receive(on: RunLoop.main)
            .assign(to: &$maxLeanRight)
            
        DeviceSensorProvider.shared.$isMotionAvailable
            .receive(on: RunLoop.main)
            .assign(to: &$isMotionAvailable)
            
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
            .sink { [weak self] recording in
                self?.isRecordingRide = recording
                if !recording {
                    self?.fetchRidesAndStats()
                }
            }
            .store(in: &cancellables)
            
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
    
    func calibrateLeanZero() {
        DeviceSensorProvider.shared.calibrateZero()
    }
    
    func resetLeanPeaks() {
        DeviceSensorProvider.shared.resetPeaks()
    }
    
    func fetchRidesAndStats() {
        var descriptor = FetchDescriptor<RideModel>(
            sortBy: [SortDescriptor(\.startTime, order: .reverse)]
        )
        descriptor.predicate = #Predicate<RideModel> { $0.endTime != nil }
        
        do {
            let allRides = try context.fetch(descriptor)
            self.recentRides = Array(allRides.prefix(5))
            
            // Filter out imported GPX routes from Riding Statistics
            let recordedRides = allRides.filter { !$0.isImported }
            self.totalRides = recordedRides.count
            
            let totalMeters = recordedRides.reduce(0.0) { $0 + $1.totalDistanceMeters }
            self.totalDistanceKm = totalMeters / 1000.0
            
            let totalDurationSeconds = recordedRides.reduce(0.0) { result, ride in
                if let end = ride.endTime {
                    return result + end.timeIntervalSince(ride.startTime)
                }
                return result
            }
            self.totalHours = totalDurationSeconds / 3600.0
        } catch {
            // Log: print("Failed to fetch dashboard stats: \(error)")
        }
    }
}
