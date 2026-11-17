import SwiftUI
import CoreBluetooth
import CoreLocation
import UserNotifications

/// Ultra-Polished Native iOS Setup Flow Manager
/// Flow: Welcome -> Permissions -> Connect KTM TFT -> Ready to Ride
struct SetupGuideView: View {
    let onDismiss: () -> Void
    
    @State private var currentStep: Int = 0
    @StateObject private var connectionViewModel = ConnectionViewModel()
    @ObservedObject private var langManager = LanguageManager.shared
    @State private var locationPermissionGranted = false
    @State private var notificationPermissionGranted = false
    @State private var bluetoothState: CBManagerState = .unknown
    
    private let totalSteps = 4
    
    var body: some View {
        VStack(spacing: 0) {
            // ─── Header & Progress Bar ────────────────────────────────────
            VStack(spacing: 14) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(KTMString("guide_main_title"))
                            .font(KTMFonts.titleLarge(size: 18))
                            .foregroundColor(KTMColors.textPrimary)
                            .tracking(1.5)
                        
                        Text(stepSubtitle(for: currentStep))
                            .font(KTMFonts.labelSmall(size: 10))
                            .foregroundColor(KTMColors.orange)
                            .tracking(1.0)
                    }
                    Spacer()
                    
                    Text("\(currentStep + 1)/\(totalSteps)")
                        .font(KTMFonts.bodyBold(size: 13))
                        .foregroundColor(KTMColors.textSecondary)
                    
                    Button(action: {
                        KTMHaptics.light()
                        onDismiss()
                    }) {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 22))
                            .foregroundColor(KTMColors.textTertiary)
                    }
                    .padding(.leading, 8)
                }
                
                // 4-Segment Progress Bar
                HStack(spacing: 6) {
                    ForEach(0..<totalSteps, id: \.self) { idx in
                        Rectangle()
                            .fill(idx <= currentStep ? KTMColors.orange : KTMColors.surfaceHighlight)
                            .frame(height: 4)
                            .clipShape(Capsule())
                    }
                }
            }
            .padding(.all, 20)
            .background(KTMColors.darkGray)
            
            Divider().background(KTMColors.surfaceHighlight)
            
            // ─── Step Content Area (Smooth Paging TabView) ───────────────
            TabView(selection: $currentStep) {
                ScrollView(showsIndicators: false) {
                    WelcomeStepView()
                        .padding(.all, 20)
                }
                .tag(0)
                
                ScrollView(showsIndicators: false) {
                    PermissionsStepView(
                        locationGranted: $locationPermissionGranted,
                        notificationGranted: $notificationPermissionGranted,
                        onRequestPermissions: requestPermissions
                    )
                    .padding(.all, 20)
                }
                .tag(1)
                
                ScrollView(showsIndicators: false) {
                    ConnectTftStepView(viewModel: connectionViewModel)
                        .padding(.all, 20)
                }
                .tag(2)
                
                ScrollView(showsIndicators: false) {
                    ReadyToRideStepView(onStart: {
                        KTMHaptics.success()
                        onDismiss()
                    })
                    .padding(.all, 20)
                }
                .tag(3)
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .animation(.easeInOut(duration: 0.25), value: currentStep)
            
            Divider().background(KTMColors.surfaceHighlight)
            
            // ─── Navigation Controls Bar ─────────────────────────────────
            HStack(spacing: 12) {
                if currentStep > 0 && currentStep < 3 {
                    KTMTactileButton(action: {
                        KTMHaptics.light()
                        withAnimation(.easeInOut(duration: 0.25)) {
                            currentStep -= 1
                        }
                    }) {
                        Text(KTMString("guide_prev_btn"))
                            .font(KTMFonts.bodyBold(size: 13))
                            .foregroundColor(KTMColors.textPrimary)
                            .padding(.vertical, 14)
                            .frame(maxWidth: .infinity)
                            .background(KTMColors.surfaceHighlight)
                            .clipShape(KTMCutCornerShape(cutSize: 6))
                    }
                }
                
                KTMTactileButton(action: {
                    KTMHaptics.medium()
                    if currentStep < 3 {
                        withAnimation(.easeInOut(duration: 0.25)) {
                            currentStep += 1
                        }
                    } else {
                        onDismiss()
                    }
                }) {
                    Text(currentStep == 0 ? KTMString("guide_next_btn") : (currentStep == 3 ? KTMString("guide_start_riding_btn") : KTMString("guide_next_btn")))
                        .font(KTMFonts.bodyBold(size: 13))
                        .foregroundColor(KTMColors.black)
                        .padding(.vertical, 14)
                        .frame(maxWidth: .infinity)
                        .background(KTMColors.orange)
                        .clipShape(KTMCutCornerShape(cutSize: 6))
                }
            }
            .padding(.all, 16)
            .background(KTMColors.darkGray)
        }
        .onAppear {
            checkPermissionsState()
        }
    }
    
    private func stepSubtitle(for step: Int) -> String {
        switch step {
        case 0: return KTMString("guide_sub_0")
        case 1: return KTMString("guide_sub_1")
        case 2: return KTMString("guide_sub_2")
        case 3: return KTMString("guide_sub_3")
        default: return ""
        }
    }
    
    private func checkPermissionsState() {
        let locStatus = CLLocationManager().authorizationStatus
        locationPermissionGranted = (locStatus == .authorizedAlways || locStatus == .authorizedWhenInUse)
        
        UNUserNotificationCenter.current().getNotificationSettings { settings in
            DispatchQueue.main.async {
                self.notificationPermissionGranted = (settings.authorizationStatus == .authorized)
            }
        }
    }
    
    private func requestPermissions() {
        CLLocationManager().requestWhenInUseAuthorization()
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { granted, _ in
            DispatchQueue.main.async {
                self.notificationPermissionGranted = granted
            }
        }
        checkPermissionsState()
    }
}

