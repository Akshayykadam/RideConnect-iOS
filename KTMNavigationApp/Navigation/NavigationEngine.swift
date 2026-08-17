import Foundation
import Combine
import CoreLocation
import os.log

/// Central navigation orchestrator.
///
/// Receives normalized NavigationUpdates from providers and drives
/// the KTMProtocolEncoder to write navigation data to the TFT via BLEConnectionManager.
///
/// Navigation State Machine:
///   Idle → Started → Navigating → Rerouting → Arrived
final class NavigationEngine: ObservableObject, @unchecked Sendable {
    static let shared = NavigationEngine()
    
    enum NavState: String {
        case idle = "IDLE"
        case started = "STARTED"
        case navigating = "NAVIGATING"
        case rerouting = "REROUTING"
        case arrived = "ARRIVED"
    }
    
    private static let minUpdateIntervalMs = 400
    
    @Published var navState: NavState = .idle
    @Published var currentUpdate: NavigationUpdate?
    @Published var activePolylineCoordinates: [CLLocationCoordinate2D] = []
    @Published var activeDestinationCoordinate: CLLocationCoordinate2D?
    @Published var activeDestinationTitle: String?
    
    private var activeProvider: NavigationProvider?
    private var handshakeSent = false
    private var lastWriteTimeMs: Int64 = 0
    private var pendingUpdateOnReconnect: NavigationUpdate?
    
    private var lastSentTurnIcon: TurnIcon?
    private var lastSentTurnDistanceStr: String?
    private var lastSentTurnInfo: String?
    private var lastSentTurnExtraInfo: String?
    private var lastSentEta: Int?
    private var lastSentRemainingDistanceStr: String?
    
    private let bleConnectionManager = BLEConnectionManager.shared
    private let authProvider = AESChallengeAuth.shared
    
    private var cancellables = Set<AnyCancellable>()
    private var providerCancellable: AnyCancellable?
    private var polylineCancellable: AnyCancellable?
    private var trailingUpdateTimer: Timer?
    
    private let logger = Logger(subsystem: "com.ktmnav.ios", category: "NavigationEngine")
    
    // Serial dispatch queue for writing/processing to prevent concurrent writes
    private let writeQueue = DispatchQueue(label: "com.ktmnav.ios.navengine.write", qos: .userInitiated)
    
    private init() {
        // Run diagnostic suite on engine startup
        NavigationTestSuite.runSelfTests()
        
        // Listen for BLE reconnect events
        bleConnectionManager.reconnectEvents
            .receive(on: writeQueue)
            .sink { [weak self] in
                self?.logger.info("[NAV-ENGINE] BLE reconnected — will re-handshake on next update")
                self?.handshakeSent = false
                self?.lastWriteTimeMs = 0
                
                if let pending = self?.pendingUpdateOnReconnect {
                    self?.pendingUpdateOnReconnect = nil
                    self?.logger.info("[NAV-ENGINE] Replaying last navigation update after reconnect")
                    self?.processUpdate(pending)
                } else if let current = self?.currentUpdate {
                    self?.logger.info("[NAV-ENGINE] Replaying current navigation update after reconnect")
                    self?.processUpdate(current)
                }
            }
            .store(in: &cancellables)
        
        // Listen for BLE state changes to handle disconnects
        bleConnectionManager.$connectionState
            .receive(on: writeQueue)
            .sink { [weak self] state in
                if !state.isConnected {
                    self?.logger.info("[NAV-ENGINE] BLE disconnected — pausing nav writes")
                    self?.handshakeSent = false
                    if let current = self?.currentUpdate {
                        self?.pendingUpdateOnReconnect = current
                    }
                }
            }
            .store(in: &cancellables)
    }
    
    private var heartbeatTimer: Timer?
    
