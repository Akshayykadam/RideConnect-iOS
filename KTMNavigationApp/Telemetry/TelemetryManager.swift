import Foundation
import Combine
import os.log

/// Manages the Bosch PRPC telemetry streaming session.
/// Monitors BLE connection and handles byte-level subscription/parsing.
final class TelemetryManager: ObservableObject {
    static let shared = TelemetryManager()
    
    struct TelemetryDatapoint: Equatable {
        let id: Int16
        let timestamp: Int64
        let rawBytes: Data
        let intValue: Int?
        let floatValue: Float?
    }
    
    struct TelemetryState: Equatable {
        var rpm: Int = 0
        var voltage: Float = 0.0
        var speed: Float = 0.0
        var gear: Int = -1 // -1 = Unknown, 0 = Neutral, 1-6 = Gears
        var coolantTemp: Float = 0.0
        var odometer: Float = 0.0
        var lastUpdate: Date = Date.distantPast
        var customDatapoints: [Int16: TelemetryDatapoint] = [:]
        var isStreaming: Bool = false
    }
    
    @Published var telemetryState = TelemetryState()
    
    private var transactionId: UInt8 = 0
    private var isSubscribed = false
    private var cancellables = Set<AnyCancellable>()
    private let logger = Logger(subsystem: "com.ktmnav.ios", category: "TelemetryManager")
    
    private let bleConnectionManager = BLEConnectionManager.shared
    private let authProvider = AESChallengeAuth.shared
    
    private init() {
        // Monitor BLE connection state
        bleConnectionManager.$connectionState
            .combineLatest(bleConnectionManager.$isTelemetrySupported)
            .sink { [weak self] state, telemetrySupported in
                guard let self = self else { return }
                if state == .ready && telemetrySupported {
                    self.logger.info("BLE is Ready & Telemetry is supported. Starting session...")
                    self.startTelemetrySession()
                } else {
                    if self.telemetryState.isStreaming {
                        self.logger.info("BLE not ready, stopping telemetry stream status")
                        self.telemetryState.isStreaming = false
                        self.isSubscribed = false
                    }
                }
            }
            .store(in: &cancellables)
        
        // Listen to notifications
        bleConnectionManager.receivedData
            .sink { [weak self] uuid, bytes in
                guard let self = self else { return }
                if uuid == KTMCharacteristics.prpcNotification {
                    self.handleTelemetryNotification(bytes)
                } else if uuid == KTMCharacteristics.prpcResponse {
                    self.handleTelemetryResponse(bytes)
                }
            }
            .store(in: &cancellables)
    }
    
    private func startTelemetrySession() {
        guard !isSubscribed else { return }
        isSubscribed = true
        
        Task {
            do {
                // Wait 1 second to let ready state settle
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                
                logger.info("Registering standard telemetry subscriptions...")
                await subscribeToDatapoint(id: 303, intervalMs: 1000) // RPM
                try? await Task.sleep(nanoseconds: 150_000_000)
                await subscribeToDatapoint(id: 202, intervalMs: 5000) // Voltage
                try? await Task.sleep(nanoseconds: 150_000_000)
                
                logger.info("Starting telemetry stream...")
                let startPayload = KTMProtocolEncoder.encodePrpcStart(transactionId: transactionId)
                transactionId &+= 1
                let encryptedStart = authProvider.encryptPrpcPayload(startPayload)
                
                let result = await bleConnectionManager.writeCharacteristic(
                    serviceUUID: KTMCharacteristics.prpcService,
                    characteristicUUID: KTMCharacteristics.prpcRequest,
                    data: encryptedStart
                )
                
                logger.info("Start telemetry stream result: \(result)")
                
                await MainActor.run {
                    self.telemetryState.isStreaming = true
                }
                logger.info("Telemetry session started successfully")
            } catch {
                logger.error("Failed to start telemetry session: \(error.localizedDescription)")
                isSubscribed = false
            }
        }
    }
    
