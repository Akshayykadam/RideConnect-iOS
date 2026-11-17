import SwiftUI

// ─── Slide 0: Welcome Speed Line Particles ─────────────────────────────

struct WelcomeSpeedParticles: View {
    struct Particle: Identifiable {
        let id = UUID()
        let yOffset: CGFloat
        let speed: CGFloat
        let length: CGFloat
        let strokeWidth: CGFloat
        let alpha: CGFloat
        let startOffset: CGFloat
        let isOrange: Bool
    }
    
    @State private var particles: [Particle] = []
    
    init() {
        var tempParticles: [Particle] = []
        var seed: UInt64 = 5678
        func lcg() -> Double {
            seed = (seed &* 25214903917 &+ 11) & ((1 << 48) - 1)
            return Double(seed) / Double(1 << 48)
        }
        for _ in 0..<35 {
            tempParticles.append(Particle(
                yOffset: CGFloat(lcg()),
                speed: CGFloat(1.2 + lcg() * 1.8),
                length: CGFloat(50.0 + lcg() * 110.0),
                strokeWidth: CGFloat(1.0 + lcg() * 1.5),
                alpha: CGFloat(0.15 + lcg() * 0.25),
                startOffset: CGFloat(lcg()),
                isOrange: lcg() < 0.7
            ))
        }
        _particles = State(initialValue: tempParticles)
    }
    
    var body: some View {
        TimelineView(.animation) { timeline in
            Canvas { context, size in
                let w = size.width
                let h = size.height
                let time = timeline.date.timeIntervalSince1970
                
                for particle in particles {
                    let speedFactor = 0.8
                    let t = (time * Double(particle.speed) * speedFactor + Double(particle.startOffset)).truncatingRemainder(dividingBy: 1.0)
                    
                    let travelDistance = w + particle.length * 2
                    let startX = w + particle.length - (CGFloat(t) * travelDistance)
                    let endX = startX - particle.length
                    let y = particle.yOffset * h
                    
                    let fadeAlpha: CGFloat
                    if t < 0.1 {
                        fadeAlpha = CGFloat(t / 0.1)
                    } else if t > 0.9 {
                        fadeAlpha = CGFloat((1.0 - t) / 0.1)
                    } else {
                        fadeAlpha = 1.0
                    }
                    
                    let color = particle.isOrange ? KTMColors.orange : Color.white
                    var path = Path()
                    path.move(to: CGPoint(x: startX, y: y))
                    path.addLine(to: CGPoint(x: endX, y: y))
                    
                    context.stroke(path, with: .color(color.opacity(Double(particle.alpha * fadeAlpha))), style: StrokeStyle(lineWidth: particle.strokeWidth, lineCap: .round))
                }
            }
        }
    }
}

// ─── Radar Underlay Background ─────────────────────────────────────────

struct HudRadarUnderlay: View {
    var body: some View {
        Canvas { context, size in
            let w = size.width
            let h = size.height
            let cx = w / 2
            let cy = h / 2
            let maxRadius = min(w, h) / 2
            
            context.stroke(Path(ellipseIn: CGRect(x: cx - maxRadius * 0.4, y: cy - maxRadius * 0.4, width: maxRadius * 0.8, height: maxRadius * 0.8)), with: .color(KTMColors.orange.opacity(0.04)), lineWidth: 1)
            
            var dashedPath = Path()
            dashedPath.addEllipse(in: CGRect(x: cx - maxRadius * 0.7, y: cy - maxRadius * 0.7, width: maxRadius * 1.4, height: maxRadius * 1.4))
            context.stroke(dashedPath, with: .color(KTMColors.orange.opacity(0.06)), style: StrokeStyle(lineWidth: 1, dash: [5, 10]))
            
            context.stroke(Path(ellipseIn: CGRect(x: cx - maxRadius * 0.95, y: cy - maxRadius * 0.95, width: maxRadius * 1.9, height: maxRadius * 1.9)), with: .color(KTMColors.orange.opacity(0.03)), lineWidth: 1)
            
            var crosshair = Path()
            crosshair.move(to: CGPoint(x: cx - maxRadius, y: cy))
            crosshair.addLine(to: CGPoint(x: cx + maxRadius, y: cy))
            crosshair.move(to: CGPoint(x: cx, y: cy - maxRadius))
            crosshair.addLine(to: CGPoint(x: cx, y: cy + maxRadius))
            context.stroke(crosshair, with: .color(KTMColors.orange.opacity(0.05)), lineWidth: 1)
        }
    }
}

