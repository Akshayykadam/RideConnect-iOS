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
        
        // Setup Notification Center Delegate to capture Google Maps navigation banners & register exit action
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        NavigationNotificationManager.shared.registerCategories()
        
        center.requestAuthorization(options: [.alert, .sound, .badge]) { granted, error in
            if granted {
                self.logger.info("Notification permissions granted for navigation streaming")
            }
        }
        
        return true
    }
    
    private var backgroundTaskIdentifier: UIBackgroundTaskIdentifier = .invalid
    
    func applicationDidEnterBackground(_ application: UIApplication) {
        logger.info("Application entered background — ensuring active services are sustained")
        DeviceSensorProvider.shared.refreshTrackingState()
        
        backgroundTaskIdentifier = application.beginBackgroundTask(withName: "KTMAppBackgroundSync") { [weak self] in
            guard let self = self else { return }
            if self.backgroundTaskIdentifier != .invalid {
                application.endBackgroundTask(self.backgroundTaskIdentifier)
                self.backgroundTaskIdentifier = .invalid
            }
        }
        
        DispatchQueue.global().asyncAfter(deadline: .now() + 25) { [weak self] in
            guard let self = self else { return }
            if self.backgroundTaskIdentifier != .invalid {
                application.endBackgroundTask(self.backgroundTaskIdentifier)
                self.backgroundTaskIdentifier = .invalid
            }
        }
    }
    
    func applicationWillEnterForeground(_ application: UIApplication) {
        if backgroundTaskIdentifier != .invalid {
            application.endBackgroundTask(backgroundTaskIdentifier)
            backgroundTaskIdentifier = .invalid
        }
        DeviceSensorProvider.shared.refreshTrackingState()
    }
    
    func applicationWillTerminate(_ application: UIApplication) {
        logger.info("Application will terminate — immediately clearing KTM TFT navigation display")
        NavigationEngine.shared.stopNavigationSync()
    }
    
    // Intercept notifications while app is in foreground
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        if notification.request.identifier == NavigationNotificationManager.notificationId {
            // Allow banner update in notification shade without loud chime
            completionHandler([.banner, .list])
            return
        }
        processNavigationNotification(notification.request.content)
        completionHandler([.banner, .sound])
    }
    
    // Intercept notifications when tapped or action clicked
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        if response.actionIdentifier == NavigationNotificationManager.stopActionId {
            logger.info("User tapped EXIT NAVIGATION from Notification Shade")
            Task { @MainActor in
                NavigationEngine.shared.stopNavigation()
            }
            completionHandler()
            return
        }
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
