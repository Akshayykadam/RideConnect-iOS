import SwiftUI

// ─── Compass Rotating Dial Visual Helper ─────────────────────────────

struct VisualCompass: View {
    let angle: Float
    
    var body: some View {
        ZStack {
            Circle()
                .stroke(KTMColors.surfaceHighlight, lineWidth: 2)
                .frame(width: 160, height: 160)
            
            // Dial markers
            ForEach(0..<12) { i in
                let markAngle = Double(i) * 30.0
                let isCardinal = i % 3 == 0
                let label = cardinalLabel(for: i)
                
                ZStack {
                    Rectangle()
                        .fill(isCardinal ? KTMColors.orange : KTMColors.textTertiary)
                        .frame(width: 2, height: isCardinal ? 10 : 5)
                        .offset(y: -70)
                        
                    if let label = label {
                        Text(label)
                            .font(KTMFonts.labelSmall(size: 10))
                            .foregroundColor(isCardinal ? KTMColors.orange : KTMColors.textSecondary)
                            .offset(y: -54)
                    }
                }
                .rotationEffect(.degrees(markAngle))
            }
            
            // Heading indicator pointer (orange triangle)
            Image(systemName: "triangle.fill")
                .resizable()
                .foregroundColor(KTMColors.orange)
                .frame(width: 14, height: 14)
                .offset(y: -64)
                .rotationEffect(.degrees(Double(angle)))
            
            // Center text
            Text("\(Int(angle))°")
                .font(KTMFonts.titleLarge(size: 20))
                .foregroundColor(KTMColors.textPrimary)
        }
        .padding(.vertical, 16)
    }
    
    private func cardinalLabel(for index: Int) -> String? {
        switch index {
        case 0: return "N"
        case 3: return "E"
        case 6: return "S"
        case 9: return "W"
        default: return nil
        }
    }
}

// ─── Stats Header Cards Subviews ─────────────────────────────────────

struct HeaderStatCard: View {
    let iconName: String
    let value: String
    let label: String
    let isPrimary: Bool
    var isHighlighted: Bool = false
    let action: () -> Void
    
    var body: some View {
        KTMTactileButton(action: action) {
            VStack(spacing: 3) {
                ZStack {
                    if isHighlighted {
                        Circle()
                            .fill(KTMColors.orange)
                            .frame(width: 20, height: 20)
                        Image(systemName: iconName)
                            .foregroundColor(KTMColors.black)
                            .font(.system(size: 10, weight: .black))
                    } else {
                        Image(systemName: iconName)
                            .foregroundColor(isPrimary ? KTMColors.orange : KTMColors.textSecondary)
                            .font(.system(size: 14, weight: .bold))
                    }
                }
                .frame(width: 22, height: 22)
                
                Text(value)
                    .font(KTMFonts.titleLarge(size: 13))
                    .foregroundColor(isHighlighted ? KTMColors.orange : KTMColors.textPrimary)
                    .lineLimit(1)
                
                Text(label)
                    .font(KTMFonts.labelSmall(size: 7.5))
                    .foregroundColor(KTMColors.textTertiary)
                    .tracking(0.8)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.vertical, 10)
            .padding(.horizontal, 4)
            .background(Color(red: 0.07, green: 0.08, blue: 0.09))
            .clipShape(KTMCutCornerShape(cutSize: 10, topLeading: false, topTrailing: true, bottomLeading: true, bottomTrailing: false))
            .overlay(
                KTMCutCornerShape(cutSize: 10, topLeading: false, topTrailing: true, bottomLeading: true, bottomTrailing: false)
                    .stroke(isHighlighted ? KTMColors.orange.opacity(0.45) : Color(red: 0.14, green: 0.15, blue: 0.17), lineWidth: 1)
            )
        }
    }
}

// ─── Custom Detail Dialog Popups ─────────────────────────────────────

struct KTMDetailDialog<Content: View>: View {
    let title: String
    let iconName: String
    let value: String
    let description: String
    let onDismiss: () -> Void
    var content: Content?
    
    init(title: String, iconName: String, value: String, description: String, onDismiss: @escaping () -> Void, @ViewBuilder content: () -> Content? = { nil }) {
        self.title = title
        self.iconName = iconName
        self.value = value
        self.description = description
        self.onDismiss = onDismiss
        self.content = content()
    }
    