// ─── Step 1: Welcome Subview ──────────────────────────────────────────
struct WelcomeStepView: View {
    var body: some View {
        VStack(spacing: 20) {
            ZStack {
                Circle()
                    .fill(KTMColors.orange.opacity(0.12))
                    .frame(width: 90, height: 90)
                
                KTMImage.appLogo()
                    .frame(width: 56, height: 56)
            }
            
            VStack(spacing: 8) {
                Text(KTMString("guide_welcome_title"))
                    .font(KTMFonts.titleLarge(size: 22))
                    .foregroundColor(KTMColors.textPrimary)
                
                Text(KTMString("guide_welcome_sub"))
                    .font(KTMFonts.bodyRegular(size: 14))
                    .foregroundColor(KTMColors.textSecondary)
                    .multilineTextAlignment(.center)
                    .lineSpacing(4)
            }
            
            VStack(spacing: 10) {
                FeatureHighlightRow(icon: "location.fill", title: KTMString("guide_feat1_title"), desc: KTMString("guide_feat1_sub"))
                FeatureHighlightRow(icon: "clock.arrow.circlepath", title: KTMString("guide_feat2_title"), desc: KTMString("guide_feat2_sub"))
                FeatureHighlightRow(icon: "map.fill", title: KTMString("guide_feat3_title"), desc: KTMString("guide_feat3_sub"))
            }
        }
    }
}

struct FeatureHighlightRow: View {
    let icon: String
    let title: String
    let desc: String
    
    var body: some View {
        KTMCard {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .foregroundColor(KTMColors.orange)
                    .font(.system(size: 18))
                    .frame(width: 24)
                
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(KTMFonts.bodyBold(size: 13))
                        .foregroundColor(KTMColors.textPrimary)
                    Text(desc)
                        .font(KTMFonts.labelSmall(size: 10))
                        .foregroundColor(KTMColors.textSecondary)
                }
                Spacer()
            }
        }
    }
}

// ─── Step 2: Permissions Subview ─────────────────────────────────────
struct PermissionsStepView: View {
    @Binding var locationGranted: Bool
    @Binding var notificationGranted: Bool
    let onRequestPermissions: () -> Void
    
