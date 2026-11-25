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
            VStack(spacing: 10) {
                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(KTMString("guide_main_title"))
                            .font(.system(size: 15, weight: .bold))
                            .foregroundColor(KTMColors.textPrimary)
                            .tracking(1.0)
                        
                        Text(stepSubtitle(for: currentStep))
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(KTMColors.orange)
                            .tracking(0.6)
                    }
                    Spacer()
                    
                    Text("\(currentStep + 1)/\(totalSteps)")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(KTMColors.textSecondary)
                    
                    Button(action: {
                        KTMHaptics.light()
                        onDismiss()
                    }) {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 20))
                            .foregroundColor(Color.white.opacity(0.4))
                    }
                    .padding(.leading, 8)
                }
                
                // 4-Segment Progress Bar
                HStack(spacing: 6) {
                    ForEach(0..<totalSteps, id: \.self) { idx in
                        Capsule()
                            .fill(idx <= currentStep ? KTMColors.orange : Color.white.opacity(0.12))
                            .frame(height: 3)
                    }
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 16)
            .padding(.bottom, 12)
            
            Divider().background(Color.white.opacity(0.08))
            
            // ─── Step Content Area (Smooth Paging TabView) ───────────────
            TabView(selection: $currentStep) {
                ScrollView(showsIndicators: false) {
                    WelcomeStepView()
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                }
                .tag(0)
                
                ScrollView(showsIndicators: false) {
                    PermissionsStepView(
                        locationGranted: $locationPermissionGranted,
                        notificationGranted: $notificationPermissionGranted,
                        onRequestPermissions: requestPermissions
                    )
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                }
                .tag(1)
                
                ScrollView(showsIndicators: false) {
                    ConnectTftStepView(viewModel: connectionViewModel)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                }
                .tag(2)
                
                ScrollView(showsIndicators: false) {
                    ReadyToRideStepView(onStart: {
                        KTMHaptics.success()
                        onDismiss()
                    })
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                }
                .tag(3)
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .animation(.easeInOut(duration: 0.25), value: currentStep)
            
            Divider().background(Color.white.opacity(0.08))
            
            // ─── Navigation Controls Bar ─────────────────────────────────
            HStack(spacing: 12) {
                if currentStep > 0 && currentStep < 3 {
                    Button(action: {
                        KTMHaptics.light()
                        withAnimation(.easeInOut(duration: 0.25)) {
                            currentStep -= 1
                        }
                    }) {
                        Text(KTMString("guide_prev_btn"))
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(KTMColors.textPrimary)
                            .padding(.vertical, 11)
                            .frame(maxWidth: .infinity)
                            .background(Color.white.opacity(0.1))
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                }
                
                Button(action: {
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
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(.black)
                        .padding(.vertical, 11)
                        .frame(maxWidth: .infinity)
                        .background(
                            LinearGradient(
                                colors: [KTMColors.orange, Color(red: 1.0, green: 0.35, blue: 0.0)],
                                startPoint: .leading, endPoint: .trailing
                            )
                        )
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .shadow(color: KTMColors.orange.opacity(0.35), radius: 6, x: 0, y: 3)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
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
        VStack(spacing: 14) {
            ZStack {
                Circle()
                    .fill(KTMColors.orange.opacity(0.12))
                    .frame(width: 64, height: 64)
                
                KTMImage.appLogo()
                    .frame(width: 40, height: 40)
            }
            .padding(.top, 4)
            
            VStack(spacing: 4) {
                Text(KTMString("guide_welcome_title"))
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(KTMColors.textPrimary)
                    .tracking(0.5)
                
                Text(KTMString("guide_welcome_sub"))
                    .font(.system(size: 12, weight: .regular))
                    .foregroundColor(KTMColors.textSecondary)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
            }
            
            VStack(spacing: 8) {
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
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(KTMColors.orange.opacity(0.14))
                    .frame(width: 32, height: 32)
                Image(systemName: icon)
                    .foregroundColor(KTMColors.orange)
                    .font(.system(size: 14, weight: .bold))
            }
            
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(KTMColors.textPrimary)
                Text(desc)
                    .font(.system(size: 10, weight: .regular))
                    .foregroundColor(KTMColors.textSecondary)
                    .lineLimit(1)
            }
            Spacer()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.white.opacity(0.04))
        )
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
            Color.black.opacity(0.7)
                .edgesIgnoringSafeArea(.all)
                .onTapGesture {
                    onDismiss()
                }
            
            SetupGuideView(onDismiss: onDismiss)
                .background(
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .fill(Color(red: 0.10, green: 0.11, blue: 0.14).opacity(0.98))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .stroke(KTMColors.orange.opacity(0.35), lineWidth: 1.5)
                )
                .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                .shadow(color: Color.black.opacity(0.6), radius: 24, x: 0, y: 12)
                .frame(maxHeight: 520)
                .padding(.horizontal, 20)
                .padding(.bottom, 70) // Leaves generous space above the floating bottom navigation bar
        }
        .id(langManager.currentLanguage)
        .transition(.asymmetric(insertion: .scale(scale: 0.96).combined(with: .opacity), removal: .opacity))
    }
}