    var body: some View {
        ZStack {
            // Dark Overlay backdrop
            Color.black.opacity(0.85)
                .edgesIgnoringSafeArea(.all)
                .onTapGesture(perform: onDismiss)
            
            // Dialog Body
            VStack(spacing: 16) {
                // Header Icon
                ZStack {
                    Circle()
                        .fill(KTMColors.orange.opacity(0.15))
                        .frame(width: 56, height: 56)
                    
                    Image(systemName: iconName)
                        .foregroundColor(KTMColors.orange)
                        .font(.system(size: 24, weight: .bold))
                }
                
                Text(title.uppercased())
                    .font(KTMFonts.titleLarge(size: 16))
                    .foregroundColor(KTMColors.textSecondary)
                    .tracking(1.5)
                
                Text(value)
                    .font(KTMFonts.titleLarge(size: 32))
                    .foregroundColor(KTMColors.orange)
                
                if let content = content {
                    content
                }
                
                Text(description)
                    .font(KTMFonts.bodyRegular(size: 14))
                    .foregroundColor(KTMColors.textSecondary)
                    .multilineTextAlignment(.center)
                    .lineSpacing(4)
                    .padding(.horizontal, 16)
                
                KTMButton(text: KTMString("btn_dismiss")) {
                    onDismiss()
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
            }
            .padding(.vertical, 24)
            .padding(.horizontal, 16)
            .background(KTMColors.darkGray)
            .clipShape(KTMCutCornerShape(cutSize: 20, topLeading: false, topTrailing: true, bottomLeading: true, bottomTrailing: false))
            .overlay(
                KTMCutCornerShape(cutSize: 20, topLeading: false, topTrailing: true, bottomLeading: true, bottomTrailing: false)
                    .stroke(KTMColors.orange.opacity(0.5), lineWidth: 2)
            )
            .padding(.horizontal, 24)
        }
    }
}

// ─── DashboardView Main View ─────────────────────────────────────────

struct DashboardView: View {
    @StateObject private var viewModel = DashboardViewModel()
    @ObservedObject private var parkedManager = ParkedLocationManager.shared
    @ObservedObject private var langManager = LanguageManager.shared
    @State private var showConnectionSheet = false
    @State private var showSetupGuide = false
    @State private var activePopup: PopupType = .none
    
    @AppStorage("ftue_shown") private var ftueShown = false
    @AppStorage("ktm_selected_bike") private var selectedBike = "DUKE_390"
    @AppStorage("use_metric") private var useMetric = true
    
    let onNavigateToConnection: () -> Void
    let onNavigateToNavigation: () -> Void
    
    enum PopupType {
        case none, temperature, compass, altitude
    }
    
