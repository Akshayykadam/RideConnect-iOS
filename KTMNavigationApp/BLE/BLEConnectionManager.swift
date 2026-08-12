import Foundation
@preconcurrency import CoreBluetooth
import Combine
import os.log

/// Manages the BLE GATT connection to a KTM TFT device.
///
/// Handles: connection, service discovery, auto-reconnect, characteristic I/O,
/// notification subscriptions, and keepalive authentication.
final class BLEConnectionManager: NSObject, ObservableObject, @unchecked Sendable {
    static let shared = BLEConnectionManager()
    
    private static let maxReconnectAttempts = 15
    private static let reconnectBaseDelayMs: UInt64 = 1000
    private static let restoreIdentifier = "com.ktmnav.ios.central"
    
    @Published var connectionState: ConnectionState = .disconnected
    @Published var bikeModel: String?
    @Published var isTelemetrySupported = false
    @Published var isBluetoothOn = true
    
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
    private var lastLoggedDiscoveredDevices: [String: Date] = [:]
    private var hasBeenAuthenticatedInSession = false
    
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
        guard centralManager.state == .poweredOn else {
            logger.warning("Cannot scan: Bluetooth not powered on")
            DispatchQueue.main.async {
                self.isBluetoothOn = false
                self.connectionState = .bluetoothOff
            }
            return
        }
        connectionState = .scanning
        scanner.startScan(centralManager: centralManager)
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
        hasBeenAuthenticatedInSession = false
        diagnostics.recordConnectionAttempt()
        
        let peripheral = scanResult.peripheral
        connectedPeripheral = peripheral
        peripheral.delegate = self
        
        centralManager.connect(peripheral, options: [
            CBConnectPeripheralOptionNotifyOnConnectionKey: true,
            CBConnectPeripheralOptionNotifyOnDisconnectionKey: true
        ])
        
