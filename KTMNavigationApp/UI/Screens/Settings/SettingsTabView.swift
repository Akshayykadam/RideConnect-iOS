import SwiftUI
import UserNotifications

struct SettingsTabView: View {
    @AppStorage("ble_auto_reconnect") private var autoReconnect = true
    @AppStorage("use_metric") private var useMetric = true
    @AppStorage("ktm_selected_bike") private var selectedBike = "DUKE_390"
    @AppStorage("isTelemetryEnabled") private var isTelemetryEnabled = false
    @AppStorage("preferred_nav_provider") private var preferredProvider = "AUTO_DETECT"
    
    @State private var showBikeDialog = false
    @State private var showProviderDialog = false
    @State private var showResetAlert = false
    @State private var showFaqDialog = false
    @State private var showSetupGuide = false
    @State private var notificationsEnabled = false
    
    @State private var checkingForUpdates = false
    @State private var showUpdateAlert = false
    @State private var updateAlertMessage = ""
    
    @ObservedObject private var logCollector = KTMLogCollector.shared
    
    var body: some View {
        ZStack {
            KTMColors.black.edgesIgnoringSafeArea(.all)
                
                ScrollView {
                    VStack(alignment: .leading, spacing: 24) {
                        // ─── Header Title ─────────────────────────────────────────
                        VStack(alignment: .leading, spacing: 4) {
                            Text("SETTINGS")
                                .font(KTMFonts.titleLarge(size: 24))
                                .foregroundColor(KTMColors.textPrimary)
                                .tracking(1.5)
                            
                            Text("Configure Bluetooth, units, and companion telemetry.")
                                .font(KTMFonts.bodyRegular(size: 13))
                                .foregroundColor(KTMColors.textSecondary)
                        }
                        .padding(.horizontal, 24)
                        .padding(.top, 16)
                        
                        // Technical Separator
                        Rectangle()
                            .fill(
                                LinearGradient(
                                    colors: [.clear, KTMColors.surfaceHighlight, .clear],
                                    startPoint: .leading, endPoint: .trailing
                                )
                            )
                            .frame(height: 1)
                            .padding(.horizontal, 24)
                        
                        // ─── Bluetooth Section ────────────────────────────────────
                        SettingsSection(title: "BLUETOOTH") {
                            SettingsToggleRow(iconName: "bluetooth", title: "Auto Reconnect", subtitle: "Automatically reconnect on disconnect", isOn: $autoReconnect)
                        }
                        
                        // ─── Navigation Section ───────────────────────────────────
                        SettingsSection(title: "NAVIGATION") {
                            let providerSubtitle = getProviderSubtitle()
                            SettingsItemRow(iconName: "map", title: "Preferred Provider", subtitle: providerSubtitle) {
                                withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) {
                                    showProviderDialog = true
                                }
                            }
                            
                            SettingsToggleRow(iconName: "ruler", title: "Metric Units", subtitle: useMetric ? "Using kilometers/meters/°C" : "Using miles/feet/°F", isOn: $useMetric)
                            
                            SettingsItemRow(iconName: "bell", title: "Notification Access", subtitle: notificationsEnabled ? "Access granted" : "Tap to grant access (required)") {
                                if !notificationsEnabled {
                                    requestNotificationPermission()
                                }
                            }
                        }
                        
                        // ─── Motorcycle Section ───────────────────────────────────
                        let bike = getBikeDetails(for: selectedBike)
                        SettingsSection(title: "MOTORCYCLE") {
                            SettingsItemRow(iconName: "motorcycle", title: bike.displayName, subtitle: bike.category) {
                                withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) {
                                    showBikeDialog = true
                                }
                            }
                        }
                        
                        // Vehicle Telemetry toggle hidden for now while telemetry remains in experimental phase
                        // ─── About Section ────────────────────────────────────────
                        SettingsSection(title: "ABOUT") {
                            SettingsItemRow(iconName: "info.circle", title: "iOS Setup Guide", subtitle: "4-step minimal iOS setup walkthrough") {
                                withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) {
                                    showSetupGuide = true
                                }
                            }
                            
                            SettingsItemRow(iconName: "questionmark.circle", title: "Help & Support", subtitle: "FAQ and troubleshooting details") {
                                withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) {
                                    showFaqDialog = true
                                }
                            }
                        }
                        
