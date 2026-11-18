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
            
            // Minimal Floating Bottom Navigation Bar (Reduced Width, Frosted Glass, Textless)
            HStack(spacing: 4) {
                TabButton(type: .dashboard, systemImage: "square.grid.2x2.fill")
                TabButton(type: .navigation, systemImage: "location.fill")
                TabButton(type: .rides, systemImage: "clock.arrow.circlepath")
                TabButton(type: .fuel, systemImage: "fuelpump.fill")
                TabButton(type: .settings, systemImage: "gearshape.fill")
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(
                ZStack {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(.ultraThinMaterial)
                    
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(Color(red: 0.08, green: 0.09, blue: 0.12).opacity(0.52))
                }
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(0.18),
                                Color.white.opacity(0.06),
                                Color.white.opacity(0.02)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 0.5
                    )
            )
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .shadow(color: Color.black.opacity(0.35), radius: 12, x: 0, y: 5)
            .padding(.bottom, max(safeAreaBottomPadding - 4, 10))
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
    
    // Minimal Icon Tab Button Subview (Center Line Aligned, Textless)
    @ViewBuilder
    private func TabButton(type: Tab, systemImage: String) -> some View {
        let isSelected = selectedTab == type
        let activeColor = isSelected ? KTMColors.orange : Color(white: 0.52)
        
        KTMTactileButton(action: {
            if selectedTab != type {
                KTMHaptics.selection()
                withAnimation(.spring(response: 0.28, dampingFraction: 0.8)) {
                    selectedTab = type
                }
            }
        }) {
            Image(systemName: systemImage)
                .font(.system(size: isSelected ? 20 : 19, weight: isSelected ? .semibold : .medium))
                .foregroundColor(activeColor)
                .frame(width: 48, height: 48, alignment: .center)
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
