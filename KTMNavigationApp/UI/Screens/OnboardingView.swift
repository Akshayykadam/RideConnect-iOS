import SwiftUI

// ─── Slide 0: Welcome Slide Particles ─────────────────────────────────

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

// ─── Slide 1 & 2: Radar Underlay Background ───────────────────────────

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
            
            let tickCount = 8
            for i in 0..<tickCount {
                let angle = CGFloat(i) * (2 * .pi / CGFloat(tickCount))
                let startR = maxRadius * 0.9
                let endR = maxRadius * 0.95
                
                let startX = cx + startR * cos(angle)
                let startY = cy + startR * sin(angle)
                let endX = cx + endR * cos(angle)
                let endY = cy + endR * sin(angle)
                
                var tick = Path()
                tick.move(to: CGPoint(x: startX, y: startY))
                tick.addLine(to: CGPoint(x: endX, y: endY))
                context.stroke(tick, with: .color(KTMColors.orange.opacity(0.08)), lineWidth: 1.5)
            }
        }
    }
}

// ─── Slide 1: Bluetooth Orbital Icon ─────────────────────────────────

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
            
            context.fill(Path(ellipseIn: CGRect(x: cx - baseRadius * 1.5, y: cy - baseRadius * 1.5, width: baseRadius * 3, height: baseRadius * 3)), with: .radialGradient(Gradient(colors: [KTMColors.orange.opacity(0.15), .clear]), center: CGPoint(x: cx, y: cy), startRadius: 0, endRadius: baseRadius * 1.5))
            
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
            let r3 = baseRadius * 2.2
            
            context.stroke(Path(ellipseIn: CGRect(x: cx - r1, y: cy - r1, width: r1 * 2, height: r1 * 2)), with: .color(KTMColors.orange.opacity(0.18)), lineWidth: 1)
            
            let rad1 = angle1 * .pi / 180
            let dot1X = cx + r1 * cos(rad1)
            let dot1Y = cy + r1 * sin(rad1)
            context.fill(Path(ellipseIn: CGRect(x: dot1X - 5, y: dot1Y - 5, width: 10, height: 10)), with: .color(KTMColors.orange))
            context.stroke(Path(ellipseIn: CGRect(x: dot1X - 9, y: dot1Y - 9, width: 18, height: 18)), with: .color(KTMColors.orange.opacity(0.3)), lineWidth: 2)
            
            var dashedOrbit2 = Path()
            dashedOrbit2.addEllipse(in: CGRect(x: cx - r2, y: cy - r2, width: r2 * 2, height: r2 * 2))
            context.stroke(dashedOrbit2, with: .color(KTMColors.orange.opacity(0.12)), style: StrokeStyle(lineWidth: 1, dash: [12, 15]))
            
            let rad2 = angle2 * .pi / 180
            let dot2X = cx + r2 * cos(rad2)
            let dot2Y = cy + r2 * sin(rad2)
            context.fill(Path(ellipseIn: CGRect(x: dot2X - 4, y: dot2Y - 4, width: 8, height: 8)), with: .color(KTMColors.orangeLight))
            
            var arc1 = Path()
            arc1.addArc(center: CGPoint(x: cx, y: cy), radius: r3, startAngle: .degrees(angle1), endAngle: .degrees(angle1 + 100), clockwise: false)
            context.stroke(arc1, with: .color(KTMColors.orangeSubtle.opacity(0.15)), style: StrokeStyle(lineWidth: 1.5, dash: [6, 12]))
            
            var arc2 = Path()
            arc2.addArc(center: CGPoint(x: cx, y: cy), radius: r3, startAngle: .degrees(angle2), endAngle: .degrees(angle2 + 60), clockwise: false)
            context.stroke(arc2, with: .color(KTMColors.orangeSubtle.opacity(0.15)), style: StrokeStyle(lineWidth: 1.5))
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

