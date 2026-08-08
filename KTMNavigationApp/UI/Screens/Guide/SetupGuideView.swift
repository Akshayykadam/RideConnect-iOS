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
                        Text("RIDECONNECT SETUP")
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
            
            // ─── Step Content Area ───────────────────────────────────────
            ScrollView {
                VStack(spacing: 24) {
                    switch currentStep {
                    case 0:
                        // Step 1: Welcome
                        WelcomeStepView()
                    case 1:
                        // Step 2: Permissions
                        PermissionsStepView(
                            locationGranted: $locationPermissionGranted,
                            notificationGranted: $notificationPermissionGranted,
                            onRequestPermissions: requestPermissions
                        )
                    case 2:
                        // Step 3: Connect to KTM TFT
                        ConnectTftStepView(viewModel: connectionViewModel)
                    case 3:
                        // Step 4: Ready to Ride
                        ReadyToRideStepView(onStart: {
                            KTMHaptics.success()
                            onDismiss()
                        })
                    default:
                        EmptyView()
                    }
                }
                .padding(.all, 20)
            }
            
            Divider().background(KTMColors.surfaceHighlight)
            
            // ─── Navigation Controls Bar ─────────────────────────────────
            HStack(spacing: 12) {
                if currentStep > 0 && currentStep < 3 {
                    KTMTactileButton(action: {
                        KTMHaptics.light()
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) {
                            currentStep -= 1
                        }
                    }) {
                        Text("PREVIOUS")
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
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) {
                            currentStep += 1
                        }
                    } else {
                        onDismiss()
                    }
                }) {
                    Text(currentStep == 0 ? "GET STARTED" : (currentStep == 3 ? "START RIDING" : "NEXT STEP"))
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
        case 0: return "WELCOME TO RIDECONNECT"
        case 1: return "STEP 1: REQUIRED PERMISSIONS"
        case 2: return "STEP 2: CONNECT KTM TFT"
        case 3: return "STEP 3: READY TO RIDE"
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
                Text("Your KTM Companion")
                    .font(KTMFonts.titleLarge(size: 22))
                    .foregroundColor(KTMColors.textPrimary)
                
                Text("Connect your iPhone to your KTM motorcycle dashboard for seamless turn-by-turn navigation and GPS ride tracking.")
                    .font(KTMFonts.bodyRegular(size: 14))
                    .foregroundColor(KTMColors.textSecondary)
                    .multilineTextAlignment(.center)
                    .lineSpacing(4)
            }
            
            VStack(spacing: 10) {
                FeatureHighlightRow(icon: "location.fill", title: "Turn-by-Turn Navigation", desc: "Streams turn icons, distance, & ETA to TFT screen")
                FeatureHighlightRow(icon: "clock.arrow.circlepath", title: "GPS Ride Tracking", desc: "Logs ride tracks, distance, duration, & elevation stats")
                FeatureHighlightRow(icon: "map.fill", title: "GPX Route Import", desc: "Import offline GPX maps & track motorcycle rides")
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
                Text("Required Permissions")
                    .font(KTMFonts.titleLarge(size: 20))
                    .foregroundColor(KTMColors.textPrimary)
                
                Text("Grant location and notification permissions so RideConnect can calculate route guidance and log ride telemetry.")
                    .font(KTMFonts.bodyRegular(size: 14))
                    .foregroundColor(KTMColors.textSecondary)
                    .multilineTextAlignment(.center)
                    .lineSpacing(4)
            }
            
            VStack(spacing: 12) {
                PermissionRow(
                    icon: "location.fill",
                    title: "Location Access",
                    desc: "Calculates turn-by-turn navigation steps & records GPS tracks.",
                    isGranted: locationGranted
                )
                
                PermissionRow(
                    icon: "bell.fill",
                    title: "Notifications",
                    desc: "Sends navigation arrival alerts & trip summaries.",
                    isGranted: notificationGranted
                )
            }
            
            KTMButton(text: "GRANT PERMISSIONS", icon: "shield.fill") {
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
                Text("Connect Your Motorcycle")
                    .font(KTMFonts.titleLarge(size: 20))
                    .foregroundColor(KTMColors.textPrimary)
                
                Text("Turn your motorcycle ignition switch ON and tap start scanning to discover and pair your TFT dashboard.")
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
                        Text("Status: \(viewModel.connectionState.displayName.uppercased())")
                            .font(KTMFonts.bodyBold(size: 13))
                            .foregroundColor(statusColor)
                        
                        Text(isConnected ? "Dashboard connected & authenticated" : (viewModel.isScanning ? "Scanning for nearby KTM screens..." : "Tap scan below to search"))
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
                        Text(viewModel.isScanning ? "STOP SCANNING" : "START SCANNING FOR BIKE")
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
                                    Text("CONNECT")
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
                Text("READY TO RACE")
                    .font(KTMFonts.titleLarge(size: 24))
                    .foregroundColor(KTMColors.textPrimary)
                    .tracking(2.0)
                
                Text("Setup complete! Search for destinations to stream turn-by-turn navigation or track your motorcycle rides.")
                    .font(KTMFonts.bodyRegular(size: 14))
                    .foregroundColor(KTMColors.textSecondary)
                    .multilineTextAlignment(.center)
                    .lineSpacing(4)
            }
            
            KTMButton(text: "START RIDING NOW", icon: "arrow.right.circle.fill") {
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
        .transition(.asymmetric(insertion: .scale(scale: 0.95).combined(with: .opacity), removal: .opacity))
    }
}