    func startNavigation(provider: NavigationProvider) {
        logger.info("Starting navigation with \(provider.name)")
        KTMLogCollector.shared.add("[NAV-ENGINE] Starting navigation with \(provider.name)")
        activeProvider = provider
        navState = .started
        handshakeSent = false
        
        if let mapKit = provider as? MapKitProvider {
            DispatchQueue.main.async {
                self.activeDestinationCoordinate = mapKit.destinationCoordinate
                self.activeDestinationTitle = mapKit.destinationTitle
                self.polylineCancellable?.cancel()
                self.polylineCancellable = mapKit.$remainingPolylineCoordinates
                    .receive(on: RunLoop.main)
                    .sink { [weak self] coords in
                        self?.activePolylineCoordinates = coords
                    }
            }
        }
        
        // Automatically start recording ride telemetry if not already recording
        Task { @MainActor in
            DeviceSensorProvider.shared.enableHighAccuracyBackgroundTracking(true)
            if !RideRecorder.shared.isRecording {
                let activeMac = self.bleConnectionManager.connectionState.isConnected ? self.bleConnectionManager.bikeModel : nil
                _ = RideRecorder.shared.startRecording(deviceMac: activeMac)
            }
        }
        
        providerCancellable?.cancel()
        heartbeatTimer?.invalidate()
        heartbeatTimer = nil
        
        Task {
            providerCancellable = provider.navigationUpdates
                .receive(on: writeQueue)
                .sink { [weak self] update in
                    KTMLogCollector.shared.add("[NAV-ENGINE] 📡 TFT Push: \(update.turnInstruction) (\(update.distanceToTurnMeters)m) ETA: \(update.etaMinutes)m")
                    self?.processUpdate(update)
                }
            
            await provider.start()
            await MainActor.run {
                self.navState = .navigating
            }
            
            // Start a 2-second heartbeat timer on MainActor to continuously refresh the TFT display
            await MainActor.run {
                self.heartbeatTimer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { [weak self] _ in
                    guard let self = self else { return }
                    self.writeQueue.async {
                        if let current = self.currentUpdate, self.bleConnectionManager.connectionState.canWrite {
                            self.writeTurnData(current)
                        }
                    }
                }
            }
        }
    }
    
    func stopNavigation() {
        logger.info("Stopping navigation")
        KTMLogCollector.shared.add("[NAV-ENGINE] Stopping motorcycle navigation")
        providerCancellable?.cancel()
        providerCancellable = nil
        
        // Automatically stop and save ride recording if active
        Task { @MainActor in
            if RideRecorder.shared.isRecording {
                _ = RideRecorder.shared.stopRecording()
            }
        }
        
        DispatchQueue.main.async {
            self.heartbeatTimer?.invalidate()
            self.heartbeatTimer = nil
        }
        
        let provider = activeProvider
        activeProvider = nil
        
        Task {
            if let p = provider {
                await p.stop()
            }
            
            await MainActor.run {
                self.navState = .idle
                self.currentUpdate = nil
                self.handshakeSent = false
                self.pendingUpdateOnReconnect = nil
                self.trailingUpdateTimer?.invalidate()
                self.trailingUpdateTimer = nil
                self.lastWriteTimeMs = 0
                
                NavigationNotificationManager.shared.dismiss()
                
                // Release high accuracy background location to clear Dynamic Island indicator if not recording ride
                if !RideRecorder.shared.isRecording {
                    DeviceSensorProvider.shared.enableHighAccuracyBackgroundTracking(false)
                }
                
                // Send clear/hidden state to all TFT characteristics to turn off TFT nav card
                if self.bleConnectionManager.connectionState.canWrite {
                    self.writeQueue.async {
                        self.clearTftDisplay()
                    }
                }
            }
        }
    }
    
    private func resetLastSentCache() {
        lastSentTurnIcon = nil
        lastSentTurnDistanceStr = nil
        lastSentTurnInfo = nil
        lastSentTurnExtraInfo = nil
        lastSentEta = nil
        lastSentRemainingDistanceStr = nil
    }
    