    var body: some View {
        VStack(spacing: 20) {
            VStack(spacing: 8) {
                Text(KTMString("guide_perm_title"))
                    .font(KTMFonts.titleLarge(size: 20))
                    .foregroundColor(KTMColors.textPrimary)
                
                Text(KTMString("guide_perm_sub"))
                    .font(KTMFonts.bodyRegular(size: 14))
                    .foregroundColor(KTMColors.textSecondary)
                    .multilineTextAlignment(.center)
                    .lineSpacing(4)
            }
            
            VStack(spacing: 12) {
                PermissionRow(
                    icon: "location.fill",
                    title: KTMString("guide_perm_loc_title"),
                    desc: KTMString("guide_perm_loc_sub"),
                    isGranted: locationGranted
                )
                
                PermissionRow(
                    icon: "bell.fill",
                    title: KTMString("guide_perm_notif_title"),
                    desc: KTMString("guide_perm_notif_sub"),
                    isGranted: notificationGranted
                )
            }
            
            KTMButton(text: KTMString("guide_grant_perm_btn"), icon: "shield.fill") {
                KTMHaptics.medium()
                onRequestPermissions()
            }
            .padding(.top, 4)
        }
    }
}

struct PermissionRow: View {
    let icon: String
    let title: String
    let desc: String
    let isGranted: Bool
    
    var body: some View {
        KTMCard {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .foregroundColor(isGranted ? KTMColors.success : KTMColors.orange)
                    .font(.system(size: 20))
                    .frame(width: 28)
                
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(KTMFonts.bodyBold(size: 14))
                        .foregroundColor(KTMColors.textPrimary)
                    Text(desc)
                        .font(KTMFonts.labelSmall(size: 11))
                        .foregroundColor(KTMColors.textSecondary)
                }
                Spacer()
                
                Image(systemName: isGranted ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                    .foregroundColor(isGranted ? KTMColors.success : KTMColors.orange)
            }
        }
    }
}

// ─── Step 3: Connect KTM TFT Subview ─────────────────────────────────
struct ConnectTftStepView: View {
    @ObservedObject var viewModel: ConnectionViewModel
    
