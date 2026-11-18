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
    
    private static let minUpdateIntervalMs = 800
    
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
            DeviceSensorProvider.shared.refreshTrackingState()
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
                    self?.enqueueNavigationUpdate(update)
                }
            
            await provider.start()
            await MainActor.run {
                if provider.isActive {
                    self.navState = .navigating
                } else {
                    self.logger.error("[NAV-ENGINE] Provider failed to activate (no route available). Resetting navState to idle.")
                    self.stopNavigation()
                }
            }
            
            // Start a 5-second heartbeat timer on MainActor to keep the TFT display alive during long stops
            await MainActor.run {
                self.heartbeatTimer = Timer.scheduledTimer(withTimeInterval: 5.0, repeats: true) { [weak self] _ in
                    guard let self = self else { return }
                    self.writeQueue.async {
                        let now = Int64(Date().timeIntervalSince1970 * 1000)
                        if now - self.lastWriteTimeMs >= 5000,
                           let current = self.currentUpdate,
                           self.bleConnectionManager.connectionState.canWrite {
                            self.lastSentTurnDistanceStr = nil
                            self.lastSentTurnIcon = nil
                            self.writeTurnData(current)
                            self.lastWriteTimeMs = now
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
        
        DispatchQueue.main.async {
            self.heartbeatTimer?.invalidate()
            self.heartbeatTimer = nil
            self.trailingUpdateTimer?.invalidate()
            self.trailingUpdateTimer = nil
            self.navState = .idle
            self.currentUpdate = nil
            self.handshakeSent = false
            self.pendingUpdateOnReconnect = nil
            self.lastWriteTimeMs = 0
            
            NavigationNotificationManager.shared.dismiss()
            DeviceSensorProvider.shared.refreshTrackingState()
        }
        
        // Immediately clear TFT display without waiting for provider.stop()
        writeQueue.async { [weak self] in
            guard let self = self else { return }
            if self.bleConnectionManager.connectionState.canWrite {
                self.clearTftDisplay()
            }
        }
        
        // Stop provider and ride recorder asynchronously
        let provider = activeProvider
        activeProvider = nil
        
        Task {
            if let p = provider {
                await p.stop()
            }
        }
        
        Task { @MainActor in
            if RideRecorder.shared.isRecording {
                _ = RideRecorder.shared.stopRecording()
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
    
    func clearTftDisplay() {
        resetLastSentCache()
        logger.info("[NAV-ENGINE] Clearing TFT display characteristics and terminating TBT session")
        KTMLogCollector.shared.add("[NAV-ENGINE] 🛑 Terminating TBT session (070C:200) & clearing TFT display")
        
        // 1. Send TBT session termination response to 070C (unencrypted 200 SUCCESS)
        sendTbtFinished()
        
        // 2. Set NavigationState to Idle (0703) [0x00, 0x30]
        writeNavigationState(.idle())
        
        // 3. Immediately hide all data characteristics (0704-0709) with 0x01 HIDDEN payload
        writeTurnIcon(.none)
        writeTurnDistance(-1)
        writeTurnInfo("")
        writeTurnExtraInfo("")
        writeEta(-1)
        writeRemainingDistance(-1)
        
        // 4. Double-flush clean frame after 120ms to guarantee hardware exit
        writeQueue.asyncAfter(deadline: .now() + 0.12) { [weak self] in
            guard let self = self, self.navState == .idle else { return }
            self.sendTbtFinished()
            self.writeNavigationState(.idle())
            self.writeTurnIcon(.none)
            self.writeTurnDistance(-1)
            self.writeTurnInfo("")
            self.writeTurnExtraInfo("")
            self.writeEta(-1)
            self.writeRemainingDistance(-1)
        }
    }
    
    /// Synchronously clears the TFT display immediately when app is closing or terminating
    func stopNavigationSync() {
        logger.info("[NAV-ENGINE] stopNavigationSync — immediate hardware clear")
        providerCancellable?.cancel()
        providerCancellable = nil
        heartbeatTimer?.invalidate()
        heartbeatTimer = nil
        trailingUpdateTimer?.invalidate()
        trailingUpdateTimer = nil
        navState = .idle
        currentUpdate = nil
        handshakeSent = false
        pendingUpdateOnReconnect = nil
        resetLastSentCache()
        
        if bleConnectionManager.connectionState.isConnected {
            sendTbtFinished()
            writeNavigationState(.idle())
            writeTurnIcon(.none)
            writeTurnDistance(-1)
            writeTurnInfo("")
            writeTurnExtraInfo("")
            writeEta(-1)
            writeRemainingDistance(-1)
        }
    }
    
    /// Entry point for external or automatic updates (like notification parsers)
    func onNotificationUpdate(_ update: NavigationUpdate) {
        // If an in-app navigation session is active (e.g. MapKitProvider),
        // do not let external notification updates override the rich in-app turn-by-turn routing!
        if activeProvider != nil {
            logger.info("[NAV-ENGINE] Ignored external notification update because an in-app navigation session is active.")
            return
        }
        enqueueNavigationUpdate(update)
    }
    
    /// Sanitizes turn instructions by removing any repeated distance tokens or bullets
    private func cleanInstructionText(_ text: String) -> String {
        var result = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let pattern = #"^(?:(?:\b(?:in\s+)?\d+(?:[.,]\d+)?\s*(?:m|km|mi|ft|miles|feet)\b)\s*[\s•·\-\–\—\|:]\s*)+"#
        if let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) {
            let range = NSRange(result.startIndex..., in: result)
            result = regex.stringByReplacingMatches(in: result, options: [], range: range, withTemplate: "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }
        result = result.trimmingCharacters(in: CharacterSet(charactersIn: " •·-–—|:"))
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return result.isEmpty ? text : result
    }
    
    /// Unified navigation update gateway enforcing BLE transmission rate-limiting and UI freshness
    func enqueueNavigationUpdate(_ update: NavigationUpdate) {
        writeQueue.async { [weak self] in
            guard let self = self else { return }
            
            let sanitizedInstruction = self.cleanInstructionText(update.turnInstruction)
            let sanitizedUpdate = NavigationUpdate(
                turnIcon: update.turnIcon,
                distanceToTurnMeters: update.distanceToTurnMeters,
                turnInstruction: sanitizedInstruction,
                turnExtraInfo: update.turnExtraInfo,
                etaMinutes: update.etaMinutes,
                remainingDistanceMeters: update.remainingDistanceMeters,
                isActive: update.isActive,
                providerName: update.providerName
            )
            
            if self.navState == .idle {
                self.logger.info("[NAV-ENGINE] Auto-starting navigation from update")
                DispatchQueue.main.async {
                    self.navState = .navigating
                    DeviceSensorProvider.shared.refreshTrackingState()
                    if !RideRecorder.shared.isRecording {
                        let activeMac = self.bleConnectionManager.connectionState.isConnected ? self.bleConnectionManager.bikeModel : nil
                        _ = RideRecorder.shared.startRecording(deviceMac: activeMac)
                    }
                }
            }
            
            // Immediate update for phone UI responsiveness
            DispatchQueue.main.async {
                self.currentUpdate = sanitizedUpdate
                NavigationNotificationManager.shared.showOrUpdate(update: sanitizedUpdate)
            }
            
            if !self.bleConnectionManager.connectionState.canWrite {
                self.pendingUpdateOnReconnect = sanitizedUpdate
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
                self.processUpdate(sanitizedUpdate)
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
                DeviceSensorProvider.shared.refreshTrackingState()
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
        var writesToSend: [() -> Void] = []
        
        if update.turnIcon != lastSentTurnIcon {
            let icon = update.turnIcon
            writesToSend.append { [weak self] in
                self?.writeTurnIcon(icon)
            }
            lastSentTurnIcon = update.turnIcon
        }
        
        let turnDistStr = DistanceQuantizer.formatTurnDistanceForTft(update.distanceToTurnMeters)
        if turnDistStr != lastSentTurnDistanceStr {
            let dist = update.distanceToTurnMeters
            writesToSend.append { [weak self] in
                self?.writeTurnDistance(dist)
            }
            lastSentTurnDistanceStr = turnDistStr
        }
        
        if update.turnInstruction != lastSentTurnInfo {
            let info = update.turnInstruction
            writesToSend.append { [weak self] in
                self?.writeTurnInfo(info)
            }
            lastSentTurnInfo = update.turnInstruction
        }
        
        if update.turnExtraInfo != lastSentTurnExtraInfo {
            let extra = update.turnExtraInfo
            writesToSend.append { [weak self] in
                self?.writeTurnExtraInfo(extra)
            }
            lastSentTurnExtraInfo = update.turnExtraInfo
        }
        
        if update.etaMinutes != lastSentEta {
            let eta = update.etaMinutes
            writesToSend.append { [weak self] in
                self?.writeEta(eta)
            }
            lastSentEta = update.etaMinutes
        }
        
        let remDistStr = DistanceQuantizer.formatRemainingDistanceForTft(update.remainingDistanceMeters)
        if remDistStr != lastSentRemainingDistanceStr {
            let rem = update.remainingDistanceMeters
            writesToSend.append { [weak self] in
                self?.writeRemainingDistance(rem)
            }
            lastSentRemainingDistanceStr = remDistStr
        }
        
        // Stagger consecutive BLE characteristic writes by 25ms to prevent GATT buffer overflow on the KTM CCU
        for (index, op) in writesToSend.enumerated() {
            if index == 0 {
                op()
            } else {
                writeQueue.asyncAfter(deadline: .now() + Double(index) * 0.025) {
                    op()
                }
            }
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
                    self.clearTftDisplay()
                }
            } else {
                // Active navigation: temporarily display on extra info
                self.writeTurnExtraInfo(String(line1.prefix(24)))
            }
        }
    }
}