// ─── Bluetooth Orbital Icon ───────────────────────────────────────────

struct BluetoothOrbitalIcon: View {
    @State private var angle1: Double = 0
    @State private var angle2: Double = 360
    
    var body: some View {
        Canvas { context, size in
            let w = size.width
            let h = size.height
            let cx = w / 2
            let cy = h / 2
            let baseRadius = w * 0.22
            
            context.fill(Path(ellipseIn: CGRect(x: cx - baseRadius * 1.5, y: cy - baseRadius * 1.5, width: baseRadius * 3, height: baseRadius * 3)), with: .radialGradient(Gradient(colors: [KTMColors.orange.opacity(0.18), .clear]), center: CGPoint(x: cx, y: cy), startRadius: 0, endRadius: baseRadius * 1.5))
            
            var hexPath = Path()
            hexPath.move(to: CGPoint(x: cx, y: cy - baseRadius))
            hexPath.addLine(to: CGPoint(x: cx + baseRadius * 0.866, y: cy - baseRadius * 0.5))
            hexPath.addLine(to: CGPoint(x: cx + baseRadius * 0.866, y: cy + baseRadius * 0.5))
            hexPath.addLine(to: CGPoint(x: cx, y: cy + baseRadius))
            hexPath.addLine(to: CGPoint(x: cx - baseRadius * 0.866, y: cy + baseRadius * 0.5))
            hexPath.addLine(to: CGPoint(x: cx - baseRadius * 0.866, y: cy - baseRadius * 0.5))
            hexPath.closeSubpath()
            
            context.fill(hexPath, with: .color(KTMColors.orange.opacity(0.1)))
            context.stroke(hexPath, with: .color(KTMColors.orange), lineWidth: 2)
            
            let btLen = baseRadius * 0.5
            var btPath = Path()
            btPath.move(to: CGPoint(x: cx, y: cy - btLen))
            btPath.addLine(to: CGPoint(x: cx, y: cy + btLen))
            btPath.addLine(to: CGPoint(x: cx + btLen * 0.5, y: cy + btLen * 0.5))
            btPath.addLine(to: CGPoint(x: cx, y: cy))
            btPath.addLine(to: CGPoint(x: cx + btLen * 0.5, y: cy - btLen * 0.5))
            btPath.addLine(to: CGPoint(x: cx, y: cy - btLen))
            
            btPath.move(to: CGPoint(x: cx - btLen * 0.5, y: cy - btLen * 0.5))
            btPath.addLine(to: CGPoint(x: cx, y: cy))
            btPath.addLine(to: CGPoint(x: cx - btLen * 0.5, y: cy + btLen * 0.5))
            
            context.stroke(btPath, with: .color(KTMColors.orange), style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
            
            let r1 = baseRadius * 1.4
            let r2 = baseRadius * 1.8
            
            context.stroke(Path(ellipseIn: CGRect(x: cx - r1, y: cy - r1, width: r1 * 2, height: r1 * 2)), with: .color(KTMColors.orange.opacity(0.18)), lineWidth: 1)
            
            let rad1 = angle1 * .pi / 180
            let dot1X = cx + r1 * cos(rad1)
            let dot1Y = cy + r1 * sin(rad1)
            context.fill(Path(ellipseIn: CGRect(x: dot1X - 5, y: dot1Y - 5, width: 10, height: 10)), with: .color(KTMColors.orange))
            
            var dashedOrbit2 = Path()
            dashedOrbit2.addEllipse(in: CGRect(x: cx - r2, y: cy - r2, width: r2 * 2, height: r2 * 2))
            context.stroke(dashedOrbit2, with: .color(KTMColors.orange.opacity(0.12)), style: StrokeStyle(lineWidth: 1, dash: [12, 15]))
        }
        .onAppear {
            withAnimation(.linear(duration: 2.5).repeatForever(autoreverses: false)) {
                angle1 = 360
            }
            withAnimation(.linear(duration: 4.0).repeatForever(autoreverses: false)) {
                angle2 = 0
            }
        }
    }
}

// ─── Smart Navigation Animated Icon ─────────────────────────────────

struct SmartNavigationIcon: View {
    @State private var progress: CGFloat = 0
    
