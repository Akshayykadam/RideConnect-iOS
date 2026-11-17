import SwiftUI
import UserNotifications

struct SettingsTabView: View {
    @AppStorage("ble_auto_reconnect") private var autoReconnect = true
    @AppStorage("use_metric") private var useMetric = true
    @AppStorage("voice_guidance_enabled") private var isVoiceEnabled = true
    @AppStorage("map_appearance_dark") private var isMapDark = true
    @AppStorage("enable_nav_simulator") private var isSimulatorEnabled = false
    @AppStorage("invert_turn_icons") private var invertTurnIcons = false
    @AppStorage("ktm_selected_bike") private var selectedBike = "DUKE_390"
    @AppStorage("isTelemetryEnabled") private var isTelemetryEnabled = false
    
    @ObservedObject private var parkedManager = ParkedLocationManager.shared
    
    @State private var showBikeDialog = false
    @State private var showResetAlert = false
    @State private var showFaqDialog = false
    @State private var showSetupGuide = false
    @State private var showLanguageDialog = false
    
    @State private var checkingForUpdates = false
    @State private var showUpdateAlert = false
    @State private var updateAlertMessage = ""
    
    @ObservedObject private var logCollector = KTMLogCollector.shared
    @ObservedObject private var langManager = LanguageManager.shared
    
    var body: some View {
        ZStack {
            KTMColors.black.edgesIgnoringSafeArea(.all)
                
                ScrollView {
                    VStack(alignment: .leading, spacing: 24) {
                        // ─── Header Title ─────────────────────────────────────────
                        VStack(alignment: .leading, spacing: 4) {
                            Text(KTMString("settings_title"))
                                .font(KTMFonts.titleLarge(size: 24))
                                .foregroundColor(KTMColors.textPrimary)
                                .tracking(1.5)
                            
                            Text(KTMString("settings_sub"))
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
                        
                        // ─── Localization Section ─────────────────────────────────
                        SettingsSection(title: KTMString("settings_section_localization")) {
                            SettingsItemRow(
                                iconName: "globe",
                                title: KTMString("settings_language_title"),
                                subtitle: "\(langManager.currentOption.flag)  \(langManager.currentOption.displayName) (\(langManager.currentOption.englishName))"
                            ) {
                                withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) {
                                    showLanguageDialog = true
                                }
                            }
                        }
                        
                        // ─── Bluetooth Section ────────────────────────────────────
                        SettingsSection(title: KTMString("settings_section_bluetooth")) {
                            SettingsToggleRow(iconName: "bluetooth", title: KTMString("settings_auto_reconnect"), subtitle: KTMString("settings_auto_reconnect_sub"), isOn: $autoReconnect)
                        }
                        
                        // ─── Navigation Section ───────────────────────────────────
                        SettingsSection(title: KTMString("settings_section_navigation")) {
                            SettingsToggleRow(iconName: "speaker.wave.2.fill", title: KTMString("settings_voice_guidance"), subtitle: isVoiceEnabled ? KTMString("settings_voice_guidance_on") : KTMString("settings_voice_guidance_off"), isOn: $isVoiceEnabled)
                            SettingsToggleRow(iconName: "moon.fill", title: KTMString("settings_map_dark_mode"), subtitle: isMapDark ? KTMString("settings_map_dark_on") : KTMString("settings_map_dark_off"), isOn: $isMapDark)
                            SettingsToggleRow(iconName: "ruler", title: KTMString("settings_metric_units"), subtitle: useMetric ? KTMString("settings_metric_on") : KTMString("settings_metric_off"), isOn: $useMetric)
                            SettingsToggleRow(iconName: "arrow.left.arrow.right", title: "Invert Turn Directions (TFT 4.1)", subtitle: invertTurnIcons ? "Left/Right inverted for TFT SW 4.1 / Gen 2" : "Standard orientation (V3 / Gen 3)", isOn: $invertTurnIcons)
                        }
                        
                        // ─── Motorcycle Section ───────────────────────────────────
                        let bike = getBikeDetails(for: selectedBike)
                        SettingsSection(title: KTMString("settings_section_motorcycle")) {
                            SettingsItemRow(iconName: "motorcycle", title: bike.displayName, subtitle: bike.category) {
                                withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) {
                                    showBikeDialog = true
                                }
                            }
                            
                            if let parked = parkedManager.parkedLocation {
                                SettingsItemRow(iconName: "trash", title: KTMString("settings_clear_parked"), subtitle: parked.address) {
                                    parkedManager.clearParkedLocation()
                                }
                            }
                        }
                        
                        // ─── About Section ────────────────────────────────────────
                        SettingsSection(title: KTMString("settings_section_about")) {
                            SettingsItemRow(iconName: "safari.fill", title: KTMString("settings_guided_tour"), subtitle: KTMString("settings_guided_tour_sub")) {
                                FtueManager.shared.resetTour()
                            }
                            
                            SettingsItemRow(iconName: "info.circle", title: KTMString("settings_setup_guide_title"), subtitle: KTMString("settings_setup_guide_sub")) {
                                withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) {
                                    showSetupGuide = true
                                }
                            }
                            
                            SettingsItemRow(iconName: "questionmark.circle", title: KTMString("settings_help_support"), subtitle: KTMString("settings_help_support_sub")) {
                                withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) {
                                    showFaqDialog = true
                                }
                            }
                        }
                        
                        // ─── Developer Mode Section ───────────────────────────────
                        SettingsSection(title: KTMString("settings_section_dev")) {
                            SettingsToggleRow(iconName: "play.circle.fill", title: KTMString("settings_nav_sim_title"), subtitle: isSimulatorEnabled ? KTMString("settings_nav_sim_on") : KTMString("settings_nav_sim_off"), isOn: $isSimulatorEnabled)
                        }
                        
                        // Footer
                        VStack(alignment: .center, spacing: 6) {
                            KTMImage.appLogo()
                                .frame(height: 36)
                                .opacity(0.6)
                            
                            Text("Developed by Akshay Kadam • v\(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0")")
                                .font(KTMFonts.bodyRegular(size: 12))
                                .foregroundColor(KTMColors.textTertiary)
                        }
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.vertical, 16)
                        
