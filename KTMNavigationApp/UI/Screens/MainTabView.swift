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
    @AppStorage("isTelemetryEnabled") private var isTelemetryEnabled = false
    
    enum Tab {
        case dashboard, navigation, rides, telemetry, settings
    }
    
    var body: some View {
        ZStack(alignment: .bottom) {
            KTMColors.black.edgesIgnoringSafeArea(.all)
            
            // Content Views Switcher
            Group {
                switch selectedTab {
                case .dashboard:
                    DashboardView(onNavigateToConnection: {
                        selectedTab = .settings
                    }, onNavigateToNavigation: {
                        selectedTab = .navigation
                    })
                case .navigation:
                    NavigationTabView()
                case .rides:
                    RidesTabView()
                case .telemetry:
                    TelemetryTabView()
                case .settings:
                    SettingsTabView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.bottom, 80) // Account for custom tab bar height
            
            // Custom Bottom Navigation Bar
            VStack(spacing: 0) {
                // Top border line with horizontal orange gradient
                Rectangle()
                    .fill(
                        LinearGradient(
                            colors: [.clear, KTMColors.orange.opacity(0.5), .clear],
                            startPoint: .leading, endPoint: .trailing
                        )
                    )
                    .frame(height: 1)
                
                HStack(spacing: 4) {
                    TabButton(type: .dashboard, label: "DASHBOARD", systemImage: "square.grid.2x2.fill", showBadge: viewModel.isBluetoothConnected, badgeColor: KTMColors.success)
                    
                    TabButton(type: .navigation, label: "NAVIGATION", systemImage: "location.fill", showBadge: viewModel.isNavigating, badgeColor: KTMColors.orange)
                    
                    TabButton(type: .rides, label: "RIDES", systemImage: "clock.arrow.circlepath", showBadge: viewModel.isRecording, badgeColor: KTMColors.error)
                    
                    if isTelemetryEnabled {
                        TabButton(type: .telemetry, label: "TELEMETRY", systemImage: "gauge.with.needle", showBadge: false, badgeColor: .clear)
                    }
                    
                    TabButton(type: .settings, label: "SETTINGS", systemImage: "gearshape.fill", showBadge: false, badgeColor: .clear)
                }
                .padding(.horizontal, 8)
                .padding(.top, 10)
                .padding(.bottom, safeAreaBottomPadding)
                .background(KTMColors.darkGray)
            }
        }
        .edgesIgnoringSafeArea(.bottom)
    }
    
    // Tab Button Subview
    @ViewBuilder
    private func TabButton(type: Tab, label: String, systemImage: String, showBadge: Bool, badgeColor: Color) -> some View {
        let isSelected = selectedTab == type
        let activeColor = isSelected ? KTMColors.orange : KTMColors.textTertiary
        
        KTMTactileButton(action: {
            selectedTab = type
        }) {
            VStack(spacing: 3) {
                // Active State Indicator Pill at the top
                Capsule()
                    .fill(isSelected ? KTMColors.orange : Color.clear)
                    .frame(width: 24, height: 3.5)
                    .padding(.bottom, 2)
                
                ZStack(alignment: .topTrailing) {
                    Image(systemName: systemImage)
                        .font(.system(size: 19))
                        .foregroundColor(activeColor)
                        .frame(width: 28, height: 24)
                    
                    if showBadge {
                        PulsingBadge(color: badgeColor)
                            .offset(x: 4, y: -4)
                    }
                }
                
                Text(label)
                    .font(.system(size: 8, weight: isSelected ? .black : .bold))
                    .foregroundColor(activeColor)
                    .tracking(0.5)
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 4)
            .padding(.bottom, 6)
            .background(
                isSelected ? KTMColors.orange.opacity(0.08) : Color.clear
            )
            .clipShape(KTMCutCornerShape(cutSize: 8, topLeading: true, topTrailing: true, bottomLeading: true, bottomTrailing: true))
        }
    }
    
    // Helper to calculate safe area bottom inset padding
    private var safeAreaBottomPadding: CGFloat {
        if let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
           let window = windowScene.windows.first {
            let bottom = window.safeAreaInsets.bottom
            return bottom > 0 ? bottom - 4 : 12
        }
        return 12
    }
}