    var body: some View {
        ZStack {
            KTMColors.black.edgesIgnoringSafeArea(.all)
            
            VStack(spacing: 0) {
                // ─── Hero Header & Status Row ─────────────────────────────────
                HStack(spacing: 16) {
                    // Left: BLE Scan / Connection shortcut
                    KTMTactileButton(action: {
                        showConnectionSheet = true
                    }) {
                        let statusColor = bleStatusColor(for: viewModel.connectionState)
                        ZStack {
                            KTMCutCornerShape(cutSize: 8, topLeading: false, topTrailing: true, bottomLeading: true, bottomTrailing: false)
                                .stroke(statusColor.opacity(0.5), lineWidth: 1)
                                .background(KTMCutCornerShape(cutSize: 8, topLeading: false, topTrailing: true, bottomLeading: true, bottomTrailing: false).fill(KTMColors.surfaceGradient))
                                .frame(width: 48, height: 48)
                            
                            KTMBluetoothIcon()
                                .foregroundColor(statusColor)
                                .frame(width: 18, height: 22)
                        }
                    }
                    
                    // Center: App Name & Subtitle
                    Spacer()
                    VStack(alignment: .center, spacing: 4) {
                        Text("RIDECONNECT")
                            .font(KTMFonts.titleLarge(size: 16))
                            .foregroundColor(KTMColors.textPrimary)
                            .tracking(2.0)
                        
                        // Status badge (READY / SCROLLING / DISCONNECTED)
                        Text(bleStatusText(for: viewModel.connectionState))
                            .font(KTMFonts.labelSmall(size: 9))
                            .foregroundColor(KTMColors.black)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 3)
                            .background(bleStatusColor(for: viewModel.connectionState))
                            .clipShape(Capsule())
                    }
                    Spacer()
                    
                    // Right: Setup Guide Info button
                    KTMTactileButton(action: {
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) {
                            showSetupGuide = true
                        }
                    }) {
                        ZStack {
                            KTMCutCornerShape(cutSize: 8, topLeading: false, topTrailing: true, bottomLeading: true, bottomTrailing: false)
                                .stroke(KTMColors.orange.opacity(0.4), lineWidth: 1)
                                .background(KTMCutCornerShape(cutSize: 8, topLeading: false, topTrailing: true, bottomLeading: true, bottomTrailing: false).fill(KTMColors.surfaceGradient))
                                .frame(width: 44, height: 44)
                            
                            Image(systemName: "info.circle")
                                .foregroundColor(KTMColors.orange)
                                .font(.system(size: 20, weight: .bold))
                        }
                    }
                }
                .padding(.horizontal, 24)
                .padding(.top, 16)
                .padding(.bottom, 16)
                
                // Technical separator line
                Rectangle()
                    .fill(
                        LinearGradient(
                            colors: [.clear, KTMColors.surfaceHighlight, .clear],
                            startPoint: .leading, endPoint: .trailing
                        )
                    )
                    .frame(height: 1)
                
                ScrollView {
                    VStack(spacing: 20) {
                        // ─── Stats Widgets Row ────────────────────────────────────────
                        HStack(spacing: 8) {
                            HeaderStatCard(iconName: "sun.max.fill", value: "\(viewModel.currentTemp ?? 24)°C", label: KTMString("dash_stat_temp"), isPrimary: true, isHighlighted: false) {
                                withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) {
                                    activePopup = .temperature
                                }
                            }
                            
                            let direction = compassDirection(for: viewModel.heading)
                            HeaderStatCard(iconName: "safari.fill", value: "\(viewModel.heading)°", label: "\(KTMString("dash_stat_heading")) \(direction)", isPrimary: true, isHighlighted: false) {
                                withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) {
                                    activePopup = .compass
                                }
                            }
                            
                            HeaderStatCard(iconName: "mountain.2.fill", value: UnitFormatter.formatAltitude(meters: Double(viewModel.altitude)).uppercased(), label: KTMString("dash_stat_altitude"), isPrimary: false, isHighlighted: false) {
                                withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) {
                                    activePopup = .altitude
                                }
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.top, 16)
                        
                        // ─── Selected Bike Specs Card ─────────────────────────────────
                        let activeModel = selectedBike
                        let bike = getBikeDetails(for: activeModel)
                        
                        VStack(spacing: 0) {
                            // Header
                            HStack {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(bike.displayName)
                                        .font(KTMFonts.titleLarge(size: 20))
                                        .foregroundColor(viewModel.connectionState.isConnected ? KTMColors.orange : KTMColors.textPrimary)
                                        .tracking(1.0)
                                    Text(viewModel.connectionState.isConnected ? KTMString("conn_status_connected") : KTMString("conn_status_not_connected"))
                                        .font(KTMFonts.bodyRegular(size: 13))
                                        .foregroundColor(KTMColors.textSecondary)
                                }
                                Spacer()
                            }
                            .padding(.horizontal, 16)
                            .padding(.top, 16)
                            
                            // Image of bike
                            KTMImage.bikeImage(named: bike.imageName)
                                .frame(height: 140)
                                .padding(.vertical, 8)
                            
                            // Selection / Connected Badge
                            Button(action: {
                                KTMHaptics.medium()
                                if viewModel.connectionState.isConnected {
                                    showConnectionSheet = true
                                } else {
                                    BLEConnectionManager.shared.retryConnection()
                                }
                            }) {
                                HStack(spacing: 6) {
                                    Image(systemName: viewModel.connectionState.isConnected ? "checkmark.circle.fill" : "arrow.clockwise.circle.fill")
                                        .font(.system(size: 12, weight: .bold))
                                    Text(viewModel.connectionState.isConnected ? KTMString("conn_status_connected") : KTMString("dash_reconnect_bike"))
                                        .font(KTMFonts.labelSmall(size: 11))
                                        .tracking(1.5)
                                }
                                .foregroundColor(viewModel.connectionState.isConnected ? KTMColors.success : KTMColors.orange)
                                .padding(.horizontal, 20)
                                .padding(.vertical, 8)
                                .background(viewModel.connectionState.isConnected ? KTMColors.success.opacity(0.1) : KTMColors.orange.opacity(0.18))
                                .clipShape(KTMCutCornerShape(cutSize: 6))
                                .overlay(
                                    KTMCutCornerShape(cutSize: 6)
                                        .stroke(viewModel.connectionState.isConnected ? KTMColors.success.opacity(0.3) : KTMColors.orange.opacity(0.6), lineWidth: 1)
                                )
                            }
                            .buttonStyle(KTMTactileButtonStyle())
                            
                            Spacer().frame(height: 16)
                            
                            // Technical Specifications Row
                            Rectangle()
                                .fill(
                                    LinearGradient(
                                        colors: [.clear, KTMColors.surfaceHighlight, .clear],
                                        startPoint: .leading, endPoint: .trailing
                                    )
                                )
                                .frame(height: 1)
                            
                            HStack(spacing: 0) {
                                BikeSpecCol(label: KTMString("dash_spec_engine"), value: bike.engine)
                                    .frame(maxWidth: .infinity)
                                Divider().background(KTMColors.surfaceHighlight).frame(height: 24)
                                BikeSpecCol(label: KTMString("dash_spec_power"), value: bike.power)
                                    .frame(maxWidth: .infinity)
                                Divider().background(KTMColors.surfaceHighlight).frame(height: 24)
                                BikeSpecCol(label: KTMString("dash_spec_torque"), value: bike.torque)
                                    .frame(maxWidth: .infinity)
                                Divider().background(KTMColors.surfaceHighlight).frame(height: 24)
                                BikeSpecCol(label: KTMString("dash_spec_weight"), value: bike.weight)
                                    .frame(maxWidth: .infinity)
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 16)
                        }
                        .background(
                            LinearGradient(
                                colors: [KTMColors.orange.opacity(0.15), KTMColors.black],
                                startPoint: .top, endPoint: .bottom
                            )
                        )
                        .clipShape(KTMCutCornerShape(cutSize: 16, topLeading: false, topTrailing: true, bottomLeading: true, bottomTrailing: false))
                        .overlay(
                            KTMCutCornerShape(cutSize: 16, topLeading: false, topTrailing: true, bottomLeading: true, bottomTrailing: false)
                                .stroke(
                                    LinearGradient(
                                        colors: [KTMColors.orangeLight, KTMColors.orange],
                                        startPoint: .leading, endPoint: .trailing
                                    ),
                                    lineWidth: 1.5
                                )
                        )
                        .padding(.horizontal, 24)
                        
