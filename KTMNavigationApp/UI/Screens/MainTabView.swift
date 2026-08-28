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
    @ObservedObject private var ftueManager = FtueManager.shared
    @ObservedObject private var langManager = LanguageManager.shared
    @AppStorage("isTelemetryEnabled") private var isTelemetryEnabled = false
    
    enum Tab {
        case dashboard, navigation, rides, fuel, settings
    }
    
    var body: some View {
        ZStack(alignment: .bottom) {
            KTMColors.black.edgesIgnoringSafeArea(.all)
            
            // Content Views Stack (Keeps Map & Navigation alive across tab changes)
            ZStack {
                DashboardView(onNavigateToConnection: {
                    selectedTab = .settings
                }, onNavigateToNavigation: {
                    selectedTab = .navigation
                })
                .padding(.bottom, 80)
                .opacity(selectedTab == .dashboard ? 1.0 : 0.0)
                .allowsHitTesting(selectedTab == .dashboard)
                
                NavigationTabView()
                    .opacity(selectedTab == .navigation ? 1.0 : 0.0)
                    .allowsHitTesting(selectedTab == .navigation)
                
                RidesTabView()
                    .padding(.bottom, 80)
                    .opacity(selectedTab == .rides ? 1.0 : 0.0)
                    .allowsHitTesting(selectedTab == .rides)

                FuelTabView()
                    .padding(.bottom, 80)
                    .opacity(selectedTab == .fuel ? 1.0 : 0.0)
                    .allowsHitTesting(selectedTab == .fuel)
                
                SettingsTabView()
                    .padding(.bottom, 80)
                    .opacity(selectedTab == .settings ? 1.0 : 0.0)
                    .allowsHitTesting(selectedTab == .settings)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            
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
                    TabButton(type: .dashboard, label: KTMString("tab_dash"), systemImage: "square.grid.2x2.fill", showBadge: viewModel.isBluetoothConnected, badgeColor: KTMColors.success)
                        .ftueTarget(.dashboardTab, shape: .roundedRect)
                    
                    TabButton(type: .navigation, label: KTMString("tab_nav"), systemImage: "location.fill", showBadge: viewModel.isNavigating, badgeColor: KTMColors.orange)
                    
                    TabButton(type: .rides, label: KTMString("tab_rides"), systemImage: "clock.arrow.circlepath", showBadge: viewModel.isRecording, badgeColor: KTMColors.error)
                        .ftueTarget(.ridesTab, shape: .roundedRect)

                    TabButton(type: .fuel, label: KTMString("tab_fuel"), systemImage: "fuelpump.fill", showBadge: false, badgeColor: .clear)

                    TabButton(type: .settings, label: KTMString("tab_settings"), systemImage: "gearshape.fill", showBadge: false, badgeColor: .clear)
                }
                .padding(.horizontal, 8)
                .padding(.top, 8)
                .padding(.bottom, safeAreaBottomPadding)
                .background(
                    Color(red: 0.08, green: 0.08, blue: 0.10).opacity(0.96)
                        .edgesIgnoringSafeArea(.bottom)
                )
            }

            // Fullscreen Interactive FTUE Guided Tour Overlay
            FtueOverlayView()
        }
        .coordinateSpace(name: "FtueCoordinateSpace")
        .onPreferenceChange(FtueTargetPreferenceKey.self) { targets in
            ftueManager.updateTargets(targets)
        }
        .onAppear {
            ftueManager.checkAutoStart()
        }
        .onChange(of: ftueManager.currentStepIndex) { _ in
            if ftueManager.isActive, let step = ftueManager.currentStep {
                withAnimation(.easeInOut(duration: 0.2)) {
                    if step.targetTab == "navigation" && selectedTab != .navigation {
                        selectedTab = .navigation
                    } else if step.targetTab == "dashboard" && selectedTab != .dashboard {
                        selectedTab = .dashboard
                    }
                }
            }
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
    
    // Tab Button Subview
    @ViewBuilder
    private func TabButton(type: Tab, label: String, systemImage: String, showBadge: Bool, badgeColor: Color) -> some View {
        let isSelected = selectedTab == type
        let activeColor = isSelected ? KTMColors.orange : KTMColors.textTertiary
        
        KTMTactileButton(action: {
            selectedTab = type
            if type == .rides {
                ftueManager.onTargetInteracted(key: .ridesTab)
            } else if type == .dashboard {
                ftueManager.onTargetInteracted(key: .dashboardTab)
            }
        }) {
            VStack(spacing: 3) {
                // Active State Indicator Pill at the top
                Capsule()
                    .fill(isSelected ? KTMColors.orange : Color.clear)
                    .frame(width: 24, height: 3)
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
                    .font(.system(size: 8.5, weight: isSelected ? .black : .bold))
                    .foregroundColor(activeColor)
                    .tracking(0.4)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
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
            return bottom > 0 ? bottom : 10
        }
        return 10
    }
}
