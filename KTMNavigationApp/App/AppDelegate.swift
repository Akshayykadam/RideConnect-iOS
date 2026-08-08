import UIKit
import UserNotifications
@preconcurrency import CoreBluetooth
import os.log

/// UIKit App Delegate for background BLE state restoration and Navigation Notification parsing.
/// Intercepts Google Maps, Apple Maps, Waze, and OsmAnd navigation notifications to stream turn-by-turn data to the KTM TFT.
class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    private let logger = Logger(subsystem: "com.ktmnav.ios", category: "AppDelegate")
    
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        // Initialize BLE manager early for background restoration
        _ = BLEConnectionManager.shared
        
        // Setup Notification Center Delegate to capture Google Maps navigation banners
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        center.requestAuthorization(options: [.alert, .sound, .badge]) { granted, error in
            if granted {
                self.logger.info("Notification permissions granted for navigation streaming")
            }
        }
        
        return true
    }
    
    // Intercept notifications while app is in foreground
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        processNavigationNotification(notification.request.content)
        completionHandler([.banner, .sound])
    }
    
    // Intercept notifications when tapped or received in background
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        processNavigationNotification(response.notification.request.content)
        completionHandler()
    }
    
    private func processNavigationNotification(_ content: UNNotificationContent) {
        if let update = NotificationNavigationParser.parseNotification(content: content) {
            logger.info("Parsed navigation update from notification: \(update.turnInstruction), dist: \(update.distanceToTurnMeters)m, icon: \(update.turnIcon.rawValue)")
            NavigationEngine.shared.onNotificationUpdate(update)
        }
    }
}
