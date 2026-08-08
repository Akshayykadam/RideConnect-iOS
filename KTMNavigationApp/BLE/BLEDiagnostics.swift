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
    private var isPublishScheduled = false
    
    func recordConnectionAttempt() {
        report.totalConnections += 1
    }
    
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
    
    func recordWrite(bytes: Int) {
        report.totalBytesWritten += bytes
        schedulePublishIfNeeded()
    }
    
    func recordWriteError() {
        report.totalWriteErrors += 1
        schedulePublishIfNeeded()
    }
    
    func recordRead(bytes: Int) {
        report.totalBytesRead += bytes
        schedulePublishIfNeeded()
    }
    
    func recordReadError() {
        report.totalReadErrors += 1
        schedulePublishIfNeeded()
    }
    
    private func schedulePublishIfNeeded() {
        guard !isPublishScheduled else { return }
        isPublishScheduled = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
            guard let self = self else { return }
            self.isPublishScheduled = false
            self.objectWillChange.send()
        }
    }
    
    func reset() {
        report = DiagnosticReport()
        connectionTimes.removeAll()
        isPublishScheduled = false
    }
}
