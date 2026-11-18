import Foundation
import UserNotifications
import ActivityKit
import os.log

/// Manages persistent lock screen and notification shade navigation alerts with an interactive 'Exit Navigation' action.
final class NavigationNotificationManager: @unchecked Sendable {
    static let shared = NavigationNotificationManager()
    
    private let logger = Logger(subsystem: "com.ktmnav.ios", category: "NavigationNotificationManager")
    static let notificationId = "ktm_live_navigation_notification"
    static let categoryId = "KTM_ACTIVE_NAVIGATION"
    static let stopActionId = "ACTION_STOP_NAVIGATION"
    
    private var isRegistered = false
    private var lastInstruction: String?
    private var lastDistanceMeters: Int = -1
    
    private init() {
        registerCategories()
    }
    
    /// Registers interactive notification categories and actions with UNUserNotificationCenter
    func registerCategories() {
        guard !isRegistered else { return }
        let stopAction = UNNotificationAction(
            identifier: Self.stopActionId,
            title: "EXIT NAVIGATION",
            options: [.destructive]
        )
        
        let navCategory = UNNotificationCategory(
            identifier: Self.categoryId,
            actions: [stopAction],
            intentIdentifiers: [],
            options: [.customDismissAction]
        )
        
        UNUserNotificationCenter.current().setNotificationCategories([navCategory])
        isRegistered = true
    }
    
    /// Posts or updates active turn-by-turn notification in iOS Notification Shade
    func showOrUpdate(update: NavigationUpdate) {
        guard update.isActive else {
            dismiss()
            return
        }
        
        // If Live Activities are enabled, do NOT post standard UNNotifications to avoid duplicate lock-screen alerts
        if ActivityAuthorizationInfo().areActivitiesEnabled {
            dismiss()
            return
        }
        
        // Throttling to prevent spamming notification updates if instruction and distance are identical
        if lastInstruction == update.turnInstruction && abs(lastDistanceMeters - update.distanceToTurnMeters) < 10 {
            return
        }
        lastInstruction = update.turnInstruction
        lastDistanceMeters = update.distanceToTurnMeters
        
        let distToTurnStr: String
        if update.distanceToTurnMeters >= 1000 {
            distToTurnStr = String(format: "%.1f km", Double(update.distanceToTurnMeters) / 1000.0)
        } else {
            distToTurnStr = "\(update.distanceToTurnMeters) m"
        }
        
        let remDistStr: String
        if update.remainingDistanceMeters >= 1000 {
            remDistStr = String(format: "%.1f km", Double(update.remainingDistanceMeters) / 1000.0)
        } else {
            remDistStr = "\(update.remainingDistanceMeters) m"
        }
        
        let cleanInstruction = cleanInstructionText(update.turnInstruction)
        let content = UNMutableNotificationContent()
        content.title = "\(distToTurnStr) • \(cleanInstruction)"
        content.subtitle = "\(update.turnExtraInfo) • ETA \(update.etaMinutes) min"
        content.body = "Remaining: \(remDistStr) • KTM Connected"
        content.categoryIdentifier = Self.categoryId
        content.sound = nil // Silent updates
        if #available(iOS 15.0, *) {
            content.interruptionLevel = .timeSensitive
        }
        
        let request = UNNotificationRequest(
            identifier: Self.notificationId,
            content: content,
            trigger: nil
        )
        
        UNUserNotificationCenter.current().add(request) { [weak self] error in
            if let error = error {
                self?.logger.error("Failed to post navigation notification: \(error.localizedDescription)")
            }
        }
    }
    
    private func cleanInstructionText(_ text: String) -> String {
        var result = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let pattern = #"^(?:(?:\b(?:in\s+)?\d+(?:[.,]\d+)?\s*(?:m|km|mi|ft|miles|feet)\b)\s*[•·\-\|:]\s*)+"#
        if let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) {
            let range = NSRange(result.startIndex..., in: result)
            result = regex.stringByReplacingMatches(in: result, options: [], range: range, withTemplate: "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return result.isEmpty ? text : result
    }
    
    /// Removes active navigation notification from Notification Shade
    func dismiss() {
        lastInstruction = nil
        lastDistanceMeters = -1
        UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: [Self.notificationId])
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [Self.notificationId])
    }
}
