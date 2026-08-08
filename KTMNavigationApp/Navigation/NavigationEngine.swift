import Foundation
import Combine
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
    
    private var activeProvider: NavigationProvider?
    private var handshakeSent = false
    private var lastWriteTimeMs: Int64 = 0
    private var pendingUpdateOnReconnect: NavigationUpdate?
    
    private let bleConnectionManager = BLEConnectionManager.shared
    private let authProvider = AESChallengeAuth.shared
    
    private var cancellables = Set<AnyCancellable>()
    private var providerCancellable: AnyCancellable?
    private var trailingUpdateTimer: Timer?
    
    private let logger = Logger(subsystem: "com.ktmnav.ios", category: "NavigationEngine")
    
    // Serial dispatch queue for writing/processing to prevent concurrent writes
    private let writeQueue = DispatchQueue(label: "com.ktmnav.ios.navengine.write", qos: .userInitiated)
    
    private init() {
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
                
                // Only send idle state if BLE is connected
                if self.bleConnectionManager.connectionState.canWrite {
                    self.writeQueue.async {
                        self.writeNavigationState(.idle())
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
                }
            }
            
            DispatchQueue.main.async {
                self.currentUpdate = update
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
            logger.info("[NAV-ENGINE] Enforcing TFT handshake sequence (070C ACCEPTED -> 0703 ROUTE_STARTED -> 0703 NAVIGATING)")
            KTMLogCollector.shared.add("[NAV-ENGINE] 🤝 Starting TFT handshake (070C→0703:1→0703:2)")
            
            // Step 1: Send TBT handshake (070C) — tell TFT we're ready to provide navigation (best-effort)
            sendTbtAccepted()
            Thread.sleep(forTimeInterval: 0.1)
            
            // Step 2: Transition TFT state machine to ROUTE_STARTED (0703 code 1)
            writeNavigationState(.routeStarted())
            Thread.sleep(forTimeInterval: 0.1)
            
            // Step 3: Transition TFT state machine to NAVIGATING (0703 code 2)
            writeNavigationState(.navigating())
            Thread.sleep(forTimeInterval: 0.1)
            
            handshakeSent = true
            logger.info("[NAV-ENGINE] TFT handshake complete — now sending nav data")
            KTMLogCollector.shared.add("[NAV-ENGINE] ✅ TFT handshake complete — streaming nav data to TFT")
        }
        
        if update.turnIcon == .end {
            DispatchQueue.main.async {
                self.navState = .arrived
            }
        }
        
        writeTurnData(update)
    }
    
    private func writeTurnData(_ update: NavigationUpdate) {
        writeTurnIcon(update.turnIcon)
        writeTurnDistance(update.distanceToTurnMeters)
        writeTurnInfo(update.turnInstruction)
        writeTurnExtraInfo(update.turnExtraInfo)
        writeEta(update.etaMinutes)
        writeRemainingDistance(update.remainingDistanceMeters)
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
}