    var body: some View {
        Canvas { context, size in
            let w = size.width
            let h = size.height
            
            let gridLines = 6
            let xGap = w / CGFloat(gridLines + 1)
            let yGap = h / CGFloat(gridLines + 1)
            
            for i in 1...gridLines {
                var vLine = Path()
                vLine.move(to: CGPoint(x: CGFloat(i) * xGap, y: 0))
                vLine.addLine(to: CGPoint(x: CGFloat(i) * xGap, y: h))
                context.stroke(vLine, with: .color(KTMColors.surfaceHighlight.opacity(0.6)), lineWidth: 1)
                
                var hLine = Path()
                hLine.move(to: CGPoint(x: 0, y: CGFloat(i) * yGap))
                hLine.addLine(to: CGPoint(x: w, y: CGFloat(i) * yGap))
                context.stroke(hLine, with: .color(KTMColors.surfaceHighlight.opacity(0.6)), lineWidth: 1)
            }
            
            let nodes = [
                CGPoint(x: w * 0.15, y: h * 0.85),
                CGPoint(x: w * 0.35, y: h * 0.70),
                CGPoint(x: w * 0.25, y: h * 0.45),
                CGPoint(x: w * 0.70, y: h * 0.40),
                CGPoint(x: w * 0.55, y: h * 0.20),
                CGPoint(x: w * 0.85, y: h * 0.15)
            ]
            
            var routePath = Path()
            routePath.move(to: nodes[0])
            for i in 1..<nodes.count {
                routePath.addLine(to: nodes[i])
            }
            context.stroke(routePath, with: .color(KTMColors.orange.opacity(0.20)), style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round))
            
            let lastNode = nodes.last!
            context.fill(Path(ellipseIn: CGRect(x: lastNode.x - 6, y: lastNode.y - 6, width: 12, height: 12)), with: .color(KTMColors.orange))
            
            let totalSegments = nodes.count - 1
            let segmentProgress = progress * CGFloat(totalSegments)
            let currentSegIndex = min(max(Int(segmentProgress), 0), totalSegments - 1)
            let segT = segmentProgress - CGFloat(currentSegIndex)
            
            let pStart = nodes[currentSegIndex]
            let pEnd = nodes[currentSegIndex + 1]
            
            let currentPos = CGPoint(
                x: pStart.x + (pEnd.x - pStart.x) * segT,
                y: pStart.y + (pEnd.y - pStart.y) * segT
            )
            
            var completedPath = Path()
            completedPath.move(to: nodes[0])
            if currentSegIndex > 0 {
                for i in 1...currentSegIndex {
                    completedPath.addLine(to: nodes[i])
                }
            }
            completedPath.addLine(to: currentPos)
            context.stroke(completedPath, with: .color(KTMColors.orange), style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round))
        }
        .onAppear {
            withAnimation(.linear(duration: 4.0).repeatForever(autoreverses: false)) {
                progress = 1.0
            }
        }
    }
}

// ─── Slide 0: Language Selection Slide ─────────────────────────────