                        // ─── Last Parked Location Card ────────────────────────────────
                        if let parked = parkedManager.parkedLocation {
                            ParkedLocationCardView(
                                parkedLocation: parked,
                                userLocation: DeviceSensorProvider.shared.location,
                                onNavigateToBike: {
                                    parkedManager.navigateToBike()
                                },
                                onDismiss: {
                                    parkedManager.clearParkedLocation()
                                }
                            )
                            .padding(.horizontal, 24)
                        }
                        
                        // ─── Active Ride Recording Card (if recording) ────────────────
                        if viewModel.isRecordingRide {
                            VStack(alignment: .leading, spacing: 12) {
                                HStack {
                                    HStack(spacing: 6) {
                                        Circle()
                                            .fill(KTMColors.orange)
                                            .frame(width: 8, height: 8)
                                        Text(KTMString("dash_recording_ride"))
                                            .font(KTMFonts.labelSmall(size: 10))
                                            .foregroundColor(KTMColors.orange)
                                            .tracking(1.2)
                                    }
                                    
                                    Spacer()
                                    
                                    KTMTactileButton(action: {
                                        viewModel.stopRideRecording()
                                    }) {
                                        Text(KTMString("dash_finish_ride"))
                                            .font(KTMFonts.bodyBold(size: 11))
                                            .foregroundColor(KTMColors.black)
                                            .padding(.horizontal, 12)
                                            .padding(.vertical, 6)
                                            .background(
                                                KTMCutCornerShape(cutSize: 4, topLeading: false, topTrailing: true, bottomLeading: true, bottomTrailing: false)
                                                    .fill(KTMColors.orange)
                                            )
                                    }
                                }
                                
                                Rectangle()
                                    .fill(KTMColors.surfaceHighlight)
                                    .frame(height: 1)
                                
                                HStack(spacing: 0) {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(UnitFormatter.formatDistance(meters: Int(viewModel.currentRideDistance)))
                                            .font(KTMFonts.titleLarge(size: 20))
                                            .foregroundColor(KTMColors.textPrimary)
                                        Text(KTMString("rides_stat_distance"))
                                            .font(KTMFonts.labelSmall(size: 9))
                                            .foregroundColor(KTMColors.textTertiary)
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    
                                    Divider().background(KTMColors.surfaceHighlight).frame(height: 28)
                                    
                                    VStack(alignment: .leading, spacing: 2) {
                                        let mins = viewModel.currentRideDuration / 60
                                        let secs = viewModel.currentRideDuration % 60
                                        Text(String(format: "%02d:%02d", mins, secs))
                                            .font(KTMFonts.titleLarge(size: 20))
                                            .foregroundColor(KTMColors.textPrimary)
                                        Text(KTMString("rides_stat_duration"))
                                            .font(KTMFonts.labelSmall(size: 9))
                                            .foregroundColor(KTMColors.textTertiary)
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(.leading, 16)
                                }
                            }
                            .padding(16)
                            .background(
                                KTMCutCornerShape(cutSize: 12, topLeading: false, topTrailing: true, bottomLeading: true, bottomTrailing: false)
                                    .fill(
                                        LinearGradient(
                                            colors: [
                                                Color(red: 0.14, green: 0.08, blue: 0.05),
                                                Color(red: 0.09, green: 0.09, blue: 0.11)
                                            ],
                                            startPoint: .topLeading,
                                            endPoint: .bottomTrailing
                                        )
                                    )
                            )
                            .overlay(
                                KTMCutCornerShape(cutSize: 12, topLeading: false, topTrailing: true, bottomLeading: true, bottomTrailing: false)
                                    .stroke(KTMColors.orange.opacity(0.6), lineWidth: 1.2)
                            )
                            .padding(.horizontal, 24)
                        }
                        
                        // ─── Active Navigation Card (if running) ──────────────────────
                        if viewModel.isNavigating, let update = viewModel.currentUpdate {
                            KTMCard {
                                HStack(spacing: 16) {
                                    ZStack {
                                        KTMCutCornerShape(cutSize: 6, topLeading: false, topTrailing: true, bottomLeading: true, bottomTrailing: false)
                                            .fill(KTMColors.orange)
                                            .frame(width: 44, height: 44)
                                        
                                        Image(systemName: update.turnIcon.sfSymbolName)
                                            .font(.system(size: 22, weight: .bold))
                                            .foregroundColor(KTMColors.black)
                                    }
                                    
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(KTMString("dash_active_nav"))
                                            .font(KTMFonts.labelSmall(size: 10))
                                            .foregroundColor(KTMColors.textTertiary)
                                        
                                        Text(update.turnInstruction)
                                            .font(KTMFonts.bodyBold(size: 15))
                                            .foregroundColor(KTMColors.textPrimary)
                                            .lineLimit(1)
                                        
                                        HStack(spacing: 8) {
                                            Text(UnitFormatter.formatDistance(meters: update.distanceToTurnMeters))
                                                .font(KTMFonts.bodyBold(size: 13))
                                                .foregroundColor(KTMColors.orange)
                                            Text("•")
                                                .foregroundColor(KTMColors.textTertiary)
                                            Text("\(KTMString("nav_eta")): \(update.etaMinutes)m")
                                                .font(KTMFonts.bodyRegular(size: 12))
                                                .foregroundColor(KTMColors.textSecondary)
                                        }
                                    }
                                    Spacer()
                                    
                                    Image(systemName: "chevron.right")
                                        .foregroundColor(KTMColors.textTertiary)
                                }
                                .contentShape(Rectangle())
                                .onTapGesture {
                                    onNavigateToNavigation()
                                }
                            }
                            .padding(.horizontal, 24)
                        }
                        