    func subscribeToDatapoint(id: Int16, intervalMs: Int32) async {
        guard authProvider.isAuthenticated else {
            logger.warning("Cannot subscribe: not authenticated")
            return
        }
        
        let subPayload = KTMProtocolEncoder.encodePrpcSubscribe(
            datapointId: id,
            intervalMs: intervalMs,
            transactionId: transactionId
        )
        transactionId &+= 1
        let encryptedSub = authProvider.encryptPrpcPayload(subPayload)
        
        logger.debug("[TELEMETRY-SUB] Datapoint: \(id) Interval: \(intervalMs)ms")
        
        _ = await bleConnectionManager.writeCharacteristic(
            serviceUUID: KTMCharacteristics.prpcService,
            characteristicUUID: KTMCharacteristics.prpcRequest,
            data: encryptedSub
        )
    }
    
    private func handleTelemetryResponse(_ encryptedBytes: Data) {
        do {
            let decrypted = authProvider.decryptPrpcPayload(encryptedBytes)
            logger.debug("[TELEMETRY-RESP] Decrypted: \(decrypted.count) bytes")
            if decrypted.count >= 4 {
                let opCode = decrypted.readLittleEndianUInt16(at: 0)
                let sessionId = decrypted[2]
                let payloadLength = Int(decrypted[3])
                logger.debug("PRPC Response parsed: opCode=0x\(String(format: "%02x", opCode)), session=\(sessionId), length=\(payloadLength)")
            }
        } catch {
            logger.error("Error decrypting telemetry response: \(error.localizedDescription)")
        }
    }
    