// ─── Slide 2: Smart Navigation Icon ─────────────────────────────────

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
            context.stroke(routePath, with: .color(KTMColors.orange.opacity(0.18)), style: StrokeStyle(lineWidth: 8, lineCap: .round, lineJoin: .round))
            context.stroke(routePath, with: .color(KTMColors.orange.opacity(0.20)), style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round))
            
            let lastNode = nodes.last!
            context.fill(Path(ellipseIn: CGRect(x: lastNode.x - 6, y: lastNode.y - 6, width: 12, height: 12)), with: .color(KTMColors.orange))
            context.stroke(Path(ellipseIn: CGRect(x: lastNode.x - 12, y: lastNode.y - 12, width: 24, height: 24)), with: .color(KTMColors.orange.opacity(0.25)), lineWidth: 2)
            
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
            
            let dx = pEnd.x - pStart.x
            let dy = pEnd.y - pStart.y
            let angleRad = atan2(dy, dx)
            
            let chevronSize: CGFloat = 9
            var chevronPath = Path()
            chevronPath.move(to: CGPoint(x: chevronSize * 1.3, y: 0))
            chevronPath.addLine(to: CGPoint(x: -chevronSize * 0.8, y: -chevronSize * 0.8))
            chevronPath.addLine(to: CGPoint(x: -chevronSize * 0.3, y: 0))
            chevronPath.addLine(to: CGPoint(x: -chevronSize * 0.8, y: chevronSize * 0.8))
            chevronPath.closeSubpath()
            
            var transform = CGAffineTransform.identity
            transform = transform.translatedBy(x: currentPos.x, y: currentPos.y)
            transform = transform.rotated(by: angleRad)
            
            let transformedChevron = chevronPath.applying(transform)
            context.fill(transformedChevron, with: .color(KTMColors.orange))
        }
        .onAppear {
            withAnimation(.linear(duration: 4.0).repeatForever(autoreverses: false)) {
                progress = 1.0
            }
        }
    }
}

// ─── OnboardingView Main Screen ──────────────────────────────────────

struct OnboardingView: View {
    let onComplete: () -> Void
    
    @State private var currentPage = 0
    @AppStorage("ktm_selected_bike") private var selectedBike = "DUKE_390"
    