        UserDefaults.standard.set(peripheral.identifier.uuidString, forKey: "last_connected_ble_uuid")
        logger.info("Connecting to \(scanResult.name) [\(scanResult.id)]")
        KTMLogCollector.shared.add("[BLE] Connecting to \(scanResult.name) [\(scanResult.id)] (RSSI: \(scanResult.rssi) dBm)")
    }
    
    func disconnect() {
        userWantsDisconnect = true
        reconnectTask?.cancel()
        reconnectTask = nil
        
        let wasActiveBikeSession = hasBeenAuthenticatedInSession
        hasBeenAuthenticatedInSession = false
        
        if wasActiveBikeSession, let currentLocation = DeviceSensorProvider.shared.location?.coordinate {
            ParkedLocationManager.shared.updateParkedLocation(coordinate: currentLocation, bikeModel: self.bikeModel)
            logger.info("[PARKED] Saved parked location on manual disconnect from active session")
        }
        
        if let peripheral = connectedPeripheral {
            logger.info("Disconnecting from \(peripheral.name ?? "Unknown")")
            KTMLogCollector.shared.add("[BLE] Disconnecting from \(peripheral.name ?? "KTM TFT")")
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
    
    func resetAutoReconnect() {
        userWantsDisconnect = false
        reconnectAttempts = 0
        wasConnectedBefore = false
        reconnectTask?.cancel()
        reconnectTask = nil
        KTMLogCollector.shared.add("[BLE] Reset auto-reconnect triggers")
    }
    
    /// Write with response (for auth, handshake, state transitions)
    func writeCharacteristic(serviceUUID: CBUUID, characteristicUUID: CBUUID, data: Data) async -> Bool {
        guard let characteristic = discoveredCharacteristics[characteristicUUID],
              let peripheral = connectedPeripheral else {
            logger.error("Cannot write: characteristic \(characteristicUUID) not found")
            return false
        }
        
        let uuidString = characteristicUUID.uuidString
        peripheral.writeValue(data, for: characteristic, type: .withResponse)
        self.diagnostics.recordWrite(bytes: data.count)
        self.logger.debug("Write \(data.count) bytes to \(uuidString)")
        
        return await withCheckedContinuation { continuation in
            self.writeCompletion = continuation
            
            // Timeout after 5 seconds
            DispatchQueue.main.asyncAfter(deadline: .now() + 5.0) { [weak self] in
                guard let self = self else { return }
                if let completion = self.writeCompletion {
                    self.writeCompletion = nil
                    completion.resume(returning: false)
                    self.logger.warning("Write timeout for \(uuidString)")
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
    
    /// Fire-and-forget Write Request (.withResponse) — for handshake writes (070C, 0703).
    /// Unlike the async writeCharacteristic, this doesn't await the callback.
    /// The didWriteValueFor delegate will still fire, but we don't block on it.
    /// This matches Android's writeCharacteristic (WRITE_TYPE_DEFAULT) behavior.
    func writeCharacteristicWithResponse(serviceUUID: CBUUID, characteristicUUID: CBUUID, data: Data) {
        guard let characteristic = discoveredCharacteristics[characteristicUUID],
              let peripheral = connectedPeripheral else {
            logger.error("Cannot write (with response): characteristic \(characteristicUUID) not found")
            KTMLogCollector.shared.add("[BLE] ❌ Write failed: characteristic \(characteristicUUID.uuidString) not found")
            return
        }
        
        peripheral.writeValue(data, for: characteristic, type: .withResponse)
        diagnostics.recordWrite(bytes: data.count)
    }
    
    /// Smart write: auto-detects the correct write type from the characteristic's GATT properties.
    /// Prefers .writeWithoutResponse for data writes (0704-0709).
    func writeCharacteristicSmart(serviceUUID: CBUUID, characteristicUUID: CBUUID, data: Data) {
        guard let characteristic = discoveredCharacteristics[characteristicUUID],
              let peripheral = connectedPeripheral else {
            logger.error("Cannot write (smart): characteristic \(characteristicUUID) not found")
            return
        }
        
        let writeType: CBCharacteristicWriteType
        if characteristic.properties.contains(.writeWithoutResponse) {
            writeType = .withoutResponse
        } else if characteristic.properties.contains(.write) {
            writeType = .withResponse
        } else {
            writeType = .withResponse
            logger.warning("Characteristic \(characteristicUUID) has no standard write property, attempting .withResponse")
        }
        
        peripheral.writeValue(data, for: characteristic, type: writeType)
        diagnostics.recordWrite(bytes: data.count)
    }
    
    // MARK: - Private Helpers
    
    private var subscribedCharacteristics = Set<CBUUID>()
    
    private func setupNotifications(for peripheral: CBPeripheral) {
        // Subscribe to authentication challenges (0701 - Indication)
        if let authChar = discoveredCharacteristics[KTMCharacteristics.authenticationRequest],
           !subscribedCharacteristics.contains(authChar.uuid) {
            subscribedCharacteristics.insert(authChar.uuid)
            peripheral.setNotifyValue(true, for: authChar)
            logger.info("Subscribed to AUTH_REQUEST (0701)")
            KTMLogCollector.shared.add("[BLE] ✅ Subscribed to AUTH_REQUEST (0701) — waiting for auth challenge")
        }
        
        // Subscribe to TBT navigation requests (070B - Indication)
        if let tbtChar = discoveredCharacteristics[KTMCharacteristics.tbtNavigationRequest],
           !subscribedCharacteristics.contains(tbtChar.uuid) {
            subscribedCharacteristics.insert(tbtChar.uuid)
            peripheral.setNotifyValue(true, for: tbtChar)
            logger.info("Subscribed to TBT_NAV_REQUEST (070B)")
            KTMLogCollector.shared.add("[BLE] ✅ Subscribed to TBT_NAV_REQUEST (070B)")
        }
        
        // Subscribe to PRPC telemetry notifications
        if let prpcNotif = discoveredCharacteristics[KTMCharacteristics.prpcNotification],
           !subscribedCharacteristics.contains(prpcNotif.uuid) {
            subscribedCharacteristics.insert(prpcNotif.uuid)
            peripheral.setNotifyValue(true, for: prpcNotif)
            logger.info("Subscribed to PRPC_NOTIFICATION")
        }
        if let prpcResp = discoveredCharacteristics[KTMCharacteristics.prpcResponse],
           !subscribedCharacteristics.contains(prpcResp.uuid) {
            subscribedCharacteristics.insert(prpcResp.uuid)
            peripheral.setNotifyValue(true, for: prpcResp)
            logger.info("Subscribed to PRPC_RESPONSE")
        }
    }
    
    /// Manually trigger a Bluetooth connection retry to the bike.
    /// Resets auto-reconnect counters, checks system-paired devices, or starts scanning.
    func retryConnection() {
        userWantsDisconnect = false
        reconnectAttempts = 0
        reconnectTask?.cancel()
        reconnectTask = nil
        
        logger.info("Manual retry connection requested by user")
        KTMLogCollector.shared.add("[BLE] 🔄 Manual connection retry requested")
        
        guard centralManager.state == .poweredOn else {
            logger.warning("Cannot retry connection: Bluetooth is not powered on")
            KTMLogCollector.shared.add("[BLE] ⚠️ Bluetooth powered OFF — turn on Bluetooth in iOS Settings")
            connectionState = .error(message: "Bluetooth is powered off")
            return
        }
        
        // 1. Try reconnecting to known paired peripheral UUID
        if let uuidStr = UserDefaults.standard.string(forKey: "last_connected_ble_uuid"),
           let uuid = UUID(uuidString: uuidStr) {
            let peripherals = centralManager.retrievePeripherals(withIdentifiers: [uuid])
            if let p = peripherals.first {
                KTMLogCollector.shared.add("[BLE] 🔄 Retrying connection to paired KTM: \(p.name ?? uuidStr)")
                connectedPeripheral = p
                p.delegate = self
                DispatchQueue.main.async { self.connectionState = .connecting }
                centralManager.connect(p, options: [
                    CBConnectPeripheralOptionNotifyOnConnectionKey: true,
                    CBConnectPeripheralOptionNotifyOnDisconnectionKey: true
                ])
                return
            }
        }
        
        // 2. Try system-connected peripherals with navigation service
        let connected = centralManager.retrieveConnectedPeripherals(withServices: [KTMCharacteristics.mainService])
        if let p = connected.first {
            KTMLogCollector.shared.add("[BLE] 🔄 Retrying connection to system-paired KTM: \(p.name ?? "KTM TFT")")
            connectedPeripheral = p
            p.delegate = self
            DispatchQueue.main.async { self.connectionState = .connecting }
            centralManager.connect(p, options: [
                CBConnectPeripheralOptionNotifyOnConnectionKey: true,
                CBConnectPeripheralOptionNotifyOnDisconnectionKey: true
            ])
            return
        }
        
        // 3. Fallback: Start background scan for KTM TFT devices
        KTMLogCollector.shared.add("[BLE] 🔍 Scanning for nearby KTM TFT motorcycles...")
        startScan()
    }

    private func attemptReconnect() {
        guard !userWantsDisconnect else { return }
        
        // If reached max immediate attempts, reset and pause for 5 seconds before retrying
        if reconnectAttempts >= Self.maxReconnectAttempts {
            reconnectAttempts = 0
            KTMLogCollector.shared.add("[BLE] 🔄 Max retries reached — waiting 5s before background auto-scan")
            reconnectTask = Task {
                try? await Task.sleep(nanoseconds: 5_000_000_000)
                guard !Task.isCancelled else { return }
                await MainActor.run {
                    self.retryConnection()
                }
            }
            return
        }
        
        reconnectAttempts += 1
        diagnostics.recordReconnect()
        let delay = Self.reconnectBaseDelayMs * UInt64(min(reconnectAttempts, 5))
        
        logger.info("Reconnecting attempt \(self.reconnectAttempts)/\(Self.maxReconnectAttempts) in \(delay)ms")
        
        reconnectTask = Task {
            try? await Task.sleep(nanoseconds: delay * 1_000_000)
            guard !Task.isCancelled else { return }
            
            await MainActor.run {
                if let peripheral = self.connectedPeripheral {
                    self.connectionState = .connecting
                    self.centralManager.connect(peripheral, options: nil)
                } else {
                    self.retryConnection()
                }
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
        
        KTMLogCollector.shared.add("[BLE] 🔐 Auth challenge received (\(data.count) bytes)")
        
        Task {
            do {
                let response = try await authProvider.processChallenge(data)
                
                guard let authReplyChar = discoveredCharacteristics[KTMCharacteristics.authenticationReply],
                      let peripheral = connectedPeripheral else {
                    KTMLogCollector.shared.add("[BLE] ❌ Auth reply characteristic (0702) not found!")
                    return
                }
                
                peripheral.writeValue(response, for: authReplyChar, type: .withResponse)
                diagnostics.recordWrite(bytes: response.count)
                KTMLogCollector.shared.add("[BLE] 🔐 Auth response sent (\(response.count) bytes)")
                
                if authProvider.isAuthenticated {
                    self.hasBeenAuthenticatedInSession = true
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
                            KTMLogCollector.shared.add("[BLE] ✅ AUTHENTICATED & READY — Navigation writes enabled")
                        }
                    }
                } else {
                    KTMLogCollector.shared.add("[BLE] 🔐 Auth round processed, not yet fully authenticated — waiting for next challenge")
                }
            } catch {
                logger.error("Auth challenge processing failed: \(error.localizedDescription)")
                KTMLogCollector.shared.add("[BLE] ❌ Auth failed: \(error.localizedDescription)")
            }
        }
    }
}

// MARK: - CBCentralManagerDelegate

extension BLEConnectionManager: CBCentralManagerDelegate {
    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        logger.info("Bluetooth state: \(central.state.rawValue)")
        KTMLogCollector.shared.add("[BLE] Bluetooth State: \(central.state == .poweredOn ? "Powered ON" : "State \(central.state.rawValue)")")
        let isOn = (central.state == .poweredOn)
        DispatchQueue.main.async {
            self.isBluetoothOn = isOn
            if central.state == .poweredOff {
                self.connectionState = .bluetoothOff
            }
        }
        
        if central.state == .poweredOn {
            // Auto-reconnect to known KTM peripheral
            if let uuidStr = UserDefaults.standard.string(forKey: "last_connected_ble_uuid"),
               let uuid = UUID(uuidString: uuidStr) {
                let peripherals = central.retrievePeripherals(withIdentifiers: [uuid])
                if let p = peripherals.first {
                    logger.info("Auto-connecting to previously paired KTM: \(p.name ?? uuidStr)")
                    KTMLogCollector.shared.add("[BLE] Auto-connecting to paired KTM: \(p.name ?? uuidStr)")
                    connectedPeripheral = p
                    p.delegate = self
                    DispatchQueue.main.async { self.connectionState = .connecting }
                    central.connect(p, options: [
                        CBConnectPeripheralOptionNotifyOnConnectionKey: true,
                        CBConnectPeripheralOptionNotifyOnDisconnectionKey: true
                    ])
                    return
                }
            }
            
            // Check if already connected at iOS system level
            let connected = central.retrieveConnectedPeripherals(withServices: [KTMCharacteristics.mainService])
            if let p = connected.first {
                logger.info("Auto-connecting to system-paired KTM: \(p.name ?? "KTM TFT")")
                KTMLogCollector.shared.add("[BLE] Found system-paired KTM TFT: \(p.name ?? "KTM TFT") — Connecting")
                connectedPeripheral = p
                p.delegate = self
                DispatchQueue.main.async { self.connectionState = .connecting }
                central.connect(p, options: [
                    CBConnectPeripheralOptionNotifyOnConnectionKey: true,
                    CBConnectPeripheralOptionNotifyOnDisconnectionKey: true
                ])
                return
            }
            
            // Otherwise start auto-scanning for nearby KTM motorcycles
            KTMLogCollector.shared.add("[BLE] Scanning for nearby KTM TFT & My Ride motorcycles...")
            startScan()
        } else {
            DispatchQueue.main.async {
                self.connectionState = (central.state == .poweredOff) ? .bluetoothOff : .disconnected
            }
        }
    }
    func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral,
                        advertisementData: [String: Any], rssi RSSI: NSNumber) {
        DispatchQueue.main.async {
            self.scanner.didDiscover(peripheral: peripheral, rssi: RSSI)
            
            let localName = advertisementData[CBAdvertisementDataLocalNameKey] as? String ?? peripheral.name ?? ""
            if !localName.isEmpty {
                let now = Date()
                let lastLogged = self.lastLoggedDiscoveredDevices[peripheral.identifier.uuidString] ?? .distantPast
                if now.timeIntervalSince(lastLogged) > 5.0 {
                    self.lastLoggedDiscoveredDevices[peripheral.identifier.uuidString] = now
                    KTMLogCollector.shared.add("[BLE] Discovered device: \(localName) (RSSI: \(RSSI) dBm)")
                }
            }
            
            // Auto-connect to nearby KTM if not connected
            let autoConnectEnabled = UserDefaults.standard.object(forKey: "ble_auto_reconnect") as? Bool ?? true
            if autoConnectEnabled && (self.connectionState == .disconnected || self.connectionState == .scanning) {
                let name = localName
                let lower = name.lowercased()
                if lower.contains("ktm") || lower.contains("duke") || lower.contains("adventure") || lower.contains("tft") || lower.contains("my ride") || lower.contains("hmi") {
                    self.logger.info("Auto-connecting to discovered KTM peripheral: \(name)")
                    KTMLogCollector.shared.add("[BLE] Auto-connecting to discovered KTM: \(name)")
                    let scanData = BLEScanner.ScanResultData(
                        id: peripheral.identifier.uuidString,
                        peripheral: peripheral,
                        name: name,
                        rssi: RSSI.intValue
                    )
                    self.connect(to: scanData)
                }
            }
        }
    }
    
    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        hasBeenAuthenticatedInSession = false
        logger.info("Connected to \(peripheral.name ?? "Unknown")")
        KTMLogCollector.shared.add("[BLE] Connected to \(peripheral.name ?? "KTM TFT"). Discovering GATT services...")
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
        
        let wasActiveBikeSession = hasBeenAuthenticatedInSession
        hasBeenAuthenticatedInSession = false
        
        authProvider.reset()
        discoveredCharacteristics.removeAll()
        subscribedCharacteristics.removeAll()
        
        DispatchQueue.main.async {
            self.connectionState = .disconnected
            self.isTelemetrySupported = false
            
            if wasActiveBikeSession, let currentLocation = DeviceSensorProvider.shared.location?.coordinate {
                ParkedLocationManager.shared.updateParkedLocation(coordinate: currentLocation, bikeModel: self.bikeModel)
                self.logger.info("[PARKED] Saved parked location after active session disconnect")
            } else {
                self.logger.debug("[PARKED] Disconnect ignored for parked location (was not an active authenticated session)")
            }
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
        guard let services = peripheral.services else {
            KTMLogCollector.shared.add("[BLE] ❌ No GATT services found on peripheral")
            return
        }
        
        let serviceUUIDs = services.map { $0.uuid.uuidString }
        logger.info("Discovered \(services.count) services")
        KTMLogCollector.shared.add("[BLE] Discovered \(services.count) GATT services: \(serviceUUIDs.joined(separator: ", "))")
        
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
                KTMLogCollector.shared.add("[BLE] ✅ Telemetry PRPC service found")
            }
            
            if service.uuid == KTMCharacteristics.mainService {
                KTMLogCollector.shared.add("[BLE] ✅ Navigation service (0700) found")
            }
        }
    }
    
    func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        guard let characteristics = service.characteristics else { return }
        
        for char in characteristics {
            discoveredCharacteristics[char.uuid] = char
        }
        
        let charUUIDs = characteristics.map { $0.uuid.uuidString }
        logger.info("Discovered \(characteristics.count) characteristics for service \(service.uuid)")
        KTMLogCollector.shared.add("[BLE] Service \(service.uuid.uuidString): \(characteristics.count) chars [\(charUUIDs.joined(separator: ", "))]")
        
        let totalChars = discoveredCharacteristics.count
        let totalServices = peripheral.services?.count ?? 0
        diagnostics.recordServicesDiscovered(services: totalServices, characteristics: totalChars)
        
        // Read model number if available
        if let modelChar = discoveredCharacteristics[KTMCharacteristics.modelNumberString] {
            peripheral.readValue(for: modelChar)
        }
        
        // Setup notifications for navigation & telemetry
        setupNotifications(for: peripheral)
        
        // Check if navigation characteristics are discovered
        let hasNavChars = discoveredCharacteristics[KTMCharacteristics.turnIcon] != nil
        let hasAuthChar = discoveredCharacteristics[KTMCharacteristics.authenticationRequest] != nil
        let hasTbtRequest = discoveredCharacteristics[KTMCharacteristics.tbtNavigationRequest] != nil
        
        if hasNavChars || hasTbtRequest {
            KTMLogCollector.shared.add("[BLE] Navigation characteristics discovered (0704: \(hasNavChars), 070B: \(hasTbtRequest), 0701: \(hasAuthChar))")
            
            // Log GATT write properties for key navigation characteristics
            let navCharUUIDs: [(String, CBUUID)] = [
                ("0703", KTMCharacteristics.navigationState),
                ("070C", KTMCharacteristics.tbtNavigationResponse),
                ("0704", KTMCharacteristics.turnIcon),
                ("0705", KTMCharacteristics.turnDistance),
            ]
            for (label, uuid) in navCharUUIDs {
                if let c = discoveredCharacteristics[uuid] {
                    let hasW = c.properties.contains(.write) ? "W" : "-"
                    let hasWNR = c.properties.contains(.writeWithoutResponse) ? "WNR" : "-"
                    KTMLogCollector.shared.add("[BLE] Char \(label): props=[\(hasW),\(hasWNR)]")
                }
            }
            
            if hasAuthChar {
                // Auth characteristic exists — WAIT for auth challenge before marking ready
                KTMLogCollector.shared.add("[BLE] Auth characteristic (0701) present — waiting for auth challenge before enabling navigation writes")
                logger.info("Nav chars found, auth char present — waiting for auth challenge")
            } else {
                // No auth characteristic — this bike doesn't use encryption, mark as ready immediately
                KTMLogCollector.shared.add("[BLE] ⚠️ No auth characteristic — marking ready (unencrypted mode)")
                self.hasBeenAuthenticatedInSession = true
                DispatchQueue.main.async {
                    if self.connectionState != .ready {
                        self.connectionState = .ready
                        self.reconnectAttempts = 0
                        self.wasConnectedBefore = true
                        self.logger.info("✅ KTM TFT READY (no auth) — Navigation active")
                    }
                }
            }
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