                        // ─── ECU Telemetry Preview (if active) ─────────────────────────
                        if viewModel.isStreamingTelemetry {
                            KTMCard {
                                VStack(spacing: 16) {
                                    HStack {
                                        Image(systemName: "gauge.with.needle.fill")
                                            .foregroundColor(KTMColors.orange)
                                        Text(KTMString("dash_ecu_title"))
                                            .font(KTMFonts.bodyBold(size: 15))
                                            .foregroundColor(KTMColors.textPrimary)
                                        Spacer()
                                    }
                                    
                                    HStack(spacing: 24) {
                                        VStack(alignment: .leading, spacing: 4) {
                                            Text("\(viewModel.rpm)")
                                                .font(KTMFonts.titleLarge(size: 24))
                                                .foregroundColor(KTMColors.textPrimary)
                                            Text(KTMString("dash_ecu_rpm"))
                                                .font(KTMFonts.labelSmall(size: 10))
                                                .foregroundColor(KTMColors.textTertiary)
                                        }
                                        
                                        Divider()
                                            .background(KTMColors.surfaceHighlight)
                                            .frame(height: 40)
                                        
                                        VStack(alignment: .leading, spacing: 4) {
                                            Text(String(format: "%.1f V", viewModel.voltage))
                                                .font(KTMFonts.titleLarge(size: 24))
                                                .foregroundColor(KTMColors.textPrimary)
                                            Text(KTMString("dash_ecu_battery"))
                                                .font(KTMFonts.labelSmall(size: 10))
                                                .foregroundColor(KTMColors.textTertiary)
                                        }
                                        Spacer()
                                    }
                                }
                            }
                            .padding(.horizontal, 24)
                        }
                        
                        // ─── Riding Statistics ────────────────────────────────────────
                        VStack(alignment: .leading, spacing: 12) {
                            Text(KTMString("dash_riding_stats"))
                                .font(KTMFonts.labelSmall(size: 11))
                                .foregroundColor(KTMColors.textTertiary)
                                .tracking(1.5)
                            
                            HStack(spacing: 12) {
                                DashboardMiniCard(label: KTMString("dash_total_distance"), value: UnitFormatter.formatKilometers(viewModel.totalDistanceKm).uppercased())
                                DashboardMiniCard(label: KTMString("dash_total_rides"), value: "\(viewModel.totalRides)")
                                DashboardMiniCard(label: KTMString("dash_total_hours"), value: String(format: "%.1f H", viewModel.totalHours))
                            }
                        }
                        .padding(.horizontal, 24)
                        
