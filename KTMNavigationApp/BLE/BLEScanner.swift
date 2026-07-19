import Foundation
@preconcurrency import CoreBluetooth
import Combine
import os.log

/// Scans for KTM TFT BLE devices using the MAIN_SERVICE UUID.
final class BLEScanner: NSObject, ObservableObject {
    
    struct ScanResultData: Identifiable, Equatable {
        let id: String // peripheral identifier
        let peripheral: CBPeripheral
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
            withServices: nil,
            options: [CBCentralManagerScanOptionAllowDuplicatesKey: false]
        )
        logger.info("Started BLE scan for KTM devices")
    }
    
    func stopScan() {
        centralManager?.stopScan()
        isScanning = false
        logger.info("Stopped BLE scan")
    }
    
    private func isKtmDevice(_ name: String) -> Bool {
        let n = name.lowercased()
        return n.contains("ktm") || n.contains("duke") || n.contains("adventure") || n.contains("tft") || n.contains("hmi") || n.contains("my ride") || n.contains("rc")
    }
    
    func didDiscover(peripheral: CBPeripheral, rssi: NSNumber) {
        let name = peripheral.name ?? ""
        guard isKtmDevice(name) else { return }
        
        let data = ScanResultData(
            id: peripheral.identifier.uuidString,
            peripheral: peripheral,
            name: name,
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
