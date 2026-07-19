import Foundation
@preconcurrency import CoreBluetooth
import os.log

/// Sequential BLE operation queue with retry logic.
/// All GATT operations must be sequential — concurrent writes cause undefined behavior.
/// Uses Swift actor for thread-safe serial execution.
actor BLEQueue {
    static let maxRetries = 3
    static let retryDelayMs: UInt64 = 250
    static let operationTimeoutMs: UInt64 = 5000
    
    private let logger = Logger(subsystem: "com.ktmnav.ios", category: "BLEQueue")
    
    enum BLEOperation {
        case write(characteristicUUID: CBUUID, serviceUUID: CBUUID, data: Data)
        case read(characteristicUUID: CBUUID, serviceUUID: CBUUID)
        case enableNotification(characteristicUUID: CBUUID, serviceUUID: CBUUID)
        case writeDescriptor(serviceUUID: CBUUID, characteristicUUID: CBUUID, descriptorUUID: CBUUID, data: Data)
    }
    
    enum BLEResult {
        case success(data: Data? = nil)
        case failure(message: String)
    }
    
    /// Execute a BLE operation with retry logic.
    func execute(
        operation: BLEOperation,
        executor: @escaping (BLEOperation) async -> BLEResult
    ) async -> BLEResult {
        var lastResult: BLEResult = .failure(message: "Not executed")
        
        for attempt in 1...Self.maxRetries {
            logger.debug("BLE operation attempt \(attempt)/\(Self.maxRetries)")
            
            lastResult = await executor(operation)
            
            switch lastResult {
            case .success:
                logger.debug("BLE operation succeeded on attempt \(attempt)")
                return lastResult
            case .failure(let msg):
                logger.warning("BLE operation failed on attempt \(attempt): \(msg)")
                if attempt < Self.maxRetries {
                    try? await Task.sleep(nanoseconds: Self.retryDelayMs * 1_000_000)
                }
            }
        }
        
        logger.error("BLE operation failed after \(Self.maxRetries) attempts")
        return lastResult
    }
    
    func write(
        serviceUUID: CBUUID,
        characteristicUUID: CBUUID,
        data: Data,
        executor: @escaping (BLEOperation) async -> BLEResult
    ) async -> BLEResult {
        await execute(
            operation: .write(characteristicUUID: characteristicUUID, serviceUUID: serviceUUID, data: data),
            executor: executor
        )
    }
}