                        // ─── Recent Activities List ──────────────────────────────────
                        VStack(alignment: .leading, spacing: 12) {
                            Text(KTMString("dash_recent_activities"))
                                .font(KTMFonts.labelSmall(size: 11))
                                .foregroundColor(KTMColors.textTertiary)
                                .tracking(1.5)
                            
                            if viewModel.recentRides.isEmpty {
                                BoxEmptyState()
                            } else {
                                VStack(spacing: 8) {
                                    ForEach(viewModel.recentRides) { ride in
                                        RecentRideRow(ride: ride)
                                    }
                                }
                            }
                        }
                        .padding(.horizontal, 24)
                        
                        // ─── Start Navigation CTA ────────────────────────────────────
                        Spacer().frame(height: 12)
                        KTMButton(
                            text: viewModel.isNavigating ? KTMString("dash_view_active_nav") : KTMString("dash_start_motorcycle_nav"),
                            icon: "location.fill",
                            enabled: true
                        ) {
                            onNavigateToNavigation()
                        }
                        .padding(.horizontal, 24)
                        
                        Spacer().frame(height: 32)
                    }
                }
            }
            
            // ─── FTUE First Run Dialog Overlay ───────────────────────────────
            if !ftueShown {
                ZStack {
                    Color.black.opacity(0.85)
                        .edgesIgnoringSafeArea(.all)
                    
                    VStack(spacing: 20) {
                        ZStack {
                            Circle()
                                .fill(KTMColors.orange.opacity(0.15))
                                .frame(width: 56, height: 56)
                            
                            Image(systemName: "helmet.fill")
                                .foregroundColor(KTMColors.orange)
                                .font(.system(size: 28))
                        }
                        
                        Text(KTMString("dash_ready_to_race"))
                            .font(.system(size: 24, weight: .black)).italic()
                            .foregroundColor(KTMColors.orange)
                            .tracking(1.5)
                        
                        Text(KTMString("dash_ftue_sub"))
                            .font(KTMFonts.bodyRegular(size: 14))
                            .foregroundColor(KTMColors.textSecondary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 8)
                        
                        VStack(spacing: 12) {
                            FtueStepRow(number: "1", title: KTMString("dash_ftue_step1_title"), desc: KTMString("dash_ftue_step1_desc"))
                            
                            FtueStepRow(number: "2", title: KTMString("dash_ftue_step2_title"), desc: KTMString("dash_ftue_step2_desc"))
                        }
                        
                        VStack(spacing: 10) {
                            KTMButton(text: KTMString("dash_view_setup_guide"), icon: "info.circle") {
                                withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) {
                                    ftueShown = true
                                    showSetupGuide = true
                                }
                            }
                            
                            KTMButton(text: KTMString("dash_start_ride_btn"), outlined: true) {
                                withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) {
                                    ftueShown = true
                                }
                            }
                        }
                        .padding(.top, 12)
                    }
                    .padding(.vertical, 24)
                    .padding(.horizontal, 20)
                    .background(KTMColors.darkGray)
                    .clipShape(KTMCutCornerShape(cutSize: 20, topLeading: false, topTrailing: true, bottomLeading: true, bottomTrailing: false))
                    .overlay(
                        KTMCutCornerShape(cutSize: 20, topLeading: false, topTrailing: true, bottomLeading: true, bottomTrailing: false)
                            .stroke(
                                LinearGradient(colors: [KTMColors.orangeLight, KTMColors.orange], startPoint: .leading, endPoint: .trailing),
                                lineWidth: 2
                            )
                    )
                    .padding(.horizontal, 24)
                }
                .transition(.asymmetric(insertion: .scale(scale: 0.95).combined(with: .opacity), removal: .opacity))
            }
            
            // ─── Setup Guide Dialog popup ─────────────────────────────────────
            if showSetupGuide {
                SetupGuideDialog(initialSectionIndex: 0) {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) {
                        showSetupGuide = false
                    }
                }
            }
            
            // ─── Dialog Popups Rendering ─────────────────────────────────────
            if activePopup == .temperature {
                KTMDetailDialog(
                    title: KTMString("dash_popup_temp_title"),
                    iconName: "sun.max.fill",
                    value: "\(viewModel.currentTemp ?? 24)°C",
                    description: KTMString("dash_popup_temp_desc"),
                    onDismiss: {
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) {
                            activePopup = .none
                        }
                    }
                ) {
                    EmptyView()
                }
                .transition(.asymmetric(insertion: .scale(scale: 0.95).combined(with: .opacity), removal: .opacity))
            } else if activePopup == .compass {
                let direction = compassDirection(for: viewModel.heading)
                KTMDetailDialog(
                    title: KTMString("dash_popup_compass_title"),
                    iconName: "safari.fill",
                    value: "\(viewModel.heading)° \(direction)",
                    description: KTMString("dash_popup_compass_desc"),
                    onDismiss: {
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) {
                            activePopup = .none
                        }
                    }
                ) {
                    VisualCompass(angle: Float(viewModel.heading))
                }
                .transition(.asymmetric(insertion: .scale(scale: 0.95).combined(with: .opacity), removal: .opacity))
            } else if activePopup == .altitude {
                KTMDetailDialog(
                    title: KTMString("dash_popup_alt_title"),
                    iconName: "mountain.2.fill",
                    value: "\(viewModel.altitude)M",
                    description: KTMString("dash_popup_alt_desc"),
                    onDismiss: {
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) {
                            activePopup = .none
                        }
                    }
                ) {
                    EmptyView()
                }
                .transition(.asymmetric(insertion: .scale(scale: 0.95).combined(with: .opacity), removal: .opacity))
            }
        }
        .onAppear {
            viewModel.fetchRidesAndStats()
        }
        .sheet(isPresented: $showConnectionSheet) {
            ConnectionView()
        }
        .onReceive(NotificationCenter.default.publisher(for: .didRequestOpenConnectionSheet).receive(on: RunLoop.main)) { _ in
            showConnectionSheet = true
        }
    }
    
    // ─── BLE Helper Mappings ──────────────────────────────────────────
    
    private func bleStatusColor(for state: ConnectionState) -> Color {
        switch state {
        case .ready, .connected, .syncing:
            return KTMColors.success
        case .scanning, .connecting, .authenticating, .deviceFound:
            return KTMColors.warning
        case .disconnected:
            return KTMColors.surfaceHighlight
        case .bluetoothOff, .error:
            return KTMColors.error
        }
    }
    
    private func bleStatusText(for state: ConnectionState) -> String {
        switch state {
        case .ready, .connected, .syncing:
            return KTMString("conn_status_connected")
        case .scanning, .connecting, .authenticating, .deviceFound:
            return KTMString("conn_status_connecting")
        case .disconnected:
            return KTMString("conn_status_not_connected")
        case .bluetoothOff:
            return KTMString("conn_status_bt_off")
        case .error:
            return KTMString("conn_status_error")
        }
    }
    
    private func compassDirection(for azimuth: Int) -> String {
        switch azimuth {
        case 338...360, 0...22: return "N"
        case 23...67: return "NE"
        case 68...112: return "E"
        case 113...157: return "SE"
        case 158...202: return "S"
        case 203...247: return "SW"
        case 248...292: return "W"
        default: return "NW"
        }
    }
}