    private func clearTftDisplay() {
        resetLastSentCache()
        logger.info("[NAV-ENGINE] Clearing TFT display characteristics and terminating TBT session")
        KTMLogCollector.shared.add("[NAV-ENGINE] 🛑 Terminating TBT session (070C:200) & clearing TFT display")
        
        // 1. Send TBT session termination response to 070C (unencrypted 200 SUCCESS)
        sendTbtFinished()
        
        // 2. Set NavigationState to Idle (0703)
        writeNavigationState(.idle())
        
        // 3. Stagger hidden/clear payload writes (0x01) to 0704-0709 to ensure CoreBluetooth delivery
        writeQueue.asyncAfter(deadline: .now() + 0.02) { [weak self] in
            self?.writeTurnIcon(.none)
            self?.writeTurnDistance(-1)
            self?.writeQueue.asyncAfter(deadline: .now() + 0.02) { [weak self] in
                self?.writeTurnInfo("")
                self?.writeTurnExtraInfo("")
                self?.writeQueue.asyncAfter(deadline: .now() + 0.02) { [weak self] in
                    self?.writeEta(-1)
                    self?.writeRemainingDistance(-1)
                    
                    // 4. Double-flush clean frame after 200ms to guarantee hardware exit
                    self?.writeQueue.asyncAfter(deadline: .now() + 0.20) { [weak self] in
                        self?.sendTbtFinished()
                        self?.writeNavigationState(.idle())
                        self?.writeTurnIcon(.none)
                    }
                }
            }
        }
    }
    
    /// Entry point for external or automatic updates (like simulators)
    func onNotificationUpdate(_ update: NavigationUpdate) {
        writeQueue.async { [weak self] in
            guard let self = self else { return }
            
            if self.navState == .idle {
                self.logger.info("[NAV-ENGINE] Auto-starting navigation from update")
                DispatchQueue.main.async {
                    self.navState = .navigating
                    DeviceSensorProvider.shared.enableHighAccuracyBackgroundTracking(true)
                    if !RideRecorder.shared.isRecording {
                        let activeMac = self.bleConnectionManager.connectionState.isConnected ? self.bleConnectionManager.bikeModel : nil
                        _ = RideRecorder.shared.startRecording(deviceMac: activeMac)
                    }
                }
            }
            
            DispatchQueue.main.async {
                self.currentUpdate = update
                NavigationNotificationManager.shared.showOrUpdate(update: update)
            }
            
            if !self.bleConnectionManager.connectionState.canWrite {
                self.pendingUpdateOnReconnect = update
                return
            }
            
            let now = Int64(Date().timeIntervalSince1970 * 1000)
            let elapsed = now - self.lastWriteTimeMs
            
            // Cancel any pending trailing update
            DispatchQueue.main.async {
                self.trailingUpdateTimer?.invalidate()
                self.trailingUpdateTimer = nil
            }
            
            if elapsed >= Self.minUpdateIntervalMs {
                self.lastWriteTimeMs = now
                self.processUpdate(update)
            } else {
                let remaining = Double(Self.minUpdateIntervalMs - Int(elapsed)) / 1000.0
                DispatchQueue.main.async {
                    self.trailingUpdateTimer = Timer.scheduledTimer(withTimeInterval: remaining, repeats: false) { [weak self] _ in
                        self?.writeQueue.async {
                            self?.lastWriteTimeMs = Int64(Date().timeIntervalSince1970 * 1000)
                            if let freshest = self?.currentUpdate {
                                self?.processUpdate(freshest)
                            }
                        }
                    }
                }
            }
        }
    }
    
    private func processUpdate(_ update: NavigationUpdate) {
        DispatchQueue.main.async {
            self.currentUpdate = update
            NavigationNotificationManager.shared.showOrUpdate(update: update)
        }
        
        // Fast path: Don't write if BLE is not ready
        guard bleConnectionManager.connectionState.canWrite else {
            let state = bleConnectionManager.connectionState.displayName
            logger.info("[NAV-ENGINE] BLE not ready (state: \(state)) — storing update for later")
            KTMLogCollector.shared.add("[NAV-ENGINE] ⏸️ BLE state: \(state) — nav writes paused (waiting for auth)")
            pendingUpdateOnReconnect = update
            return
        }
        
        pendingUpdateOnReconnect = nil
        
        // Handshake
        if !handshakeSent {
            handshakeSent = true
            logger.info("[NAV-ENGINE] Enforcing TFT handshake sequence (070C ACCEPTED -> 0703 ROUTE_STARTED -> 0703 NAVIGATING)")
            KTMLogCollector.shared.add("[NAV-ENGINE] 🤝 Starting TFT handshake (070C→0703:1→0703:2)")
            
            // Step 1: Send TBT handshake (070C) — tell TFT we're ready to provide navigation (best-effort)
            sendTbtAccepted()
            
            // Step 2 & 3: Scheduled non-blocking state transitions
            writeQueue.asyncAfter(deadline: .now() + 0.1) { [weak self] in
                self?.writeNavigationState(.routeStarted())
                self?.writeQueue.asyncAfter(deadline: .now() + 0.1) { [weak self] in
                    self?.writeNavigationState(.navigating())
                    self?.logger.info("[NAV-ENGINE] TFT handshake complete — now sending nav data")
                    KTMLogCollector.shared.add("[NAV-ENGINE] ✅ TFT handshake complete — streaming nav data to TFT")
                }
            }
        }
        
        if update.turnIcon == .end {
            DispatchQueue.main.async {
                self.navState = .arrived
                NavigationNotificationManager.shared.showOrUpdate(update: update)
                if RideRecorder.shared.isRecording {
                    _ = RideRecorder.shared.stopRecording()
                }
                DeviceSensorProvider.shared.enableHighAccuracyBackgroundTracking(false)
            }
            
            // Automatically clear TFT screen after 6 seconds of arrival
            writeQueue.asyncAfter(deadline: .now() + 6.0) { [weak self] in
                guard let self = self, self.navState == .arrived || self.navState == .idle else { return }
                self.clearTftDisplay()
            }
        }
        
        writeTurnData(update)
    }
    
