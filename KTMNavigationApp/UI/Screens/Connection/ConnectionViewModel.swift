import Foundation
import Combine

@MainActor
final class ConnectionViewModel: ObservableObject {
    @Published var discoveredDevices: [BLEScanner.ScanResultData] = []
    @Published var isScanning = false
    @Published var connectionState: ConnectionState = .disconnected
    @Published var isBluetoothOn = true
    @Published var totalBytesWritten = 0
    @Published var totalBytesRead = 0
    
    private let bleConnectionManager = BLEConnectionManager.shared
    private var cancellables = Set<AnyCancellable>()
    
    init() {
        bleConnectionManager.$isBluetoothOn
            .receive(on: RunLoop.main)
            .assign(to: &$isBluetoothOn)

        bleConnectionManager.scanner.$discoveredDevices
            .receive(on: RunLoop.main)
            .assign(to: &$discoveredDevices)
            
        bleConnectionManager.scanner.$isScanning
            .receive(on: RunLoop.main)
            .assign(to: &$isScanning)
            
        bleConnectionManager.$connectionState
            .receive(on: RunLoop.main)
            .assign(to: &$connectionState)
            
        bleConnectionManager.diagnostics.$report
            .receive(on: RunLoop.main)
            .sink { [weak self] report in
                self?.totalBytesWritten = report.totalBytesWritten
                self?.totalBytesRead = report.totalBytesRead
            }
            .store(in: &cancellables)
    }
    
    func startScanning() {
        bleConnectionManager.startScan()
    }
    
    func stopScanning() {
        bleConnectionManager.stopScan()
    }
    
    func connect(to device: BLEScanner.ScanResultData) {
        bleConnectionManager.connect(to: device)
    }
    
    func disconnect() {
        bleConnectionManager.disconnect()
    }
}