// ─── Dashboard Small Helper Components ───────────────────────────────

struct DashboardMiniCard: View {
    let label: String
    let value: String
    
    var body: some View {
        VStack(spacing: 6) {
            Text(value)
                .font(KTMFonts.titleLarge(size: 16))
                .foregroundColor(KTMColors.orange)
            
            Text(label)
                .font(KTMFonts.labelSmall(size: 8))
                .foregroundColor(KTMColors.textSecondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .background(KTMColors.darkGray)
        .clipShape(KTMCutCornerShape(cutSize: 8, topLeading: false, topTrailing: true, bottomLeading: true, bottomTrailing: false))
        .overlay(
            KTMCutCornerShape(cutSize: 8, topLeading: false, topTrailing: true, bottomLeading: true, bottomTrailing: false)
                .stroke(KTMColors.surfaceHighlight, lineWidth: 1)
        )
    }
}

struct BikeSpecCol: View {
    let label: String
    let value: String
    
    var body: some View {
        VStack(spacing: 4) {
            Text(label.uppercased())
                .font(KTMFonts.labelSmall(size: 8))
                .foregroundColor(KTMColors.textTertiary)
                .tracking(0.5)
                .lineLimit(1)
            
            Text(value)
                .font(KTMFonts.bodyBold(size: 13))
                .foregroundColor(KTMColors.textPrimary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
    }
}

struct RecentRideRow: View {
    let ride: RideModel
    
    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: "map")
                .foregroundColor(KTMColors.orange)
                .font(.system(size: 18))
            
            VStack(alignment: .leading, spacing: 2) {
                Text(ride.name ?? "KTM Duke Ride")
                    .font(KTMFonts.bodyBold(size: 14))
                    .foregroundColor(KTMColors.textPrimary)
                
                Text(KTMDateFormatters.dateTime.string(from: ride.startTime))
                    .font(KTMFonts.labelSmall(size: 9))
                    .foregroundColor(KTMColors.textTertiary)
            }
            Spacer()
            
            Text(String(format: "%.2f KM", ride.totalDistanceMeters / 1000.0))
                .font(KTMFonts.bodyBold(size: 14))
                .foregroundColor(KTMColors.orange)
        }
        .padding(.all, 12)
        .background(KTMColors.darkGray)
        .clipShape(KTMCutCornerShape(cutSize: 8))
        .overlay(
            KTMCutCornerShape(cutSize: 8)
                .stroke(KTMColors.surfaceHighlight, lineWidth: 1)
        )
    }
}

struct BoxEmptyState: View {
    @ObservedObject private var langManager = LanguageManager.shared
    