    private func writeTurnData(_ update: NavigationUpdate) {
        if update.turnIcon != lastSentTurnIcon {
            writeTurnIcon(update.turnIcon)
            lastSentTurnIcon = update.turnIcon
        }
        
        let turnDistStr = DistanceQuantizer.formatTurnDistanceForTft(update.distanceToTurnMeters)
        if turnDistStr != lastSentTurnDistanceStr {
            writeTurnDistance(update.distanceToTurnMeters)
            lastSentTurnDistanceStr = turnDistStr
        }
        
        if update.turnInstruction != lastSentTurnInfo {
            writeTurnInfo(update.turnInstruction)
            lastSentTurnInfo = update.turnInstruction
        }
        
        if update.turnExtraInfo != lastSentTurnExtraInfo {
            writeTurnExtraInfo(update.turnExtraInfo)
            lastSentTurnExtraInfo = update.turnExtraInfo
        }
        
        if update.etaMinutes != lastSentEta {
            writeEta(update.etaMinutes)
            lastSentEta = update.etaMinutes
        }
        
        let remDistStr = DistanceQuantizer.formatRemainingDistanceForTft(update.remainingDistanceMeters)
        if remDistStr != lastSentRemainingDistanceStr {
            writeRemainingDistance(update.remainingDistanceMeters)
            lastSentRemainingDistanceStr = remDistStr
        }
    }
    
    func flashTurnExtraInfo(_ info: String) {
        writeQueue.async { [weak self] in
            guard let self = self else { return }
            if self.bleConnectionManager.connectionState.canWrite {
                self.writeTurnExtraInfo(info)
            }
        }
    }
    
    func pushSimulatedUpdate(_ update: NavigationUpdate) {
        writeQueue.async { [weak self] in
            guard let self = self else { return }
            DispatchQueue.main.async {
                self.navState = .navigating
            }
            self.processUpdate(update)
        }
    }
    
    // MARK: - BLE Writes (Thread-Safe on writeQueue)
    //
    // Write types must match Android exactly:
    //   070C (TBT Response)   → Write Request (.withResponse) — UNENCRYPTED
    //   0703 (NavState)       → Write Request (.withResponse) — encrypted
    //   0704-0709 (nav data)  → Write Command (.withoutResponse) — encrypted
    
    private func writeNavigationState(_ state: NavigationStateData) {
        let raw = KTMProtocolEncoder.encodeNavigationState(state)
        let encrypted = authProvider.encryptPayload(raw)
        bleConnectionManager.writeCharacteristicWithResponse(
            serviceUUID: KTMCharacteristics.mainService,
            characteristicUUID: KTMCharacteristics.navigationState,
            data: encrypted
        )
    }
    
    private func sendTbtAccepted() {
        // TBT_NAVIGATION_RESPONSE is sent UNENCRYPTED per protocol analysis
        let raw = KTMProtocolEncoder.encodeTbtResponse(KTMCharacteristics.TbtResponse.accepted)
        bleConnectionManager.writeCharacteristicWithResponse(
            serviceUUID: KTMCharacteristics.mainService,
            characteristicUUID: KTMCharacteristics.tbtNavigationResponse,
            data: raw
        )
    }
    