    var body: some View {
        VStack(spacing: 20) {
            VStack(spacing: 8) {
                Text(KTMString("guide_conn_title"))
                    .font(KTMFonts.titleLarge(size: 20))
                    .foregroundColor(KTMColors.textPrimary)
                
                Text(KTMString("guide_conn_sub"))
                    .font(KTMFonts.bodyRegular(size: 14))
                    .foregroundColor(KTMColors.textSecondary)
                    .multilineTextAlignment(.center)
                    .lineSpacing(4)
            }
            
            // Connection Status Card
            KTMCard {
                HStack(spacing: 12) {
                    let isConnected = viewModel.connectionState.isConnected
                    let statusColor = isConnected ? KTMColors.success : (viewModel.isScanning ? KTMColors.orange : KTMColors.textSecondary)
                    
                    Circle()
                        .fill(statusColor)
                        .frame(width: 10, height: 10)
                    
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(KTMString("guide_conn_status_label")): \(viewModel.connectionState.displayName.uppercased())")
                            .font(KTMFonts.bodyBold(size: 13))
                            .foregroundColor(statusColor)
                        
                        Text(isConnected ? KTMString("guide_conn_connected_sub") : (viewModel.isScanning ? KTMString("guide_conn_scanning_sub") : KTMString("guide_conn_tap_scan_sub")))
                            .font(KTMFonts.labelSmall(size: 11))
                            .foregroundColor(KTMColors.textSecondary)
                    }
                    Spacer()
                }
            }
            
            if !viewModel.connectionState.isConnected {
                KTMTactileButton(action: {
                    KTMHaptics.medium()
                    if viewModel.isScanning {
                        viewModel.stopScanning()
                    } else {
                        viewModel.startScanning()
                    }
                }) {
                    HStack(spacing: 8) {
                        Image(systemName: viewModel.isScanning ? "stop.fill" : "play.fill")
                        Text(viewModel.isScanning ? KTMString("ble_stop_scan_btn") : KTMString("guide_start_scan_btn"))
                    }
                    .font(KTMFonts.bodyBold(size: 13))
                    .foregroundColor(KTMColors.black)
                    .padding(.vertical, 14)
                    .frame(maxWidth: .infinity)
                    .background(KTMColors.orange)
                    .clipShape(KTMCutCornerShape(cutSize: 6))
                }
            }
            
            // Discovered Devices List
            if !viewModel.discoveredDevices.isEmpty && !viewModel.connectionState.isConnected {
                VStack(spacing: 8) {
                    ForEach(viewModel.discoveredDevices) { device in
                        KTMCard {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(device.name)
                                        .font(KTMFonts.bodyBold(size: 15))
                                        .foregroundColor(KTMColors.textPrimary)
                                    Text("\(device.rssi) dBm")
                                        .font(KTMFonts.labelSmall(size: 10))
                                        .foregroundColor(KTMColors.textSecondary)
                                }
                                Spacer()
                                
                                KTMTactileButton(action: {
                                    KTMHaptics.medium()
                                    viewModel.connect(to: device)
                                }) {
                                    Text(KTMString("ble_connect_btn"))
                                        .font(KTMFonts.bodyBold(size: 12))
                                        .foregroundColor(KTMColors.black)
                                        .padding(.horizontal, 14)
                                        .padding(.vertical, 6)
                                        .background(KTMColors.orange)
                                        .clipShape(KTMCutCornerShape(cutSize: 4))
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}

// ─── Step 4: Ready to Ride Subview ───────────────────────────────────
struct ReadyToRideStepView: View {
    let onStart: () -> Void
    
    var body: some View {
        VStack(spacing: 24) {
            ZStack {
                Circle()
                    .fill(KTMColors.success.opacity(0.15))
                    .frame(width: 88, height: 88)
                
                Image(systemName: "flag.checkered.circle.fill")
                    .foregroundColor(KTMColors.success)
                    .font(.system(size: 48))
            }
            
            VStack(spacing: 8) {
                Text(KTMString("guide_ready_title"))
                    .font(KTMFonts.titleLarge(size: 24))
                    .foregroundColor(KTMColors.textPrimary)
                    .tracking(2.0)
                
                Text(KTMString("guide_ready_sub"))
                    .font(KTMFonts.bodyRegular(size: 14))
                    .foregroundColor(KTMColors.textSecondary)
                    .multilineTextAlignment(.center)
                    .lineSpacing(4)
            }
            
            KTMButton(text: KTMString("guide_start_riding_btn"), icon: "arrow.right.circle.fill") {
                onStart()
            }
            .padding(.top, 8)
        }
        .padding(.vertical, 16)
    }
}

// ─── Dialog Wrapper Container ─────────────────────────────────────────
struct SetupGuideDialog: View {
    var initialSectionIndex: Int = 0
    let onDismiss: () -> Void
    @ObservedObject private var langManager = LanguageManager.shared
    
    var body: some View {
        ZStack {
            Color.black.opacity(0.85)
                .edgesIgnoringSafeArea(.all)
            
            SetupGuideView(onDismiss: onDismiss)
                .background(KTMColors.darkGray)
                .clipShape(KTMCutCornerShape(cutSize: 20, topLeading: false, topTrailing: true, bottomLeading: true, bottomTrailing: false))
                .overlay(
                    KTMCutCornerShape(cutSize: 20, topLeading: false, topTrailing: true, bottomLeading: true, bottomTrailing: false)
                        .stroke(KTMColors.orange, lineWidth: 2)
                )
                .padding(.horizontal, 20)
                .padding(.vertical, 36)
        }
        .id(langManager.currentLanguage)
        .transition(.asymmetric(insertion: .scale(scale: 0.95).combined(with: .opacity), removal: .opacity))
    }
}
