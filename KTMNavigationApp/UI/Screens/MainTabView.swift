import SwiftUI
import Combine

// ─── Custom Pulsing Badge View ───────────────────────────────────────

struct PulsingBadge: View {
    let color: Color
    @State private var opacity: Double = 0.3
    
    var body: some View {
        Circle()
            .fill(color)
            .frame(width: 8, height: 8)
            .opacity(opacity)
            .onAppear {
                withAnimation(.easeInOut(duration: 0.8).repeatForever(autoreverses: true)) {
                    opacity = 1.0
                }
            }
    }
}

// ─── MainTabViewModel ────────────────────────────────────────────────

@MainActor
class MainTabViewModel: ObservableObject {
    @Published var isBluetoothConnected = false
    @Published var isNavigating = false
    @Published var isRecording = false
    
    private var cancellables = Set<AnyCancellable>()
    
    init() {
        BLEConnectionManager.shared.$connectionState
            .receive(on: RunLoop.main)
            .map { $0.isConnected }
            .assign(to: &$isBluetoothConnected)
            
        NavigationEngine.shared.$navState
            .receive(on: RunLoop.main)
            .map { $0 == .navigating || $0 == .started || $0 == .rerouting }
            .assign(to: &$isNavigating)
            
        RideRecorder.shared.$isRecording
            .receive(on: RunLoop.main)
            .assign(to: &$isRecording)
    }
}

// ─── MainTabView Main Screen ─────────────────────────────────────────

struct MainTabView: View {
    @State private var selectedTab: Tab = .dashboard
    @StateObject private var viewModel = MainTabViewModel()
    @ObservedObject private var langManager = LanguageManager.shared
    @AppStorage("isTelemetryEnabled") private var isTelemetryEnabled = false
    
    enum Tab: Int, CaseIterable {
        case dashboard = 0
        case navigation = 1
        case rides = 2
        case fuel = 3
        case settings = 4
    }
    
    private func tabOffset(for tab: Tab) -> CGFloat {
        let diff = tab.rawValue - selectedTab.rawValue
        if diff == 0 { return 0 }
        return diff > 0 ? 36 : -36
    }
    
    private func tabOpacity(for tab: Tab) -> Double {
        return selectedTab == tab ? 1.0 : 0.0
    }
    
    var body: some View {
        ZStack(alignment: .bottom) {
            KTMColors.black.edgesIgnoringSafeArea(.all)
            
            // Content Views Stack (Keeps Map & Navigation alive with smooth directional page transition)
            ZStack {
                DashboardView(onNavigateToConnection: {
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.82)) {
                        selectedTab = .settings
                    }
                }, onNavigateToNavigation: {
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.82)) {
                        selectedTab = .navigation
                    }
                })
                .offset(x: tabOffset(for: .dashboard))
                .opacity(tabOpacity(for: .dashboard))
                .allowsHitTesting(selectedTab == .dashboard)
                
                NavigationTabView()
                    .offset(x: tabOffset(for: .navigation))
                    .opacity(tabOpacity(for: .navigation))
                    .allowsHitTesting(selectedTab == .navigation)
                
                RidesTabView()
                    .offset(x: tabOffset(for: .rides))
                    .opacity(tabOpacity(for: .rides))
                    .allowsHitTesting(selectedTab == .rides)

                FuelTabView()
                    .offset(x: tabOffset(for: .fuel))
                    .opacity(tabOpacity(for: .fuel))
                    .allowsHitTesting(selectedTab == .fuel)
                
                SettingsTabView()
                    .offset(x: tabOffset(for: .settings))
                    .opacity(tabOpacity(for: .settings))
                    .allowsHitTesting(selectedTab == .settings)
            }
            .animation(.spring(response: 0.32, dampingFraction: 0.82), value: selectedTab)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            
            // Minimal Floating Bottom Navigation Bar (Smooth, Immersive, Borderless)
            HStack(alignment: .center, spacing: 0) {
                TabButton(type: .dashboard, label: KTMString("tab_dash"), systemImage: "square.grid.2x2.fill")
                TabButton(type: .navigation, label: KTMString("tab_nav"), systemImage: "location.fill")
                TabButton(type: .rides, label: KTMString("tab_rides"), systemImage: "clock.arrow.circlepath")
                TabButton(type: .fuel, label: KTMString("tab_fuel"), systemImage: "fuelpump.fill")
                TabButton(type: .settings, label: KTMString("tab_settings"), systemImage: "gearshape.fill")
            }
            .padding(.vertical, 8)
            .padding(.horizontal, 6)
            .background(
                ZStack {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(.ultraThinMaterial)
                    
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(Color(red: 0.08, green: 0.09, blue: 0.12).opacity(0.88))
                }
            )
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .shadow(color: Color.black.opacity(0.35), radius: 14, x: 0, y: 6)
            .padding(.horizontal, 20)
            .padding(.bottom, max(safeAreaBottomPadding, 10))
        }
        .edgesIgnoringSafeArea(.bottom)
        .onReceive(NotificationCenter.default.publisher(for: .didReceiveSharedLocationUrl).receive(on: RunLoop.main)) { _ in
            withAnimation(.spring(response: 0.35, dampingFraction: 0.75)) {
                selectedTab = .navigation
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .didSelectAppTab).receive(on: RunLoop.main)) { notification in
            if let tabName = notification.object as? String {
                withAnimation(.spring(response: 0.35, dampingFraction: 0.75)) {
                    switch tabName.lowercased() {
                    case "dash", "dashboard": selectedTab = .dashboard
                    case "nav", "navigation": selectedTab = .navigation
                    case "rides", "history": selectedTab = .rides
                    case "fuel", "service": selectedTab = .fuel
                    case "settings": selectedTab = .settings
                    default: break
                    }
                }
            }
        }
    }
    
    // Minimal Tab Button Subview (Center Line Aligned)
    @ViewBuilder
    private func TabButton(type: Tab, label: String, systemImage: String) -> some View {
        let isSelected = selectedTab == type
        let activeColor = isSelected ? KTMColors.orange : Color(white: 0.48)
        
        KTMTactileButton(action: {
            if selectedTab != type {
                KTMHaptics.selection()
                withAnimation(.spring(response: 0.28, dampingFraction: 0.8)) {
                    selectedTab = type
                }
            }
        }) {
            VStack(spacing: 3) {
                Image(systemName: systemImage)
                    .font(.system(size: 18, weight: isSelected ? .semibold : .medium))
                    .foregroundColor(activeColor)
                    .frame(width: 26, height: 26, alignment: .center)
                
                Text(label)
                    .font(KTMFonts.blender(isSelected ? .bold : .book, size: 10))
                    .foregroundColor(activeColor)
                    .tracking(0.6)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .frame(height: 13, alignment: .center)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 4)
            .contentShape(Rectangle())
        }
    }
    
    // Helper to calculate safe area bottom inset padding
    private var safeAreaBottomPadding: CGFloat {
        if let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
           let window = windowScene.windows.first {
            let bottom = window.safeAreaInsets.bottom
            return bottom > 0 ? bottom : 10
        }
        return 10
    }
}