struct LanguageSelectionSlideView: View {
    @ObservedObject private var langManager = LanguageManager.shared
    
    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 20) {
                Spacer().frame(height: 10)
                
                // Header
                VStack(spacing: 8) {
                    HStack(spacing: 8) {
                        Text(KTMString("settings_section_localization"))
                            .font(KTMFonts.labelSmall(size: 10))
                            .fontWeight(.heavy)
                            .foregroundColor(KTMColors.black)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(KTMColors.orange)
                            .clipShape(KTMCutCornerShape(cutSize: 4))
                        
                        Text(KTMString("ready_to_race"))
                            .font(KTMFonts.labelSmall(size: 11))
                            .foregroundColor(KTMColors.orange)
                            .tracking(2.0)
                            .bold()
                    }
                    
                    Text(KTMString("onboarding_lang_title"))
                        .font(KTMFonts.titleLarge(size: 26)).italic()
                        .foregroundColor(KTMColors.textPrimary)
                        .tracking(1.0)
                    
                    Text(KTMString("onboarding_lang_sub"))
                        .font(KTMFonts.bodyRegular(size: 13))
                        .foregroundColor(KTMColors.textSecondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 24)
                }
                
                // 5 Language Cards
                VStack(spacing: 12) {
                    ForEach(LanguageManager.supportedLanguages) { lang in
                        let isSelected = langManager.currentLanguage == lang.code
                        Button(action: {
                            KTMHaptics.selection()
                            langManager.setLanguage(lang.code)
                        }) {
                            HStack(spacing: 16) {
                                Text(lang.flag)
                                    .font(.system(size: 26))
                                
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(lang.displayName)
                                        .font(KTMFonts.titleLarge(size: 16))
                                        .foregroundColor(isSelected ? KTMColors.textPrimary : KTMColors.textPrimary.opacity(0.85))
                                    Text(lang.englishName)
                                        .font(KTMFonts.bodyRegular(size: 12))
                                        .foregroundColor(isSelected ? KTMColors.orange : KTMColors.textSecondary)
                                }
                                
                                Spacer()
                                
                                ZStack {
                                    Circle()
                                        .stroke(isSelected ? KTMColors.orange : KTMColors.textSecondary.opacity(0.4), lineWidth: 1.5)
                                        .frame(width: 22, height: 22)
                                    
                                    if isSelected {
                                        Circle()
                                            .fill(KTMColors.orange)
                                            .frame(width: 12, height: 12)
                                    }
                                }
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 14)
                            .background(isSelected ? KTMColors.orange.opacity(0.12) : KTMColors.darkGray)
                            .clipShape(KTMCutCornerShape(cutSize: 8))
                            .overlay(
                                KTMCutCornerShape(cutSize: 8)
                                    .stroke(isSelected ? KTMColors.orange : KTMColors.surfaceHighlight, lineWidth: isSelected ? 1.5 : 1)
                            )
                        }
                        .buttonStyle(PlainButtonStyle())
                    }
                }
                .padding(.horizontal, 24)
                
                Spacer().frame(height: 20)
            }
        }
    }
}

// ─── Main Onboarding Screen ──────────────────────────────────────────

struct OnboardingView: View {
    let onComplete: () -> Void
    
    @State private var currentPage = 0
    @State private var showSetupGuide = false
    @State private var isAnimatingIn = false
    @AppStorage("ktm_selected_bike") private var selectedBike = "DUKE_390"
    @ObservedObject private var langManager = LanguageManager.shared
    
