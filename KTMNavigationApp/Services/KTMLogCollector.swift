import Foundation
import UIKit

/// Collects runtime log entries dynamically for Diagnostics screen
class KTMLogCollector: ObservableObject {
    static let shared = KTMLogCollector()
    
    @Published var logCount: Int = 0
    private var logs: [String] = []
    private let queue = DispatchQueue(label: "com.ktmnav.ios.logcollector", attributes: .concurrent)
    
    private init() {
        add("App started: KTM Companion Service initialized")
        add("BLE connection manager listening for reconnect triggers")
        add("Telemetry subscriptions initialized")
    }
    
    private var isLogCountScheduled = false
    private static let maxLogEntries = 200
    
    func add(_ message: String) {
        #if DEBUG
        queue.async(flags: .barrier) {
            let timestamp = DateFormatter.localizedString(from: Date(), dateStyle: .none, timeStyle: .medium)
            let entry = "[\(timestamp)] \(message)"
            self.logs.append(entry)
            if self.logs.count > Self.maxLogEntries {
                self.logs.removeFirst(self.logs.count - Self.maxLogEntries)
            }
            
            if !self.isLogCountScheduled {
                self.isLogCountScheduled = true
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in
                    guard let self = self else { return }
                    self.queue.async(flags: .barrier) {
                        let count = self.logs.count
                        self.isLogCountScheduled = false
                        DispatchQueue.main.async {
                            self.logCount = count
                        }
                    }
                }
            }
        }
        #endif
    }
    
    func getLogCount() -> Int {
        queue.sync {
            return logs.count
        }
    }
    
    func clearLogs() {
        queue.async(flags: .barrier) {
            self.logs.removeAll()
            self.isLogCountScheduled = false
            DispatchQueue.main.async {
                self.logCount = 0
            }
        }
    }
    
    func sendLog() -> Bool {
        let logsText = queue.sync {
            self.logs.joined(separator: "\n")
        }
        
        DispatchQueue.main.async {
            guard let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
                  let rootVC = windowScene.windows.first?.rootViewController else {
                return
            }
            
            let systemVersion = UIDevice.current.systemVersion
            let deviceModel = UIDevice.current.model
            let subject = "KTM Navigation App Diagnostic Logs"
            let bodyPrefix = "Diagnostic logs from KTM Companion iOS (v1.0.0, iOS \(systemVersion), \(deviceModel))\nSupport: asksoftlabs@gmail.com\n\n--- Logs ---\n\n"
            let fullBody = bodyPrefix + logsText
            
            // Try mailto URL scheme first for direct email app targeting
            if let encodedSubject = subject.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
               let encodedBody = fullBody.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
               let mailUrl = URL(string: "mailto:asksoftlabs@gmail.com?subject=\(encodedSubject)&body=\(encodedBody)"),
               UIApplication.shared.canOpenURL(mailUrl) {
                UIApplication.shared.open(mailUrl)
                return
            }
            
            // Fallback to UIActivityViewController share sheet with log file attachment
            let tempDir = FileManager.default.temporaryDirectory
            let fileURL = tempDir.appendingPathComponent("ktm_diagnostic_logs.txt")
            
            do {
                try fullBody.write(to: fileURL, atomically: true, encoding: .utf8)
                let activityVC = UIActivityViewController(activityItems: [fullBody, fileURL], applicationActivities: nil)
                
                if let popover = activityVC.popoverPresentationController {
                    popover.sourceView = rootVC.view
                    popover.sourceRect = CGRect(x: rootVC.view.bounds.midX, y: rootVC.view.bounds.midY, width: 0, height: 0)
                    popover.permittedArrowDirections = []
                }
                
                rootVC.present(activityVC, animated: true, completion: nil)
            } catch {
                // Log: print("Failed to write diagnostic logs: \(error.localizedDescription)")
            }
        }
        return true
    }
    
    func shareLogs() -> Bool {
        return sendLog()
    }
}
