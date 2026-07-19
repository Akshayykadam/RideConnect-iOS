import Foundation
import CoreBluetooth
import Combine
import os.log

/// Scans for KTM TFT BLE devices using the MAIN_SERVICE UUID.
final class BLEScanner: NSObject, ObservableObject {
    
    struct ScanResultData: Identifiable, Equatable {
        let id: String // peripheral identifier
        let peripheral: CBPeripheral?
        let name: String
        let rssi: Int
        
        static func == (lhs: ScanResultData, rhs: ScanResultData) -> Bool {
            lhs.id == rhs.id
        }
    }
    
    @Published var discoveredDevices: [ScanResultData] = []
    @Published var isScanning = false
    
    private var centralManager: CBCentralManager?
    private let logger = Logger(subsystem: "com.ktmnav.ios", category: "BLEScanner")
    
    func startScan(centralManager: CBCentralManager) {
        self.centralManager = centralManager
        discoveredDevices.removeAll()
        isScanning = true
        
        #if targetEnvironment(simulator)
        // Simulator Mock Scanning!
        // Simulate discovering KTM 390 Adventure and KTM 890 SMT after 1.2 seconds:
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { [weak self] in
            guard let self = self, self.isScanning else { return }
            let dev1 = ScanResultData(id: "MOCK-KTM-390", peripheral: nil, name: "KTM 390 Adventure", rssi: -65)
            let dev2 = ScanResultData(id: "MOCK-KTM-890", peripheral: nil, name: "KTM 890 SMT", rssi: -58)
            self.discoveredDevices = [dev1, dev2]
        }
        logger.info("Started Simulator Mock BLE scan for KTM devices")
        #else
        // Include already-paired peripherals (they may not be advertising)
        let connected = centralManager.retrieveConnectedPeripherals(
            withServices: [KTMCharacteristics.mainService]
        )
        for peripheral in connected {
            let data = ScanResultData(
                id: peripheral.identifier.uuidString,
                peripheral: peripheral,
                name: peripheral.name ?? "KTM TFT",
                rssi: -50 // Fake RSSI for already-connected
            )
            if !discoveredDevices.contains(where: { $0.id == data.id }) {
                discoveredDevices.append(data)
                logger.info("Found already-connected KTM: \(data.name)")
            }
        }
        
        centralManager.scanForPeripherals(
            withServices: [KTMCharacteristics.mainService],
            options: [CBCentralManagerScanOptionAllowDuplicatesKey: false]
        )
        logger.info("Started BLE scan for KTM devices")
        #endif
    }
    
    func stopScan() {
        centralManager?.stopScan()
        isScanning = false
        logger.info("Stopped BLE scan")
    }
    
    func didDiscover(peripheral: CBPeripheral, rssi: NSNumber) {
        let data = ScanResultData(
            id: peripheral.identifier.uuidString,
            peripheral: peripheral,
            name: peripheral.name ?? "Unknown KTM",
            rssi: rssi.intValue
        )
        
        if let idx = discoveredDevices.firstIndex(where: { $0.id == data.id }) {
            discoveredDevices[idx] = data
        } else {
            discoveredDevices.append(data)
            logger.info("Found KTM device: \(data.name) [\(data.id)] RSSI: \(data.rssi)")
        }
    }
}
