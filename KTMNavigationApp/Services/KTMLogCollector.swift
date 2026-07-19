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
    
    func add(_ message: String) {
        queue.async(flags: .barrier) {
            let timestamp = DateFormatter.localizedString(from: Date(), dateStyle: .none, timeStyle: .medium)
            let entry = "[\(timestamp)] \(message)"
            self.logs.append(entry)
            DispatchQueue.main.async {
                self.logCount = self.logs.count
            }
        }
    }
    
    func getLogCount() -> Int {
        queue.sync {
            return logs.count
        }
    }
    
    func clearLogs() {
        queue.async(flags: .barrier) {
            self.logs.removeAll()
            DispatchQueue.main.async {
                self.logCount = 0
            }
        }
    }
    
    func shareLogs() -> Bool {
        let logsText = queue.sync {
            self.logs.joined(separator: "\n")
        }
        guard !logsText.isEmpty else { return false }
        
        DispatchQueue.main.async {
            guard let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
                  let rootVC = windowScene.windows.first?.rootViewController else {
                return
            }
            
            let tempDir = FileManager.default.temporaryDirectory
            let fileURL = tempDir.appendingPathComponent("ktm_diagnostic_logs.txt")
            
            do {
                try logsText.write(to: fileURL, atomically: true, encoding: .utf8)
                let activityVC = UIActivityViewController(activityItems: [fileURL], applicationActivities: nil)
                
                // For iPads, support popovers
                if let popover = activityVC.popoverPresentationController {
                    popover.sourceView = rootVC.view
                    popover.sourceRect = CGRect(x: rootVC.view.bounds.midX, y: rootVC.view.bounds.midY, width: 0, height: 0)
                    popover.permittedArrowDirections = []
                }
                
                rootVC.present(activityVC, animated: true, completion: nil)
            } catch {
                print("Failed to write diagnostic logs: \(error.localizedDescription)")
            }
        }
        return true
    }
}
