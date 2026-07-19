import UIKit
@preconcurrency import CoreBluetooth

/// UIKit App Delegate for background BLE state restoration.
/// iOS requires UIApplicationDelegate for `CBCentralManager` state restoration keys.
class AppDelegate: NSObject, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        // Initialize BLE manager early for background restoration
        _ = BLEConnectionManager.shared
        return true
    }
}
