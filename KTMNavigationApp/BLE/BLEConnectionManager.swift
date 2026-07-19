import Foundation
import CoreBluetooth
import Combine
import os.log

/// Manages the BLE GATT connection to a KTM TFT device.
///
/// Handles: connection, service discovery, auto-reconnect, characteristic I/O,
/// notification subscriptions, and keepalive authentication.
final class BLEConnectionManager: NSObject, ObservableObject {
    static let shared = BLEConnectionManager()
    
    private static let maxReconnectAttempts = 5
    private static let reconnectBaseDelayMs: UInt64 = 1000
    private static let restoreIdentifier = "com.ktmnav.ios.central"
    
    @Published var connectionState: ConnectionState = .disconnected
    @Published var bikeModel: String?
    @Published var isTelemetrySupported = false
    
    let scanner = BLEScanner()
    let diagnostics = BLEDiagnostics()
    let bleQueue = BLEQueue()
    
    /// Publishes received data from BLE notifications/indications
    let receivedData = PassthroughSubject<(CBUUID, Data), Never>()
    /// Emits when connection transitions to Ready after a disconnect
    let reconnectEvents = PassthroughSubject<Void, Never>()
    
    private var centralManager: CBCentralManager!
    private var connectedPeripheral: CBPeripheral?
    private var discoveredCharacteristics: [CBUUID: CBCharacteristic] = [:]
    private var reconnectAttempts = 0
    private var reconnectTask: Task<Void, Never>?
    private var userWantsDisconnect = false
    private var connectionStartTime: Date?
    private var wasConnectedBefore = false
    
    // Write completion continuations
    private var writeCompletion: CheckedContinuation<Bool, Never>?
    
    private let logger = Logger(subsystem: "com.ktmnav.ios", category: "BLEConnectionManager")
    private let authProvider = AESChallengeAuth.shared
    
    // Keepalive throttle
    private var lastChallengeTime: Date = .distantPast
    
    private override init() {
        super.init()
        centralManager = CBCentralManager(
            delegate: self,
            queue: DispatchQueue(label: "com.ktmnav.ble", qos: .userInitiated),
            options: [
                CBCentralManagerOptionRestoreIdentifierKey: Self.restoreIdentifier,
                CBCentralManagerOptionShowPowerAlertKey: true
            ]
        )
    }
    
    // MARK: - Public API
    
    func startScan() {
        #if targetEnvironment(simulator)
        connectionState = .scanning
        scanner.startScan(centralManager: centralManager)
        #else
        guard centralManager.state == .poweredOn else {
            logger.warning("Cannot scan: Bluetooth not powered on")
            return
        }
        connectionState = .scanning
        scanner.startScan(centralManager: centralManager)
        #endif
    }
    
    func stopScan() {
        scanner.stopScan()
        if connectionState == .scanning {
            connectionState = .disconnected
        }
    }
    
    func connect(to scanResult: BLEScanner.ScanResultData) {
        stopScan()
        connectionState = .connecting
        connectionStartTime = Date()
        userWantsDisconnect = false
        diagnostics.recordConnectionAttempt()
        
        #if targetEnvironment(simulator)
        // Simulator Mock Connection
        logger.info("Connecting to Mock KTM: \(scanResult.name) [\(scanResult.id)]")
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
            guard let self = self, self.connectionState == .connecting else { return }
            self.connectionState = .connected
            self.bikeModel = scanResult.name
            self.isTelemetrySupported = true
            self.logger.info("Successfully connected to Mock KTM: \(scanResult.name)")
        }
        #else
        guard let peripheral = scanResult.peripheral else {
            logger.error("Cannot connect: missing physical peripheral reference")
            connectionState = .disconnected
            return
        }
        connectedPeripheral = peripheral
        peripheral.delegate = self
        
        centralManager.connect(peripheral, options: [
            CBConnectPeripheralOptionNotifyOnConnectionKey: true,
            CBConnectPeripheralOptionNotifyOnDisconnectionKey: true
        ])
        