    var body: some View {
        ZStack {
            KTMColors.black.edgesIgnoringSafeArea(.all)
            
            // Background overlays based on slide
            if currentPage == 0 {
                WelcomeSpeedParticles()
                    .edgesIgnoringSafeArea(.all)
            } else if currentPage == 1 || currentPage == 2 {
                HudRadarUnderlay()
                    .edgesIgnoringSafeArea(.all)
            }
            
            VStack(spacing: 0) {
                // Header (Skip button on slides 0, 1, 2)
                HStack {
                    Spacer()
                    if currentPage < 3 {
                        Button("Skip") {
                            onComplete()
                        }
                        .font(KTMFonts.bodyBold(size: 14))
                        .foregroundColor(KTMColors.textSecondary)
                        .padding()
                    } else {
                        Spacer().frame(height: 52)
                    }
                }
                
                // Pager Area
                TabView(selection: $currentPage) {
                    // Slide 0: Welcome Slide
                    VStack(spacing: 0) {
                        Spacer()
                        
                        // Title
                        VStack(spacing: 0) {
                            Text("RIDE")
                                .font(KTMFonts.titleLarge(size: 52)).italic()
                                .foregroundColor(KTMColors.orange)
                                .tracking(-0.5)
                            Text("CONNECT")
                                .font(KTMFonts.titleLarge(size: 52)).italic()
                                .foregroundColor(KTMColors.textPrimary)
                                .tracking(-0.5)
                            Text("/ FOR KTM")
                                .font(KTMFonts.titleMedium(size: 16)).italic()
                                .foregroundColor(KTMColors.textSecondary)
                                .tracking(1.0)
                        }
                        
                        Spacer()
                        
                        // Features List
                        VStack(spacing: 12) {
                            WelcomeFeatureRow(icon: "bluetooth", title: "CONNECT.", subtitle: "Pair your bike seamlessly.")
                            WelcomeFeatureRow(icon: "mappin.and.ellipse", title: "NAVIGATE.", subtitle: "Find your way with confidence.")
                            WelcomeFeatureRow(icon: "gauge.with.needle", title: "RIDE.", subtitle: "Track, analyze and elevate every ride.")
                        }
                        .padding(.horizontal, 24)
                        
                        Spacer()
                    }
                    .tag(0)
                    
                    // Slide 1: Connection Slide
                    VStack(spacing: 32) {
                        Spacer()
                        
                        BluetoothOrbitalIcon()
                            .frame(width: 280, height: 280)
                        
                        VStack(spacing: 12) {
                            HStack(spacing: 8) {
                                Text("SEAMLESS")
                                    .font(KTMFonts.titleLarge(size: 26)).italic()
                                    .foregroundColor(KTMColors.textPrimary)
                                    .tracking(-0.2)
                                Text("CONNECTION")
                                    .font(KTMFonts.titleLarge(size: 26)).italic()
                                    .foregroundColor(KTMColors.orange)
                                    .tracking(-0.2)
                            }
                            
                            Text("Connect your KTM Dashboard instantly via Bluetooth and stay in sync on every ride.")
                                .font(KTMFonts.bodyRegular(size: 14))
                                .foregroundColor(KTMColors.textSecondary)
                                .multilineTextAlignment(.center)
                                .lineSpacing(4)
                                .padding(.horizontal, 32)
                        }
                        
                        Spacer()
                    }
                    .tag(1)
                    
                    // Slide 2: Navigation Slide
                    VStack(spacing: 32) {
                        Spacer()
                        
                        SmartNavigationIcon()
                            .frame(width: 250, height: 250)
                            .rotation3DEffect(.degrees(35), axis: (x: 1, y: 0, z: 0))
                            .rotation3DEffect(.degrees(-22), axis: (x: 0, y: 0, z: 1))
                            .padding(.bottom, 24)
                        
                        VStack(spacing: 12) {
                            HStack(spacing: 8) {
                                Text("SMART")
                                    .font(KTMFonts.titleLarge(size: 26)).italic()
                                    .foregroundColor(KTMColors.textPrimary)
                                    .tracking(-0.2)
                                Text("NAVIGATION")
                                    .font(KTMFonts.titleLarge(size: 26)).italic()
                                    .foregroundColor(KTMColors.orange)
                                    .tracking(-0.2)
                            }
                            
                            Text("Get turn-by-turn directions, live traffic updates, and ETA right on your dashboard.")
                                .font(KTMFonts.bodyRegular(size: 14))
                                .foregroundColor(KTMColors.textSecondary)
                                .multilineTextAlignment(.center)
                                .lineSpacing(4)
                                .padding(.horizontal, 32)
                        }
                        
                        Spacer()
                    }
                    .tag(2)
                    
                    // Slide 3: Bike Selection Slide
                    ScrollView {
                        VStack(spacing: 24) {
                            VStack(spacing: 8) {
                                HStack(spacing: 8) {
                                    Text("SELECT YOUR")
                                        .font(KTMFonts.titleLarge(size: 24)).italic()
                                        .foregroundColor(KTMColors.textPrimary)
                                        .tracking(-0.2)
                                    Text("MOTORCYCLE")
                                        .font(KTMFonts.titleLarge(size: 24)).italic()
                                        .foregroundColor(KTMColors.orange)
                                        .tracking(-0.2)
                                }
                                
                                Text("Choose your KTM to personalize the experience.")
                                    .font(KTMFonts.bodyRegular(size: 14))
                                    .foregroundColor(KTMColors.textSecondary)
                                    .multilineTextAlignment(.center)
                            }
                            .padding(.top, 16)
                            .padding(.horizontal, 24)
                            
                            VStack(spacing: 16) {
                                BikeSelectionCard(id: "DUKE_390", title: "DUKE 390", subtitle: "Naked streetfighter", image: "img_ktm_duke", isSelected: selectedBike == "DUKE_390") {
                                    selectedBike = "DUKE_390"
                                }
                                
                                BikeSelectionCard(id: "ADVENTURE_390", title: "390 ADVENTURE", subtitle: "Travel Enduro", image: "img_ktm_adventure", isSelected: selectedBike == "ADVENTURE_390") {
                                    selectedBike = "ADVENTURE_390"
                                }
                                
                                BikeSelectionCard(id: "DUKE_250", title: "DUKE 250", subtitle: "Naked streetfighter", image: "img_ktm_duke_250", isSelected: selectedBike == "DUKE_250") {
                                    selectedBike = "DUKE_250"
                                }
                                
                                BikeSelectionCard(id: "ADVENTURE_250", title: "250 ADVENTURE", subtitle: "Travel Enduro", image: "img_ktm_adventure_250", isSelected: selectedBike == "ADVENTURE_250") {
                                    selectedBike = "ADVENTURE_250"
                                }
                            }
                            .padding(.horizontal, 24)
                            .padding(.bottom, 24)
                        }
                    }
                    .tag(3)
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
                
                // Indicators & Next Button
                VStack(spacing: 24) {
                    // Custom Capsule Indicator
                    HStack(spacing: 8) {
                        ForEach(0..<4, id: \.self) { idx in
                            let isSelected = currentPage == idx
                            Capsule()
                                .fill(isSelected ? KTMColors.orange : KTMColors.surfaceHighlight)
                                .frame(width: isSelected ? 20 : 8, height: 8)
                                .animation(.spring(response: 0.4, dampingFraction: 0.6), value: currentPage)
                        }
                    }
                    
                    // Orange Styled CTA Button
                    KTMButton(
                        text: currentPage == 3 ? "GET STARTED" : "NEXT",
                        icon: currentPage == 3 ? nil : "chevron.right"
                    ) {
                        if currentPage < 3 {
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
        }
    }
}

// ─── Custom UI Helper Rows & Cards for Onboarding ────────────────────

struct WelcomeFeatureRow: View {
    let icon: String
    let title: String
    let subtitle: String
    
    var body: some View {
        HStack(spacing: 16) {
            // Cut-corner border icon container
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
                    .font(KTMFonts.titleLarge(size: 15))
                    .foregroundColor(KTMColors.textPrimary)
                Text(subtitle)
                    .font(KTMFonts.bodyRegular(size: 13))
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
                        
                        Text("SELECTED")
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