    private func handleTelemetryNotification(_ encryptedBytes: Data) {
        do {
            let decrypted = authProvider.decryptPrpcPayload(encryptedBytes)
            logger.debug("[TELEMETRY-NOTIF] Decrypted: \(decrypted.count) bytes")
            guard decrypted.count >= 4 else { return }
            
            let opCode = decrypted.readLittleEndianUInt16(at: 0)
            let skip1 = decrypted[2]
            let skip2 = decrypted[3]
            logger.debug("[TELEMETRY-NOTIF] opCode=\(opCode), skip bytes=[0x\(String(format: "%02x", skip1)), 0x\(String(format: "%02x", skip2))]")
            
            guard opCode == 7 else {
                logger.warning("[TELEMETRY-NOTIF] Unexpected telemetry opCode: \(opCode)")
                return
            }
            
            var updatedRpm = telemetryState.rpm
            var updatedVoltage = telemetryState.voltage
            var updatedSpeed = telemetryState.speed
            var updatedGear = telemetryState.gear
            var updatedCoolant = telemetryState.coolantTemp
            var updatedOdo = telemetryState.odometer
            var updatedCustoms = telemetryState.customDatapoints
            var dataUpdated = false
            
            var offset = 4
            while offset + 10 <= decrypted.count {
                // Read timestamp (8 bytes)
                let timestamp = decrypted.readLittleEndianInt64(at: offset)
                // Read datapointId (2 bytes)
                let datapointId = decrypted.readLittleEndianInt16(at: offset + 8)
                
                offset += 10
                
                logger.debug("[TELEMETRY-BLOCK] ID: \(datapointId) timestamp: \(timestamp)")
                
                switch datapointId {
                case 201: // Speed (4-byte Float)
                    if offset + 4 <= decrypted.count {
                        let speed = decrypted.readLittleEndianFloat(at: offset)
                        updatedSpeed = speed
                        dataUpdated = true
                        offset += 4
                        logger.debug("[TELEMETRY-VALUE] Speed: \(speed) km/h")
                    } else { break }
                    
                case 202: // Battery Voltage (4-byte Float)
                    if offset + 4 <= decrypted.count {
                        let volt = decrypted.readLittleEndianFloat(at: offset)
                        updatedVoltage = volt
                        dataUpdated = true
                        offset += 4
                        logger.debug("[TELEMETRY-VALUE] Voltage: \(volt) V")
                    } else { break }
                    
                case 203: // Gear Position
                    let remaining = decrypted.count - offset
                    if remaining >= 4 {
                        updatedGear = Int(decrypted.readLittleEndianInt32(at: offset))
                        dataUpdated = true
                        offset += 4
                    } else if remaining >= 2 {
                        updatedGear = Int(decrypted.readLittleEndianInt16(at: offset))
                        dataUpdated = true
                        offset += 2
                    } else if remaining >= 1 {
                        updatedGear = Int(decrypted[offset])
                        dataUpdated = true
                        offset += 1
                    } else { break }
                    logger.debug("[TELEMETRY-VALUE] Gear: \(updatedGear)")
                    
                case 204: // Coolant (4-byte Float)
                    if offset + 4 <= decrypted.count {
                        let temp = decrypted.readLittleEndianFloat(at: offset)
                        updatedCoolant = temp
                        dataUpdated = true
                        offset += 4
                        logger.debug("[TELEMETRY-VALUE] Coolant: \(temp) C")
                    } else { break }
                    
                case 205: // Odometer (4-byte Float or Int)
                    if offset + 4 <= decrypted.count {
                        let floatVal = decrypted.readLittleEndianFloat(at: offset)
                        let intVal = decrypted.readLittleEndianInt32(at: offset)
                        
                        // Fallback logic matching Android
                        if floatVal.isNaN || floatVal < 0.0 || floatVal > 1_000_000.0 {
                            updatedOdo = Float(intVal)
                        } else {
                            updatedOdo = floatVal
                        }
                        dataUpdated = true
                        offset += 4
                        logger.debug("[TELEMETRY-VALUE] Odometer: \(updatedOdo)")
                    } else { break }
                    
                case 303: // Engine RPM (2-byte Short)
                    if offset + 2 <= decrypted.count {
                        let rpm = decrypted.readLittleEndianUInt16(at: offset)
                        updatedRpm = Int(rpm)
                        dataUpdated = true
                        offset += 2
                        logger.debug("[TELEMETRY-VALUE] RPM: \(rpm)")
                    } else { break }
                    
                default: // Unknown/Custom Datapoint
                    if offset + 4 <= decrypted.count {
                        let raw = decrypted.subdata(in: offset..<(offset + 4))
                        let intVal = Int(decrypted.readLittleEndianInt32(at: offset))
                        let floatVal = decrypted.readLittleEndianFloat(at: offset)
                        
                        updatedCustoms[datapointId] = TelemetryDatapoint(
                            id: datapointId,
                            timestamp: timestamp,
                            rawBytes: raw,
                            intValue: intVal,
                            floatValue: floatVal
                        )
                        dataUpdated = true
                        offset += 4
                        logger.debug("[TELEMETRY-VALUE] Custom (\(datapointId)): Int=\(intVal), Float=\(floatVal)")
                    } else {
                        // Consume rest
                        offset = decrypted.count
                        break
                    }
                }
            }
            
            if dataUpdated {
                DispatchQueue.main.async {
                    self.telemetryState = TelemetryState(
                        rpm: updatedRpm,
                        voltage: updatedVoltage,
                        speed: updatedSpeed,
                        gear: updatedGear,
                        coolantTemp: updatedCoolant,
                        odometer: updatedOdo,
                        lastUpdate: Date(),
                        customDatapoints: updatedCustoms,
                        isStreaming: self.telemetryState.isStreaming
                    )
                }
            }
        } catch {
            logger.error("Error handling telemetry notification: \(error.localizedDescription)")
        }
    }
}

// MARK: - Little-Endian Data Extensions

extension Data {
    func readLittleEndianUInt16(at offset: Int) -> UInt16 {
        let value = withUnsafeBytes { $0.load(fromByteOffset: offset, as: UInt16.self) }
        return UInt16(littleEndian: value)
    }
    
    func readLittleEndianInt16(at offset: Int) -> Int16 {
        let value = withUnsafeBytes { $0.load(fromByteOffset: offset, as: Int16.self) }
        return Int16(littleEndian: value)
    }
    
    func readLittleEndianInt32(at offset: Int) -> Int32 {
        let value = withUnsafeBytes { $0.load(fromByteOffset: offset, as: Int32.self) }
        return Int32(littleEndian: value)
    }
    
    func readLittleEndianInt64(at offset: Int) -> Int64 {
        let value = withUnsafeBytes { $0.load(fromByteOffset: offset, as: Int64.self) }
        return Int64(littleEndian: value)
    }
    
    func readLittleEndianFloat(at offset: Int) -> Float {
        let raw = readLittleEndianInt32(at: offset)
        return Float(bitPattern: UInt32(bitPattern: raw))
    }
}