        logger.info("Connecting to \(scanResult.name) [\(scanResult.id)]")
        #endif
    }
    
    func disconnect() {
        userWantsDisconnect = true
        reconnectTask?.cancel()
        reconnectTask = nil
        
        if let peripheral = connectedPeripheral {
            centralManager.cancelPeripheralConnection(peripheral)
        }
        
        authProvider.reset()
        connectedPeripheral = nil
        discoveredCharacteristics.removeAll()
        connectionState = .disconnected
        isTelemetrySupported = false
        wasConnectedBefore = false
        logger.info("Disconnected by user")
    }
    
    /// Write with response (for auth, handshake, state transitions)
    func writeCharacteristic(serviceUUID: CBUUID, characteristicUUID: CBUUID, data: Data) async -> Bool {
        guard let characteristic = discoveredCharacteristics[characteristicUUID],
              let peripheral = connectedPeripheral else {
            logger.error("Cannot write: characteristic \(characteristicUUID) not found")
            return false
        }
        
        return await withCheckedContinuation { continuation in
            DispatchQueue(label: "com.ktmnav.ble.write", qos: .userInitiated).async { [weak self] in
                self?.writeCompletion = continuation
                peripheral.writeValue(data, for: characteristic, type: .withResponse)
                self?.diagnostics.recordWrite(bytes: data.count)
                self?.logger.debug("Write \(data.count) bytes to \(characteristicUUID)")
                
                // Timeout after 5 seconds
                DispatchQueue.global().asyncAfter(deadline: .now() + 5.0) { [weak self] in
                    if let completion = self?.writeCompletion {
                        self?.writeCompletion = nil
                        completion.resume(returning: false)
                        self?.logger.warning("Write timeout for \(characteristicUUID)")
                    }
                }
            }
        }
    }
    
    /// Write without response (for navigation data: 0704-0709)
    func writeCharacteristicNoResponse(serviceUUID: CBUUID, characteristicUUID: CBUUID, data: Data) {
        guard let characteristic = discoveredCharacteristics[characteristicUUID],
              let peripheral = connectedPeripheral else {
            logger.error("Cannot write (no response): characteristic \(characteristicUUID) not found")
            return
        }
        
        peripheral.writeValue(data, for: characteristic, type: .withoutResponse)
        diagnostics.recordWrite(bytes: data.count)
    }
    
    // MARK: - Private Helpers
    
    private func setupNotifications(for peripheral: CBPeripheral) {
        // Subscribe to authentication challenges (0701 - Indication)
        if let authChar = discoveredCharacteristics[KTMCharacteristics.authenticationRequest] {
            peripheral.setNotifyValue(true, for: authChar)
            logger.info("Subscribed to AUTH_REQUEST (0701)")
        }
        
        // Subscribe to TBT navigation requests (070B - Indication)
        if let tbtChar = discoveredCharacteristics[KTMCharacteristics.tbtNavigationRequest] {
            peripheral.setNotifyValue(true, for: tbtChar)
            logger.info("Subscribed to TBT_NAV_REQUEST (070B)")
        }
        
        // Subscribe to PRPC telemetry notifications
        if let prpcNotif = discoveredCharacteristics[KTMCharacteristics.prpcNotification] {
            peripheral.setNotifyValue(true, for: prpcNotif)
            logger.info("Subscribed to PRPC_NOTIFICATION")
        }
        if let prpcResp = discoveredCharacteristics[KTMCharacteristics.prpcResponse] {
            peripheral.setNotifyValue(true, for: prpcResp)
            logger.info("Subscribed to PRPC_RESPONSE")
        }
    }
    
    private func attemptReconnect() {
        guard !userWantsDisconnect, let peripheral = connectedPeripheral else { return }
        guard reconnectAttempts < Self.maxReconnectAttempts else {
            logger.error("Max reconnect attempts reached")
            connectionState = .error(message: "Connection lost after \(Self.maxReconnectAttempts) retries")
            return
        }
        
        reconnectAttempts += 1
        diagnostics.recordReconnect()
        let delay = Self.reconnectBaseDelayMs * UInt64(reconnectAttempts)
        
        logger.info("Reconnecting attempt \(self.reconnectAttempts)/\(Self.maxReconnectAttempts) in \(delay)ms")
        
        reconnectTask = Task {
            try? await Task.sleep(nanoseconds: delay * 1_000_000)
            guard !Task.isCancelled else { return }
            
            await MainActor.run {
                self.connectionState = .connecting
                self.centralManager.connect(peripheral, options: nil)
            }
        }
    }
    
    private func handleAuthChallenge(_ data: Data) {
        let now = Date()
        let elapsed = now.timeIntervalSince(lastChallengeTime) * 1000 // ms
        
        if authProvider.isAuthenticated && elapsed < 200 {
            logger.debug("Throttling auth challenge (\(Int(elapsed))ms since last)")
            return
        }
        lastChallengeTime = now
        
        Task {
            do {
                let response = try await authProvider.processChallenge(data)
                
                guard let authReplyChar = discoveredCharacteristics[KTMCharacteristics.authenticationReply],
                      let peripheral = connectedPeripheral else { return }
                
                peripheral.writeValue(response, for: authReplyChar, type: .withResponse)
                diagnostics.recordWrite(bytes: response.count)
                
                if authProvider.isAuthenticated {
                    await MainActor.run {
                        if self.connectionState != .ready {
                            self.connectionState = .ready
                            self.reconnectAttempts = 0
                            
                            if let start = self.connectionStartTime {
                                let durationMs = Int(Date().timeIntervalSince(start) * 1000)
                                self.diagnostics.recordConnectionSuccess(durationMs: durationMs)
                            }
                            
                            if self.wasConnectedBefore {
                                self.reconnectEvents.send()
                            }
                            self.wasConnectedBefore = true
                            self.logger.info("✅ AUTHENTICATED & READY")
                        }
                    }
                }
            } catch {
                logger.error("Auth challenge processing failed: \(error.localizedDescription)")
            }
        }
    }
}