    var body: some View {
        VStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(KTMColors.surfaceHighlight.opacity(0.4))
                    .frame(width: 48, height: 48)
                
                Image(systemName: "clock.arrow.circlepath")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundColor(KTMColors.orange)
            }
            
            VStack(spacing: 4) {
                Text(KTMString("rides_empty_title"))
                    .font(KTMFonts.bodyBold(size: 13))
                    .foregroundColor(KTMColors.textSecondary)
                    .tracking(0.8)
                    .multilineTextAlignment(.center)
                
                Text(KTMString("rides_empty_desc"))
                    .font(KTMFonts.bodyRegular(size: 12))
                    .foregroundColor(KTMColors.textTertiary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 8)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 20)
        .padding(.horizontal, 16)
        .background(KTMColors.darkGray)
        .clipShape(KTMCutCornerShape(cutSize: 12, topLeading: false, topTrailing: true, bottomLeading: true, bottomTrailing: false))
        .overlay(
            KTMCutCornerShape(cutSize: 12, topLeading: false, topTrailing: true, bottomLeading: true, bottomTrailing: false)
                .stroke(KTMColors.surfaceHighlight, lineWidth: 1)
        )
    }
}

struct FtueStepRow: View {
    let number: String
    let title: String
    let desc: String
    
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            ZStack {
                Circle()
                    .fill(KTMColors.orange)
                    .frame(width: 24, height: 24)
                
                Text(number)
                    .font(KTMFonts.labelSmall(size: 12))
                    .foregroundColor(KTMColors.black)
            }
            
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(KTMFonts.bodyBold(size: 14))
                    .foregroundColor(KTMColors.textPrimary)
                
                Text(desc)
                    .font(KTMFonts.bodyRegular(size: 12))
                    .foregroundColor(KTMColors.textSecondary)
                    .lineSpacing(2)
            }
            Spacer()
        }
    }
}

// Bike detail specs mapping helper
struct BikeDetails {
    let displayName: String
    let imageName: String
    let engine: String
    let power: String
    let torque: String
    let weight: String
    let category: String
}

func getBikeDetails(for rawModel: String) -> BikeDetails {
    let upper = rawModel.uppercased().replacingOccurrences(of: " ", with: "_").replacingOccurrences(of: "-", with: "_")
    if upper.contains("ENDURO") {
        return BikeDetails(displayName: "KTM 390 ENDURO R", imageName: "img_ktm_enduro_390", engine: "398.7 cc", power: "46 PS", torque: "39 Nm", weight: "159 kg", category: "Off-Road Dual-Sport")
    } else if upper.contains("SMC") {
        return BikeDetails(displayName: "KTM 390 SMC R", imageName: "img_ktm_smc_r", engine: "398.7 cc", power: "46 PS", torque: "39 Nm", weight: "158 kg", category: "Supermoto Precision")
    } else if upper.contains("ADV") || upper.contains("ADVENTURE") {
        if upper.contains("250") {
            return BikeDetails(displayName: "KTM 250 ADVENTURE", imageName: "img_ktm_adventure_250", engine: "249.1 cc", power: "31 PS", torque: "25 Nm", weight: "177 kg", category: "Travel Enduro")
        } else {
            return BikeDetails(displayName: "KTM 390 ADVENTURE", imageName: "img_ktm_adventure", engine: "398.7 cc", power: "46 PS", torque: "39 Nm", weight: "182 kg", category: "Travel Enduro")
        }
    } else if upper.contains("250") {
        return BikeDetails(displayName: "KTM DUKE 250", imageName: "img_ktm_duke_250", engine: "249.1 cc", power: "31 PS", torque: "25 Nm", weight: "163 kg", category: "Naked streetfighter")
    } else {
        return BikeDetails(displayName: "KTM DUKE 390", imageName: "img_ktm_duke", engine: "398.7 cc", power: "46 PS", torque: "39 Nm", weight: "168 kg", category: "Naked streetfighter")
    }
}