    var body: some View {
        ZStack {
            KTMColors.black.edgesIgnoringSafeArea(.all)
            
            // Dynamic Background Layers
            if currentPage == 1 {
                WelcomeSpeedParticles()
                    .edgesIgnoringSafeArea(.all)
            } else {
                HudRadarUnderlay()
                    .edgesIgnoringSafeArea(.all)
            }
            
            VStack(spacing: 0) {
                // Header (Top Controls)
                HStack {
                    Button(action: {
                        KTMHaptics.light()
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) {
                            showSetupGuide = true
                        }
                    }) {
                        HStack(spacing: 6) {
                            Image(systemName: "info.circle.fill")
                                .font(.system(size: 14, weight: .bold))
                            Text(KTMString("settings_setup_guide_title"))
                                .font(KTMFonts.bodyBold(size: 13))
                        }
                        .foregroundColor(KTMColors.orange)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(KTMColors.darkGray.opacity(0.8))
                        .clipShape(Capsule())
                        .overlay(Capsule().stroke(KTMColors.orange.opacity(0.4), lineWidth: 1))
                    }
                    .padding(.leading, 20)
                    .padding(.top, 12)
                    
                    Spacer()
                    
                    if currentPage < 4 {
                        Button(action: {
                            KTMHaptics.light()
                            onComplete()
                        }) {
                            Text(KTMString("btn_skip"))
                                .font(KTMFonts.labelSmall(size: 11))
                                .foregroundColor(KTMColors.textSecondary)
                                .tracking(1.5)
                                .padding(.trailing, 20)
                                .padding(.top, 12)
                        }
                    }
                }
                
                // Pager Content
                TabView(selection: $currentPage) {
                    // Slide 0: Language Selection
                    LanguageSelectionSlideView()
                        .tag(0)

                    // Slide 1: Hero Welcome
                    VStack(spacing: 0) {
                        Spacer()
                        
                        // Hero Logo & Badge
                        VStack(spacing: 16) {
                            ZStack {
                                Circle()
                                    .fill(KTMColors.orange.opacity(0.12))
                                    .frame(width: 140, height: 140)
                                    .blur(radius: 20)
                                
                                KTMImage.appLogo()
                                    .frame(height: 120)
                            }
                            .scaleEffect(isAnimatingIn ? 1.0 : 0.88)
                            .opacity(isAnimatingIn ? 1.0 : 0.0)
                            
                            VStack(spacing: 6) {
                                Text(KTMString("ready_to_race"))
                                    .font(KTMFonts.labelSmall(size: 11))
                                    .foregroundColor(KTMColors.orange)
                                    .tracking(2.5)
                                    .bold()
                                
                                Text(KTMString("ktm_connectivity"))
                                    .font(KTMFonts.titleLarge(size: 26)).italic()
                                    .foregroundColor(KTMColors.textPrimary)
                                    .tracking(1.0)
                            }
                            .offset(y: isAnimatingIn ? 0 : 15)
                            .opacity(isAnimatingIn ? 1.0 : 0.0)
                        }
                        
                        Spacer()
                        
                        // Feature Highlights Grid
                        VStack(spacing: 12) {
                            WelcomeFeatureRow(icon: "bluetooth", title: KTMString("ble_tft_link"), subtitle: KTMString("ble_tft_link_sub"))
                            WelcomeFeatureRow(icon: "location.fill", title: KTMString("smart_nav"), subtitle: KTMString("smart_nav_sub"))
                            WelcomeFeatureRow(icon: "map.fill", title: KTMString("gpx_tracker"), subtitle: KTMString("gpx_tracker_sub"))
                        }
                        .padding(.horizontal, 24)
                        .offset(y: isAnimatingIn ? 0 : 25)
                        .opacity(isAnimatingIn ? 1.0 : 0.0)
                        
                        Spacer()
                    }
                    .tag(1)
                    
                    // Slide 2: Connection
                    VStack(spacing: 32) {
                        Spacer()
                        
                        BluetoothOrbitalIcon()
                            .frame(width: 260, height: 260)
                        
                        VStack(spacing: 10) {
                            Text(KTMString("ble_tft_link"))
                                .font(KTMFonts.titleLarge(size: 24)).italic()
                                .foregroundColor(KTMColors.orange)
                                .multilineTextAlignment(.center)
                            
                            Text(KTMString("ble_conn_desc"))
                                .font(KTMFonts.bodyRegular(size: 14))
                                .foregroundColor(KTMColors.textSecondary)
                                .multilineTextAlignment(.center)
                                .lineSpacing(4)
                                .padding(.horizontal, 32)
                        }
                        
                        Spacer()
                    }
                    .tag(2)
                    
                    // Slide 3: Navigation
                    VStack(spacing: 32) {
                        Spacer()
                        
                        SmartNavigationIcon()
                            .frame(width: 240, height: 240)
                            .rotation3DEffect(.degrees(30), axis: (x: 1, y: 0, z: 0))
                            .rotation3DEffect(.degrees(-20), axis: (x: 0, y: 0, z: 1))
                        
                        VStack(spacing: 10) {
                            Text(KTMString("smart_nav"))
                                .font(KTMFonts.titleLarge(size: 24)).italic()
                                .foregroundColor(KTMColors.orange)
                                .multilineTextAlignment(.center)
                            
                            Text(KTMString("smart_nav_desc"))
                                .font(KTMFonts.bodyRegular(size: 14))
                                .foregroundColor(KTMColors.textSecondary)
                                .multilineTextAlignment(.center)
                                .lineSpacing(4)
                                .padding(.horizontal, 32)
                        }
                        
                        Spacer()
                    }
                    .tag(3)
                    
                    // Slide 4: Motorcycle Selection
                    ScrollView {
                        VStack(spacing: 24) {
                            VStack(spacing: 8) {
                                Text(KTMString("select_bike_title"))
                                    .font(KTMFonts.titleLarge(size: 22)).italic()
                                    .foregroundColor(KTMColors.orange)
                                    .multilineTextAlignment(.center)
                                
                                Text(KTMString("select_bike_sub"))
                                    .font(KTMFonts.bodyRegular(size: 14))
                                    .foregroundColor(KTMColors.textSecondary)
                                    .multilineTextAlignment(.center)
                            }
                            .padding(.top, 16)
                            .padding(.horizontal, 24)
                            
                            VStack(spacing: 14) {
                                BikeSelectionCard(id: "DUKE_390", title: "DUKE 390", subtitle: KTMString("bike_desc_duke_390"), image: "img_ktm_duke", isSelected: selectedBike == "DUKE_390") {
                                    KTMHaptics.medium()
                                    selectedBike = "DUKE_390"
                                }
                                BikeSelectionCard(id: "ADVENTURE_390", title: "390 ADVENTURE", subtitle: KTMString("bike_desc_adv_390"), image: "img_ktm_adventure", isSelected: selectedBike == "ADVENTURE_390" || selectedBike == "ADV_390") {
                                    KTMHaptics.medium()
                                    selectedBike = "ADVENTURE_390"
                                }
                                BikeSelectionCard(id: "DUKE_250", title: "DUKE 250", subtitle: KTMString("bike_desc_duke_250"), image: "img_ktm_duke_250", isSelected: selectedBike == "DUKE_250") {
                                    KTMHaptics.medium()
                                    selectedBike = "DUKE_250"
                                }
                                BikeSelectionCard(id: "ADVENTURE_250", title: "250 ADVENTURE", subtitle: KTMString("bike_desc_adv_250"), image: "img_ktm_adventure_250", isSelected: selectedBike == "ADVENTURE_250" || selectedBike == "ADV_250") {
                                    KTMHaptics.medium()
                                    selectedBike = "ADVENTURE_250"
                                }
                                BikeSelectionCard(id: "ENDURO_390", title: "390 ENDURO R", subtitle: KTMString("bike_desc_enduro_390"), image: "img_ktm_enduro_390", isSelected: selectedBike == "ENDURO_390") {
                                    KTMHaptics.medium()
                                    selectedBike = "ENDURO_390"
                                }
                                BikeSelectionCard(id: "SMC_R", title: "390 SMC R", subtitle: KTMString("bike_desc_smc_r"), image: "img_ktm_smc_r", isSelected: selectedBike == "SMC_R") {
                                    KTMHaptics.medium()
                                    selectedBike = "SMC_R"
                                }
                            }
                            .padding(.horizontal, 24)
                            .padding(.bottom, 24)
                        }
                    }
                    .tag(4)
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
                
                // Indicators & Next Button
                VStack(spacing: 20) {
                    HStack(spacing: 8) {
                        ForEach(0..<5, id: \.self) { idx in
                            let isSelected = currentPage == idx
                            Capsule()
                                .fill(isSelected ? KTMColors.orange : KTMColors.surfaceHighlight)
                                .frame(width: isSelected ? 22 : 8, height: 8)
                                .animation(.spring(response: 0.35, dampingFraction: 0.65), value: currentPage)
                        }
                    }
                    
                    KTMButton(
                        text: currentPage == 4 ? KTMString("btn_get_started") : KTMString("btn_continue"),
                        icon: currentPage == 4 ? "arrow.right.circle.fill" : "chevron.right"
                    ) {
                        KTMHaptics.medium()
                        if currentPage < 4 {
                            withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                                currentPage += 1
                            }
                        } else {
                            onComplete()
                        }
                    }
                    .padding(.horizontal, 24)
                }
                .padding(.bottom, 32)
            }
            
            if showSetupGuide {
                SetupGuideDialog(initialSectionIndex: 0) {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) {
                        showSetupGuide = false
                    }
                }
            }
        }
        .onAppear {
            withAnimation(.spring(response: 0.6, dampingFraction: 0.75).delay(0.1)) {
                isAnimatingIn = true
            }
        }
    }
}

