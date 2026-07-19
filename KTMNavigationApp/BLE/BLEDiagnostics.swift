import Foundation
import os.log

/// BLE diagnostics for debugging connection issues.
final class BLEDiagnostics: ObservableObject {
    struct DiagnosticReport {
        var totalConnections: Int = 0
        var failedConnections: Int = 0
        var totalReconnects: Int = 0
        var averageConnectionTimeMs: Int = 0
        var lastErrorMessage: String?
        var characteristicsDiscovered: Int = 0
        var servicesDiscovered: Int = 0
        var totalBytesWritten: Int = 0
        var totalBytesRead: Int = 0
        var totalWriteErrors: Int = 0
        var totalReadErrors: Int = 0
    }
    
    @Published var report = DiagnosticReport()
    
    private var connectionTimes: [Int] = []
    private let logger = Logger(subsystem: "com.ktmnav.ios", category: "BLEDiagnostics")
    
    func recordConnectionAttempt() { report.totalConnections += 1 }
    
    func recordConnectionSuccess(durationMs: Int) {
        connectionTimes.append(durationMs)
        report.averageConnectionTimeMs = connectionTimes.isEmpty ? 0 : connectionTimes.reduce(0, +) / connectionTimes.count
        logger.info("Connection established in \(durationMs)ms")
    }
    
    func recordConnectionFailure(error: String) {
        report.failedConnections += 1
        report.lastErrorMessage = error
        logger.error("Connection failed: \(error)")
    }
    
    func recordReconnect() { report.totalReconnects += 1 }
    func recordServicesDiscovered(services: Int, characteristics: Int) {
        report.servicesDiscovered = services
        report.characteristicsDiscovered = characteristics
    }
    func recordWrite(bytes: Int) { report.totalBytesWritten += bytes }
    func recordWriteError() { report.totalWriteErrors += 1 }
    func recordRead(bytes: Int) { report.totalBytesRead += bytes }
    func recordReadError() { report.totalReadErrors += 1 }
    
    func reset() {
        report = DiagnosticReport()
        connectionTimes.removeAll()
    }
}