// MARK: - CBCentralManagerDelegate

extension BLEConnectionManager: CBCentralManagerDelegate {
    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        logger.info("Bluetooth state: \(central.state.rawValue)")
        if central.state != .poweredOn {
            DispatchQueue.main.async {
                self.connectionState = .disconnected
            }
        }
    }
    
    func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral,
                        advertisementData: [String: Any], rssi RSSI: NSNumber) {
        DispatchQueue.main.async {
            self.scanner.didDiscover(peripheral: peripheral, rssi: RSSI)
        }
    }
    
    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        logger.info("Connected to \(peripheral.name ?? "Unknown")")
        DispatchQueue.main.async {
            self.connectionState = .authenticating
        }
        peripheral.discoverServices(nil) // Discover all services
    }
    
    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        let msg = error?.localizedDescription ?? "Unknown error"
        logger.error("Failed to connect: \(msg)")
        diagnostics.recordConnectionFailure(error: msg)
        
        DispatchQueue.main.async {
            self.connectionState = .error(message: msg)
        }
        attemptReconnect()
    }
    
    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        logger.info("Disconnected from \(peripheral.name ?? "Unknown"): \(error?.localizedDescription ?? "clean")")
        
        authProvider.reset()
        discoveredCharacteristics.removeAll()
        
        DispatchQueue.main.async {
            self.connectionState = .disconnected
            self.isTelemetrySupported = false
        }
        
        if !userWantsDisconnect {
            attemptReconnect()
        }
    }
    
    func centralManager(_ central: CBCentralManager, willRestoreState dict: [String: Any]) {
        logger.info("Restoring BLE state")
        if let peripherals = dict[CBCentralManagerRestoredStatePeripheralsKey] as? [CBPeripheral],
           let peripheral = peripherals.first {
            connectedPeripheral = peripheral
            peripheral.delegate = self
        }
    }
}

// MARK: - CBPeripheralDelegate

extension BLEConnectionManager: CBPeripheralDelegate {
    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        guard let services = peripheral.services else { return }
        
        logger.info("Discovered \(services.count) services")
        
        for service in services {
            peripheral.discoverCharacteristics(nil, for: service)
            
            // Check for telemetry support
            if service.uuid == KTMCharacteristics.prpcService ||
               service.uuid == CBUUID(string: "71ced1ac-0200-44f5-9454-806ff70b3e02") {
                DispatchQueue.main.async {
                    self.isTelemetrySupported = true
                }
                // If service is 0200, update telemetry UUIDs
                if service.uuid == CBUUID(string: "71ced1ac-0200-44f5-9454-806ff70b3e02") {
                    KTMCharacteristics.updateTelemetryVersion(useV2: true)
                }
            }
        }
    }
    
    func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        guard let characteristics = service.characteristics else { return }
        
        for char in characteristics {
            discoveredCharacteristics[char.uuid] = char
        }
        
        logger.info("Discovered \(characteristics.count) characteristics for service \(service.uuid)")
        
        let totalChars = discoveredCharacteristics.count
        let totalServices = peripheral.services?.count ?? 0
        diagnostics.recordServicesDiscovered(services: totalServices, characteristics: totalChars)
        
        // Read model number if available
        if let modelChar = discoveredCharacteristics[KTMCharacteristics.modelNumberString] {
            peripheral.readValue(for: modelChar)
        }
        
        // Setup notifications once we have the auth characteristic
        if discoveredCharacteristics[KTMCharacteristics.authenticationRequest] != nil {
            setupNotifications(for: peripheral)
        }
    }
    
    func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        guard let data = characteristic.value else { return }
        
        let uuid = characteristic.uuid
        
        // Handle auth challenges inline for keepalive
        if uuid == KTMCharacteristics.authenticationRequest {
            handleAuthChallenge(data)
            return
        }
        
        // Handle model number read
        if uuid == KTMCharacteristics.modelNumberString {
            let model = String(data: data, encoding: .utf8)
            DispatchQueue.main.async {
                self.bikeModel = model
            }
            return
        }
        
        // Forward all other notifications
        receivedData.send((uuid, data))
    }
    
    func peripheral(_ peripheral: CBPeripheral, didWriteValueFor characteristic: CBCharacteristic, error: Error?) {
        if let completion = writeCompletion {
            writeCompletion = nil
            completion.resume(returning: error == nil)
        }
        
        if let error = error {
            logger.error("Write error for \(characteristic.uuid): \(error.localizedDescription)")
            diagnostics.recordWriteError()
        }
    }
    
    func peripheral(_ peripheral: CBPeripheral, didUpdateNotificationStateFor characteristic: CBCharacteristic, error: Error?) {
        if let error = error {
            logger.error("Notification subscription error for \(characteristic.uuid): \(error.localizedDescription)")
        } else {
            logger.info("Notification \(characteristic.isNotifying ? "enabled" : "disabled") for \(characteristic.uuid)")
        }
    }
}