// ─── Custom UI Helpers ────────────────────────────────────────────────

struct WelcomeFeatureRow: View {
    let icon: String
    let title: String
    let subtitle: String
    
    var body: some View {
        HStack(spacing: 14) {
            ZStack {
                KTMCutCornerShape(cutSize: 6)
                    .stroke(KTMColors.orange.opacity(0.4), lineWidth: 1)
                    .background(KTMCutCornerShape(cutSize: 6).fill(KTMColors.orangeSubtle))
                    .frame(width: 44, height: 44)
                
                if icon == "bluetooth" {
                    KTMBluetoothIcon()
                        .foregroundColor(KTMColors.orange)
                        .frame(width: 16, height: 20)
                } else {
                    Image(systemName: icon)
                        .foregroundColor(KTMColors.orange)
                        .font(.system(size: 18, weight: .bold))
                }
            }
            
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(KTMFonts.titleLarge(size: 14))
                    .foregroundColor(KTMColors.textPrimary)
                Text(subtitle)
                    .font(KTMFonts.bodyRegular(size: 12))
                    .foregroundColor(KTMColors.textSecondary)
            }
            Spacer()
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

struct BikeSelectionCard: View {
    let id: String
    let title: String
    let subtitle: String
    let image: String
    let isSelected: Bool
    let action: () -> Void
    
    var body: some View {
        KTMTactileButton(action: action) {
            HStack(spacing: 16) {
                KTMImage.bikeImage(named: image)
                    .frame(width: 130, height: 90)
                
                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(KTMFonts.titleLarge(size: 18))
                        .foregroundColor(isSelected ? KTMColors.orange : KTMColors.textPrimary)
                    
                    Text(subtitle)
                        .font(KTMFonts.labelSmall(size: 11))
                        .foregroundColor(KTMColors.textSecondary)
                    
                    if isSelected {
                        Spacer().frame(height: 6)
                        
                        Text(KTMString("badge_selected"))
                            .font(KTMFonts.labelSmall(size: 9))
                            .foregroundColor(KTMColors.black)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(KTMColors.orange)
                            .clipShape(KTMCutCornerShape(cutSize: 4))
                    }
                }
                Spacer()
            }
            .padding(.all, 12)
            .background(
                LinearGradient(
                    colors: isSelected ? [KTMColors.orange.opacity(0.15), KTMColors.black] : [KTMColors.darkGray, KTMColors.black],
                    startPoint: .leading, endPoint: .trailing
                )
            )
            .clipShape(KTMCutCornerShape(cutSize: 12, topLeading: false, topTrailing: true, bottomLeading: true, bottomTrailing: false))
            .overlay(
                KTMCutCornerShape(cutSize: 12, topLeading: false, topTrailing: true, bottomLeading: true, bottomTrailing: false)
                    .stroke(isSelected ? KTMColors.orange : KTMColors.surfaceHighlight, lineWidth: isSelected ? 2 : 1)
            )
        }
    }
}