                        Spacer().frame(height: 56)
                    }
                }
                
                // ─── Select Language Dialog popup ──────────────────────────────
                if showLanguageDialog {
                    ZStack {
                        Color.black.opacity(0.8)
                            .edgesIgnoringSafeArea(.all)
                            .onTapGesture {
                                withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) {
                                    showLanguageDialog = false
                                }
                            }
                        
                        VStack(spacing: 16) {
                            Text(KTMString("settings_select_lang_dialog"))
                                .font(KTMFonts.titleLarge(size: 18))
                                .foregroundColor(KTMColors.orange)
                                .tracking(1.5)
                            
                            VStack(spacing: 8) {
                                ForEach(LanguageManager.supportedLanguages) { lang in
                                    let isSelected = langManager.currentLanguage == lang.code
                                    Button(action: {
                                        KTMHaptics.selection()
                                        langManager.setLanguage(lang.code)
                                        withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) {
                                            showLanguageDialog = false
                                        }
                                    }) {
                                        HStack(spacing: 14) {
                                            Text(lang.flag)
                                                .font(.system(size: 22))
                                            
                                            VStack(alignment: .leading, spacing: 2) {
                                                Text(lang.displayName)
                                                    .font(KTMFonts.titleLarge(size: 15))
                                                    .foregroundColor(isSelected ? KTMColors.textPrimary : KTMColors.textPrimary.opacity(0.85))
                                                Text(lang.englishName)
                                                    .font(KTMFonts.bodyRegular(size: 11))
                                                    .foregroundColor(isSelected ? KTMColors.orange : KTMColors.textSecondary)
                                            }
                                            
                                            Spacer()
                                            
                                            ZStack {
                                                Circle()
                                                    .stroke(isSelected ? KTMColors.orange : KTMColors.textSecondary.opacity(0.4), lineWidth: 1.5)
                                                    .frame(width: 20, height: 20)
                                                
                                                if isSelected {
                                                    Circle()
                                                        .fill(KTMColors.orange)
                                                        .frame(width: 10, height: 10)
                                                }
                                            }
                                        }
                                        .padding(.horizontal, 14)
                                        .padding(.vertical, 10)
                                        .background(isSelected ? KTMColors.orange.opacity(0.12) : KTMColors.black.opacity(0.6))
                                        .clipShape(KTMCutCornerShape(cutSize: 6))
                                        .overlay(
                                            KTMCutCornerShape(cutSize: 6)
                                                .stroke(isSelected ? KTMColors.orange : KTMColors.surfaceHighlight, lineWidth: 1)
                                        )
                                    }
                                    .buttonStyle(PlainButtonStyle())
                                }
                            }
                            
                            KTMButton(text: KTMString("btn_cancel"), outlined: true) {
                                withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) {
                                    showLanguageDialog = false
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
                            Text(KTMString("settings_select_bike_dialog"))
                                .font(KTMFonts.titleLarge(size: 18))
                                .foregroundColor(KTMColors.orange)
                                .tracking(1.5)
                            
                            VStack(spacing: 0) {
                                BikeRadioOption(label: "KTM Duke 390", id: "DUKE_390")
                                BikeRadioOption(label: "KTM 390 Adventure", id: "ADVENTURE_390")
                                BikeRadioOption(label: "KTM Duke 250", id: "DUKE_250")
                                BikeRadioOption(label: "KTM 250 Adventure", id: "ADVENTURE_250")
                                BikeRadioOption(label: "KTM 390 Enduro", id: "ENDURO_390")
                                BikeRadioOption(label: "KTM SMC-R", id: "SMC_R")
                            }
                            
                            KTMButton(text: KTMString("btn_cancel"), outlined: true) {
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
                            Text(KTMString("faq_title"))
                                .font(KTMFonts.titleLarge(size: 18))
                                .foregroundColor(KTMColors.orange)
                                .tracking(1.5)
                            
                            ScrollView {
                                VStack(alignment: .leading, spacing: 14) {
                                    FaqItem(q: KTMString("faq_q1"), a: KTMString("faq_a1"))
                                    
                                    FaqItem(q: KTMString("faq_q2"), a: KTMString("faq_a2"))
                                    
                                    FaqItem(q: KTMString("faq_q3"), a: KTMString("faq_a3"))
                                    
                                    Divider()
                                        .background(KTMColors.surfaceHighlight)
                                        .padding(.vertical, 4)
                                    
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(KTMString("faq_still_have_issues"))
                                            .font(KTMFonts.titleLarge(size: 14))
                                            .foregroundColor(KTMColors.textPrimary)
                                        
                                        Text(KTMString("faq_contact_desc"))
                                            .font(KTMFonts.bodyRegular(size: 12))
                                            .foregroundColor(KTMColors.textSecondary)
                                    }
                                    
                                    KTMButton(text: KTMString("faq_contact_btn"), icon: "envelope.fill") {
                                        self.launchSupportEmail()
                                    }
                                }
                             }
                            .frame(maxHeight: 320)
                            
                            KTMButton(text: KTMString("btn_close"), outlined: true) {
                                withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) {
                                    showFaqDialog = false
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
                    .id(langManager.currentLanguage)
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
                            Text(KTMString("settings_checking_updates"))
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
            }
            .alert(isPresented: $showResetAlert) {
                Alert(
                    title: Text(KTMString("settings_clear_keys_title")),
                    message: Text(KTMString("settings_clear_keys_msg")),
                    primaryButton: .destructive(Text(KTMString("settings_clear_keys_btn"))) {
                        AESChallengeAuth.shared.clearCredentials()
                        logCollector.add("Diagnostics: Cleared stored pairing keys & active authentication tokens")
                    },
                    secondaryButton: .cancel(Text(KTMString("btn_cancel")))
                )
            }
            .alert(isPresented: $showUpdateAlert) {
                Alert(
                    title: Text(KTMString("settings_update_dialog_title")),
                    message: Text(updateAlertMessage),
                    dismissButton: .default(Text(KTMString("btn_ok")))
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
        .contentShape(Rectangle())
        .onTapGesture {
            KTMHaptics.light()
            withAnimation(.spring(response: 0.22, dampingFraction: 0.75)) {
                isOn.wrappedValue.toggle()
            }
        }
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
            return BikeDetails(displayName: "KTM 390 Adventure", category: KTMString("bike_desc_adv_390"))
        case "DUKE_250":
            return BikeDetails(displayName: "KTM Duke 250", category: KTMString("bike_desc_duke_250"))
        case "ADVENTURE_250":
            return BikeDetails(displayName: "KTM 250 Adventure", category: KTMString("bike_desc_adv_250"))
        case "ENDURO_390":
            return BikeDetails(displayName: "KTM 390 Enduro", category: KTMString("bike_desc_enduro_390"))
        case "SMC_R":
            return BikeDetails(displayName: "KTM SMC-R", category: KTMString("bike_desc_smc_r"))
        default:
            return BikeDetails(displayName: "KTM Duke 390", category: KTMString("bike_desc_duke_390"))
        }
    }
    
    private struct BikeDetails {
        let displayName: String
        let category: String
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
    
    private func launchSupportEmail() {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        let deviceModel = UIDevice.current.model
        let systemVersion = UIDevice.current.systemVersion
        let bike = selectedBike
        
        let subject = "[RideConnect Support] Troubleshooting & Issue Report - v\(version)"
        let body = """
        Hi Akshay,

        I am having an issue while using RideConnect. Here are the details:

        ══════════════════════════════════════════════════
        • ISSUE DESCRIPTION:
          [Please describe what happened]

        • STEPS TO REPRODUCE:
          1. 
          2. 
          3. 

        • EXPECTED BEHAVIOR:
          [What should have happened?]

        • ACTUAL BEHAVIOR / ERROR OBSERVED:
          [Any error messages, bluetooth disconnects, or TFT issues?]

        • MOTORCYCLE & SETUP:
          - Motorcycle Model: \(bike)
          - Helmet Intercom / Headset (if any): 
        ══════════════════════════════════════════════════

        ── System Diagnostics (Auto-generated) ──
        App Version: \(version) (\(build))
        Device: \(deviceModel) (iOS \(systemVersion))
        """
        
        guard let encodedSubject = subject.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
              let encodedBody = body.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
              let url = URL(string: "mailto:asksoftlabs@gmail.com?subject=\(encodedSubject)&body=\(encodedBody)") else {
            return
        }
        
        if UIApplication.shared.canOpenURL(url) {
            UIApplication.shared.open(url)
        } else {
            UIPasteboard.general.string = "asksoftlabs@gmail.com"
        }
    }
}

