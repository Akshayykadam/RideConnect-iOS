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
    static let didSelectAppTab = Notification.Name("didSelectAppTab")
    static let didRequestOpenConnectionSheet = Notification.Name("didRequestOpenConnectionSheet")
}

struct ContentView: View {
    @Environment(\.scenePhase) private var scenePhase
    @ObservedObject private var langManager = LanguageManager.shared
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
                    UserDefaults.standard.set(true, forKey: "hasCompletedOnboarding")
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
        .environment(\.locale, Locale(identifier: langManager.currentLanguage))
        .environmentObject(langManager)
        .background(KTMColors.black)
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .background {
                if NavigationEngine.shared.navState == .idle {
                    NavigationEngine.shared.clearTftDisplay()
                }
            }
        }
        .onOpenURL { url in
            let _ = url.startAccessingSecurityScopedResource()
            defer { url.stopAccessingSecurityScopedResource() }
            
            let urlString = url.absoluteString
            if url.scheme == "ktmnav",
               let components = URLComponents(url: url, resolvingAgainstBaseURL: true) {
                if url.host == "squad" || components.path.contains("squad") {
                    let code = components.queryItems?.first(where: { $0.name.lowercased() == "code" })?.value ?? url.lastPathComponent
                    if !code.isEmpty {
                        let normalized = SquadCodeGenerator.normalize(code)
                        Task {
                            try? await SquadManager.shared.joinSquad(code: normalized)
                        }
                    }
                } else if url.host == "connection" || url.host == "ble" || components.path.contains("connection") {
                    DispatchQueue.main.async {
                        NotificationCenter.default.post(name: .didRequestOpenConnectionSheet, object: nil)
                    }
                } else if url.host == "fuel_sheet" {
                    DispatchQueue.main.async {
                        NotificationCenter.default.post(name: Notification.Name("open_fuel_sheet"), object: nil)
                    }
                } else if url.host == "service_sheet" {
                    DispatchQueue.main.async {
                        NotificationCenter.default.post(name: Notification.Name("open_service_sheet"), object: nil)
                    }
                } else if let tabName = components.queryItems?.first(where: { $0.name == "tab" || $0.name == "name" })?.value ?? (components.host == "tab" ? components.queryItems?.first(where: { $0.name == "name" })?.value : nil) {
                    DispatchQueue.main.async {
                        NotificationCenter.default.post(name: .didSelectAppTab, object: tabName)
                    }
                } else if let sharedUrl = components.queryItems?.first(where: { $0.name == "url" })?.value {
                    DispatchQueue.main.async {
                        NotificationCenter.default.post(name: .didReceiveSharedLocationUrl, object: sharedUrl)
                    }
                }
            } else if urlString.contains("http") || urlString.contains("geo:") || urlString.contains("maps") {
                DispatchQueue.main.async {
                    NotificationCenter.default.post(name: .didReceiveSharedLocationUrl, object: urlString)
                }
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
            DispatchQueue.main.async {
                NotificationCenter.default.post(name: .didReceiveSharedLocationUrl, object: pending)
            }
        }
    }
}
