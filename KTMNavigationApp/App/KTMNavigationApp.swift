import SwiftUI
import SwiftData

/// Main app entry point for RideConnect for KTM (iOS).
@main
struct KTMNavigationApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    
    var body: some Scene {
        WindowGroup {
            ContentView()
                .preferredColorScheme(.dark)
        }
        .modelContainer(PersistenceController.shared.container)
    }
}

extension Notification.Name {
    static let didReceiveSharedLocationUrl = Notification.Name("didReceiveSharedLocationUrl")
}

struct ContentView: View {
    @AppStorage("hasCompletedOnboarding") private var hasCompletedOnboarding = false
    @State private var showSplash = true
    
    var body: some View {
        ZStack {
            if showSplash {
                SplashView {
                    withAnimation(.easeOut(duration: 0.3)) {
                        showSplash = false
                    }
                }
            } else if !hasCompletedOnboarding {
                OnboardingView {
                    hasCompletedOnboarding = true
                }
            } else {
                NavigationView {
                    MainTabView()
                        .navigationBarHidden(true)
                }
                .navigationViewStyle(.stack) // Enforce single pane navigation on all devices
            }
        }
        .background(KTMColors.black)
        .onOpenURL { url in
            let _ = url.startAccessingSecurityScopedResource()
            defer { url.stopAccessingSecurityScopedResource() }
            
            let urlString = url.absoluteString
            if url.scheme == "ktmnav",
               let components = URLComponents(url: url, resolvingAgainstBaseURL: true),
               let sharedUrl = components.queryItems?.first(where: { $0.name == "url" })?.value {
                NotificationCenter.default.post(name: .didReceiveSharedLocationUrl, object: sharedUrl)
            } else if urlString.contains("http") || urlString.contains("geo:") || urlString.contains("maps") {
                NotificationCenter.default.post(name: .didReceiveSharedLocationUrl, object: urlString)
            } else if let data = try? Data(contentsOf: url) {
                Task { @MainActor in
                    let ridesViewModel = RidesViewModel()
                    await ridesViewModel.importGpx(data: data, filename: url.lastPathComponent)
                }
            }
        }
        .onAppear {
            checkPendingSharedLocation()
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)) { _ in
            checkPendingSharedLocation()
        }
    }
    
    private func checkPendingSharedLocation() {
        let defaults = UserDefaults(suiteName: "group.com.akshayysk.rideconnect") ?? UserDefaults.standard
        if let pending = defaults.string(forKey: "pendingSharedLocation"),
           !pending.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            defaults.removeObject(forKey: "pendingSharedLocation")
            defaults.synchronize()
            NotificationCenter.default.post(name: .didReceiveSharedLocationUrl, object: pending)
        }
    }
}