    private func sendTbtFinished() {
        // Send TBT_NAVIGATION_RESPONSE success/finish code (200) UNENCRYPTED to terminate TBT session on characteristic 070C
        let raw = KTMProtocolEncoder.encodeTbtResponse(KTMCharacteristics.TbtResponse.success)
        bleConnectionManager.writeCharacteristicWithResponse(
            serviceUUID: KTMCharacteristics.mainService,
            characteristicUUID: KTMCharacteristics.tbtNavigationResponse,
            data: raw
        )
    }
    
    private func writeTurnIcon(_ icon: TurnIcon) {
        let raw = KTMProtocolEncoder.encodeTurnIcon(icon)
        let encrypted = authProvider.encryptPayload(raw)
        bleConnectionManager.writeCharacteristicNoResponse(
            serviceUUID: KTMCharacteristics.mainService,
            characteristicUUID: KTMCharacteristics.turnIcon,
            data: encrypted
        )
    }
    
    private func writeTurnDistance(_ meters: Int) {
        let raw = KTMProtocolEncoder.encodeTurnDistance(meters)
        let encrypted = authProvider.encryptPayload(raw)
        bleConnectionManager.writeCharacteristicNoResponse(
            serviceUUID: KTMCharacteristics.mainService,
            characteristicUUID: KTMCharacteristics.turnDistance,
            data: encrypted
        )
    }
    
    private func writeTurnInfo(_ info: String) {
        let raw = KTMProtocolEncoder.encodeTurnInfo(info)
        let encrypted = authProvider.encryptPayload(raw)
        bleConnectionManager.writeCharacteristicNoResponse(
            serviceUUID: KTMCharacteristics.mainService,
            characteristicUUID: KTMCharacteristics.turnInfo,
            data: encrypted
        )
    }
    
    private func writeTurnExtraInfo(_ info: String) {
        let raw = KTMProtocolEncoder.encodeTurnExtraInfo(info)
        let encrypted = authProvider.encryptPayload(raw)
        bleConnectionManager.writeCharacteristicNoResponse(
            serviceUUID: KTMCharacteristics.mainService,
            characteristicUUID: KTMCharacteristics.turnExtraInfo,
            data: encrypted
        )
    }
    
    private func writeEta(_ minutes: Int) {
        let raw = KTMProtocolEncoder.encodeEta(minutes)
        let encrypted = authProvider.encryptPayload(raw)
        bleConnectionManager.writeCharacteristicNoResponse(
            serviceUUID: KTMCharacteristics.mainService,
            characteristicUUID: KTMCharacteristics.eta,
            data: encrypted
        )
    }
    
    private func writeRemainingDistance(_ meters: Int) {
        let raw = KTMProtocolEncoder.encodeRemainingDistance(meters)
        let encrypted = authProvider.encryptPayload(raw)
        bleConnectionManager.writeCharacteristicNoResponse(
            serviceUUID: KTMCharacteristics.mainService,
            characteristicUUID: KTMCharacteristics.remainingDistance,
            data: encrypted
        )
    }
    
    /// Displays a squad alert message (e.g. SOS, stopped rider, regroup) on the KTM TFT dashboard.
    func displaySquadAlert(line1: String, line2: String) {
        guard bleConnectionManager.connectionState.isConnected else { return }
        
        writeQueue.async { [weak self] in
            guard let self = self else { return }
            self.logger.info("[NAV-ENGINE] Displaying squad alert on TFT: \(line1) - \(line2)")
            
            if self.navState == .idle {
                self.writeTurnInfo(String(line1.prefix(24)))
                self.writeTurnExtraInfo(String(line2.prefix(24)))
                self.writeTurnIcon(.headTo)
                
                // Revert after 8 seconds
                self.writeQueue.asyncAfter(deadline: .now() + 8.0) { [weak self] in
                    guard let self = self, self.navState == .idle, self.bleConnectionManager.connectionState.isConnected else { return }
                    self.writeNavigationState(NavigationState.idle())
                }
            } else {
                // Active navigation: temporarily display on extra info
                self.writeTurnExtraInfo(String(line1.prefix(24)))
            }
        }
    }
}