                        // Diagnostics section hidden for production build
                        /*
                        // ─── Diagnostics Section ──────────────────────────────────
                        SettingsSection(title: "DIAGNOSTICS") {
                            SettingsItemRow(iconName: "ladybug", title: "Log Entries", subtitle: "\(logCollector.logCount) entries captured") {
                                logCollector.add("Manually checked diagnostic log counts: \(logCollector.logCount)")
                            }
                            
                            VStack(spacing: 12) {
                                KTMButton(text: "SEND LOG", icon: "envelope.fill") {
                                    _ = logCollector.sendLog()
                                }
                                
                                KTMButton(text: "CLEAR LOGS", icon: "trash", outlined: true) {
                                    logCollector.clearLogs()
                                    logCollector.add("Cleared log entries history")
                                }
                                
                                KTMButton(text: "CLEAR PERSISTED BLE KEYS", icon: "key", outlined: true) {
                                    showResetAlert = true
                                }
                                
                                Text("Support: asksoftlabs@gmail.com")
                                    .font(KTMFonts.bodyRegular(size: 11))
                                    .foregroundColor(KTMColors.textTertiary)
                                    .padding(.top, 4)
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 12)
                        }
                        */
                        
                        // Footer
                        VStack(alignment: .center, spacing: 6) {
                            KTMImage.appLogo()
                                .frame(height: 36)
                                .opacity(0.6)
                            
                            Text("Developed by Akshay Kadam")
                                .font(KTMFonts.bodyRegular(size: 12))
                                .foregroundColor(KTMColors.textTertiary)
                            Text("Contact: asksoftlabs@gmail.com")
                                .font(KTMFonts.labelSmall(size: 11))
                                .foregroundColor(KTMColors.textTertiary.opacity(0.8))
                            Text("v1.0.0 (Native iOS)")
                                .font(KTMFonts.labelSmall(size: 10))
                                .foregroundColor(KTMColors.textTertiary.opacity(0.6))
                        }
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.vertical, 16)
                        
                        Spacer().frame(height: 56)
                    }
                }
                
                // ─── Select Motorcycle Dialog popup ──────────────────────────────
                if showBikeDialog {
                    ZStack {
                        Color.black.opacity(0.8)
                            .edgesIgnoringSafeArea(.all)
                            .onTapGesture {
                                withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) {
                                    showBikeDialog = false
                                }
                            }
                        
                        VStack(spacing: 16) {
                            Text("SELECT MOTORCYCLE")
                                .font(KTMFonts.titleLarge(size: 18))
                                .foregroundColor(KTMColors.orange)
                                .tracking(1.5)
                            
                            VStack(spacing: 0) {
                                BikeRadioOption(label: "KTM Duke 390", id: "DUKE_390")
                                BikeRadioOption(label: "KTM 390 Adventure", id: "ADVENTURE_390")
                                BikeRadioOption(label: "KTM Duke 250", id: "DUKE_250")
                                BikeRadioOption(label: "KTM 250 Adventure", id: "ADVENTURE_250")
                            }
                            
                            KTMButton(text: "CANCEL", outlined: true) {
                                withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) {
                                    showBikeDialog = false
                                }
                            }
                        }
                        .padding(.all, 24)
                        .background(KTMColors.darkGray)
                        .clipShape(KTMCutCornerShape(cutSize: 20, topLeading: false, topTrailing: true, bottomLeading: true, bottomTrailing: false))
                        .overlay(
                            KTMCutCornerShape(cutSize: 20, topLeading: false, topTrailing: true, bottomLeading: true, bottomTrailing: false)
                                .stroke(KTMColors.orange.opacity(0.5), lineWidth: 2)
                        )
                        .padding(.horizontal, 24)
                    }
                    .transition(.asymmetric(insertion: .scale(scale: 0.95).combined(with: .opacity), removal: .opacity))
                }
                
                // ─── Select Preferred Provider Dialog popup ──────────────────────
                if showProviderDialog {
                    ZStack {
                        Color.black.opacity(0.8)
                            .edgesIgnoringSafeArea(.all)
                            .onTapGesture {
                                withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) {
                                    showProviderDialog = false
                                }
                            }
                        
                        VStack(spacing: 12) {
                            Text("SELECT PREFERRED PROVIDER")
                                .font(KTMFonts.titleLarge(size: 16))
                                .foregroundColor(KTMColors.orange)
                                .tracking(1.5)
                                .padding(.bottom, 8)
                            
                            ScrollView {
                                VStack(spacing: 0) {
                                    ProviderRadioOption(label: "Auto-Detect", id: "AUTO_DETECT")
                                    ProviderRadioOption(label: "Google Maps", id: "GOOGLE_MAPS")
                                    ProviderRadioOption(label: "Organic Maps", id: "ORGANIC_MAPS")
                                    ProviderRadioOption(label: "Waze", id: "WAZE")
                                    ProviderRadioOption(label: "Kurviger", id: "KURVIGER")
                                    ProviderRadioOption(label: "OsmAnd (OSM / OSM+)", id: "OSMAND")
                                    ProviderRadioOption(label: "Calimoto", id: "CALIMOTO")
                                }
                            }
                            .frame(maxHeight: 280)
                            
                            KTMButton(text: "CANCEL", outlined: true) {
                                withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) {
                                    showProviderDialog = false
                                }
                            }
                        }
                        .padding(.all, 24)
                        .background(KTMColors.darkGray)
                        .clipShape(KTMCutCornerShape(cutSize: 20, topLeading: false, topTrailing: true, bottomLeading: true, bottomTrailing: false))
                        .overlay(
                            KTMCutCornerShape(cutSize: 20, topLeading: false, topTrailing: true, bottomLeading: true, bottomTrailing: false)
                                .stroke(KTMColors.orange.opacity(0.5), lineWidth: 2)
                        )
                        .padding(.horizontal, 24)
                    }
                    .transition(.asymmetric(insertion: .scale(scale: 0.95).combined(with: .opacity), removal: .opacity))
                }
                
                // ─── FAQ & Troubleshooting Dialog popup ──────────────────────────
                if showFaqDialog {
                    ZStack {
                        Color.black.opacity(0.8)
                            .edgesIgnoringSafeArea(.all)
                            .onTapGesture {
                                withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) {
                                    showFaqDialog = false
                                }
                            }
                        
                        VStack(spacing: 16) {
                            Text("FAQ & TROUBLESHOOTING")
                                .font(KTMFonts.titleLarge(size: 18))
                                .foregroundColor(KTMColors.orange)
                                .tracking(1.5)
                            
                            ScrollView {
                                VStack(alignment: .leading, spacing: 14) {
                                    FaqItem(q: "Bike doesn't connect?", a: "Ensure your dashboard is on and Bluetooth is enabled on your phone. If connection issues persist, try 'Clear Persisted BLE Keys' to reset.")
                                    
                                    FaqItem(q: "No navigation instructions?", a: "Ensure your preferred navigation app is actively navigating and KTM companion is running.")
                                    
                                    FaqItem(q: "Compass values are wrong?", a: "Calibrate your phone compass sensor by rotating your device in a figure-8 shape.")
                                }
                             }
                            .frame(maxHeight: 250)
                            
                            KTMButton(text: "CLOSE") {
                                withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) {
                                    showFaqDialog = false
                                }
                            }
                        }
                        .padding(.horizontal, 24)
                    }
                    .transition(.asymmetric(insertion: .scale(scale: 0.95).combined(with: .opacity), removal: .opacity))
                }
                
                // ─── Setup Guide Dialog popup ───────────────────────────────────
                if showSetupGuide {
                    SetupGuideDialog(initialSectionIndex: 0) {
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) {
                            showSetupGuide = false
                        }
                    }
                }
                
                // ─── Loading Overlay ─────────────────────────────────────────────
                if checkingForUpdates {
                    ZStack {
                        Color.black.opacity(0.6)
                            .edgesIgnoringSafeArea(.all)
                        
                        VStack(spacing: 16) {
                            ProgressView()
                                .tint(KTMColors.orange)
                                .scaleEffect(1.5)
                            Text("Checking for updates...")
                                .font(KTMFonts.bodyMedium(size: 15))
                                .foregroundColor(KTMColors.textPrimary)
                        }
                        .padding(.all, 24)
                        .background(KTMColors.darkGray)
                        .clipShape(KTMCutCornerShape(cutSize: 12))
                        .overlay(
                            KTMCutCornerShape(cutSize: 12)
                                .stroke(KTMColors.surfaceHighlight, lineWidth: 1)
                        )
                    }
                    .transition(.opacity)
                }
            }
            .navigationBarHidden(true)
            .onAppear {
                isTelemetryEnabled = false
                checkNotificationPermission()
            }
            .alert(isPresented: $showResetAlert) {
                Alert(
                    title: Text("Clear BLE Keys"),
                    message: Text("Are you sure you want to clear stored pairing keys? You will need to pair with your KTM dashboard again."),
                    primaryButton: .destructive(Text("Clear")) {
                        AESChallengeAuth.shared.clearCredentials()
                        logCollector.add("Diagnostics: Cleared stored pairing keys & active authentication tokens")
                    },
                    secondaryButton: .cancel()
                )
            }
            .alert(isPresented: $showUpdateAlert) {
                Alert(
                    title: Text("Software Update"),
                    message: Text(updateAlertMessage),
                    dismissButton: .default(Text("OK"))
                )
            }
    }
    
    // Sub-component for Settings Section
    @ViewBuilder
    private func SettingsSection<Content: View>(title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            // Header
            Text(title.uppercased())
                .font(KTMFonts.titleLarge(size: 12))
                .foregroundColor(KTMColors.orange)
                .tracking(2.0)
                .padding(.horizontal, 28)
            
            // Section Card box
            VStack(spacing: 0) {
                content()
            }
            .padding(.all, 4)
            .background(KTMColors.darkGray)
            .clipShape(KTMCutCornerShape(cutSize: 16, topLeading: false, topTrailing: true, bottomLeading: true, bottomTrailing: false))
            .overlay(
                KTMCutCornerShape(cutSize: 16, topLeading: false, topTrailing: true, bottomLeading: true, bottomTrailing: false)
                    .stroke(KTMColors.surfaceHighlight, lineWidth: 1)
            )
            .padding(.horizontal, 24)
        }
    }
    
    // Sub-component for Toggle Row
    @ViewBuilder
    private func SettingsToggleRow(iconName: String, title: String, subtitle: String, isOn: Binding<Bool>) -> some View {
        HStack(spacing: 16) {
            ZStack {
                KTMCutCornerShape(cutSize: 6, topLeading: false, topTrailing: true, bottomLeading: true, bottomTrailing: false)
                    .stroke(KTMColors.surfaceHighlight, lineWidth: 1)
                    .background(KTMColors.black)
                    .frame(width: 40, height: 40)
                
                if iconName == "bluetooth" {
                    KTMBluetoothIcon()
                        .foregroundColor(KTMColors.orangeLight)
                        .frame(width: 16, height: 18)
                } else {
                    Image(systemName: iconName)
                        .foregroundColor(KTMColors.orangeLight)
                        .font(.system(size: 16, weight: .bold))
                }
            }
            
            VStack(alignment: .leading, spacing: 2) {
                Text(title.uppercased())
                    .font(KTMFonts.titleLarge(size: 14))
                    .foregroundColor(KTMColors.textPrimary)
                    .tracking(0.5)
                Text(subtitle)
                    .font(KTMFonts.bodyRegular(size: 12))
                    .foregroundColor(KTMColors.textTertiary)
            }
            Spacer()
            
            Toggle("", isOn: isOn)
                .labelsHidden()
                .tint(KTMColors.orange)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
    }
    
    // Sub-component for Settings Item Row
    @ViewBuilder
    private func SettingsItemRow(iconName: String, title: String, subtitle: String, action: @escaping () -> Void) -> some View {
        KTMTactileButton(action: action) {
            HStack(spacing: 16) {
                ZStack {
                    KTMCutCornerShape(cutSize: 6, topLeading: false, topTrailing: true, bottomLeading: true, bottomTrailing: false)
                        .stroke(KTMColors.surfaceHighlight, lineWidth: 1)
                        .background(KTMColors.black)
                        .frame(width: 40, height: 40)
                    
                    if iconName == "bluetooth" {
                        KTMBluetoothIcon()
                            .foregroundColor(KTMColors.orangeLight)
                            .frame(width: 16, height: 18)
                    } else {
                        Image(systemName: iconName)
                            .foregroundColor(KTMColors.orangeLight)
                            .font(.system(size: 16, weight: .bold))
                    }
                }
                
                VStack(alignment: .leading, spacing: 2) {
                    Text(title.uppercased())
                        .font(KTMFonts.titleLarge(size: 14))
                        .foregroundColor(KTMColors.textPrimary)
                        .tracking(0.5)
                    Text(subtitle)
                        .font(KTMFonts.bodyRegular(size: 12))
                        .foregroundColor(KTMColors.textTertiary)
                }
                Spacer()
                
                Image(systemName: "chevron.right")
                    .foregroundColor(KTMColors.textTertiary)
                    .font(.system(size: 14, weight: .bold))
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 14)
            .contentShape(Rectangle())
        }
    }
    
    // Motorcycle Selector Radio Option Row
    @ViewBuilder
    private func BikeRadioOption(label: String, id: String) -> some View {
        let isSelected = selectedBike == id
        KTMTactileButton(action: {
            withAnimation(.spring(response: 0.25, dampingFraction: 0.75)) {
                selectedBike = id
                showBikeDialog = false
                logCollector.add("Selected motorcycle changed to: \(label)")
            }
        }) {
            HStack(spacing: 14) {
                Image(systemName: isSelected ? "largecircle.fill.circle" : "circle")
                    .foregroundColor(isSelected ? KTMColors.orange : KTMColors.textSecondary)
                    .font(.system(size: 20))
                
                Text(label)
                    .font(KTMFonts.bodyMedium(size: 16))
                    .foregroundColor(KTMColors.textPrimary)
                Spacer()
            }
            .padding(.vertical, 12)
            .contentShape(Rectangle())
        }
    }
    
    // Preferred Provider Radio Option Row
    @ViewBuilder
    private func ProviderRadioOption(label: String, id: String) -> some View {
        let isSelected = preferredProvider == id
        KTMTactileButton(action: {
            withAnimation(.spring(response: 0.25, dampingFraction: 0.75)) {
                preferredProvider = id
                showProviderDialog = false
                logCollector.add("Preferred navigation provider changed to: \(label)")
            }
        }) {
            HStack(spacing: 14) {
                Image(systemName: isSelected ? "largecircle.fill.circle" : "circle")
                    .foregroundColor(isSelected ? KTMColors.orange : KTMColors.textSecondary)
                    .font(.system(size: 20))
                
                Text(label)
                    .font(KTMFonts.bodyMedium(size: 16))
                    .foregroundColor(KTMColors.textPrimary)
                Spacer()
            }
            .padding(.vertical, 12)
            .contentShape(Rectangle())
        }
    }
    
    // Faq item Row
    @ViewBuilder
    private func FaqItem(q: String, a: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Q: \(q)")
                .font(KTMFonts.bodyBold(size: 14))
                .foregroundColor(KTMColors.orange)
            Text("A: \(a)")
                .font(KTMFonts.bodyRegular(size: 13))
                .foregroundColor(KTMColors.textSecondary)
                .lineSpacing(2)
        }
    }
    
    // Helper to fetch details about motorcycle models
    private func getBikeDetails(for id: String) -> BikeDetails {
        switch id {
        case "ADVENTURE_390":
            return BikeDetails(displayName: "KTM 390 Adventure", category: "Adventure tourer (390cc)")
        case "DUKE_250":
            return BikeDetails(displayName: "KTM Duke 250", category: "Naked streetfighter (250cc)")
        case "ADVENTURE_250":
            return BikeDetails(displayName: "KTM 250 Adventure", category: "Adventure tourer (250cc)")
        default:
            return BikeDetails(displayName: "KTM Duke 390", category: "Naked streetfighter (390cc)")
        }
    }
    
    private struct BikeDetails {
        let displayName: String
        let category: String
    }
    
    private func getProviderSubtitle() -> String {
        switch preferredProvider {
        case "GOOGLE_MAPS": return "Google Maps"
        case "ORGANIC_MAPS": return "Organic Maps"
        case "WAZE": return "Waze"
        case "KURVIGER": return "Kurviger"
        case "OSMAND": return "OsmAnd (OSM / OSM+)"
        case "CALIMOTO": return "Calimoto"
        default: return "Auto-Detect"
        }
    }
    
    private func checkNotificationPermission() {
        UNUserNotificationCenter.current().getNotificationSettings { settings in
            DispatchQueue.main.async {
                self.notificationsEnabled = (settings.authorizationStatus == .authorized)
            }
        }
    }
    
    private func requestNotificationPermission() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .badge, .sound]) { granted, _ in
            DispatchQueue.main.async {
                self.notificationsEnabled = granted
                if granted {
                    logCollector.add("User granted notification listener access permissions")
                } else {
                    logCollector.add("User denied notification permissions request")
                }
            }
        }
    }
    
    private func checkForUpdates() {
        withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) {
            checkingForUpdates = true
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) {
                checkingForUpdates = false
            }
            updateAlertMessage = "App is up to date (v1.0.0)"
            showUpdateAlert = true
            logCollector.add("Updates check finished: KTM companion app is fully updated (v1.0.0)")
        }
    }
    
    private func shareApp() {
        guard let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
              let rootVC = windowScene.windows.first?.rootViewController else {
            return
        }
        
        let text = "Get KTM RideConnect: the ultimate companion app for your motorcycle! https://ktm.com"
        let activityVC = UIActivityViewController(activityItems: [text], applicationActivities: nil)
        
        if let popover = activityVC.popoverPresentationController {
            popover.sourceView = rootVC.view
            popover.sourceRect = CGRect(x: rootVC.view.bounds.midX, y: rootVC.view.bounds.midY, width: 0, height: 0)
            popover.permittedArrowDirections = []
        }
        
        rootVC.present(activityVC, animated: true, completion: nil)
        logCollector.add("Triggered system share sheet activity for companion app link")
    }
}
