import SwiftUI

// ─── Custom Click Haptic & Button Styling ────────────────────────────

struct KTMTactileButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.96 : 1.0)
            .animation(.spring(response: 0.2, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

struct KTMTactileButton<Content: View>: View {
    let action: () -> Void
    let content: Content
    
    init(action: @escaping () -> Void, @ViewBuilder content: () -> Content) {
        self.action = action
        self.content = content()
    }
    
    var body: some View {
        Button(action: {
            let impact = UIImpactFeedbackGenerator(style: .medium)
            impact.impactOccurred()
            action()
        }) {
            content
        }
        .buttonStyle(KTMTactileButtonStyle())
    }
}

// ─── Custom Cut-Corner Styling ───────────────────────────────────────

struct KTMCutCornerShape: Shape {
    var cutSize: CGFloat = 12
    var topLeading: Bool = true
    var topTrailing: Bool = false
    var bottomLeading: Bool = false
    var bottomTrailing: Bool = true
    
    init(cutSize: CGFloat = 12, topLeading: Bool = true, topTrailing: Bool = false, bottomLeading: Bool = false, bottomTrailing: Bool = true) {
        self.cutSize = cutSize
        self.topLeading = topLeading
        self.topTrailing = topTrailing
        self.bottomLeading = bottomLeading
        self.bottomTrailing = bottomTrailing
    }
    
    init(cutSize: CGFloat) {
        self.init(cutSize: cutSize, topLeading: true, topTrailing: false, bottomLeading: false, bottomTrailing: true)
    }
    
    func path(in rect: CGRect) -> Path {
        var path = Path()
        
        let startX = topLeading ? rect.minX + cutSize : rect.minX
        path.move(to: CGPoint(x: startX, y: rect.minY))
        
        let topRightX = topTrailing ? rect.maxX - cutSize : rect.maxX
        path.addLine(to: CGPoint(x: topRightX, y: rect.minY))
        if topTrailing {
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + cutSize))
        }
        
        let bottomRightY = bottomTrailing ? rect.maxY - cutSize : rect.maxY
        path.addLine(to: CGPoint(x: rect.maxX, y: bottomRightY))
        if bottomTrailing {
            path.addLine(to: CGPoint(x: rect.maxX - cutSize, y: rect.maxY))
        }
        
        let bottomLeftX = bottomLeading ? rect.minX + cutSize : rect.minX
        path.addLine(to: CGPoint(x: bottomLeftX, y: rect.maxY))
        if bottomLeading {
            path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY - cutSize))
        }
        
        let topLeftY = topLeading ? rect.minY + cutSize : rect.minY
        path.addLine(to: CGPoint(x: rect.minX, y: topLeftY))
        
        path.closeSubpath()
        return path
    }
}

// ─── Premium Card Wrapper ────────────────────────────────────────────

struct KTMCard<Content: View>: View {
    let content: Content
    
    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }
    
    var body: some View {
        content
            .padding()
            .background(KTMColors.darkGray)
            .clipShape(KTMCutCornerShape(cutSize: 8))
            .overlay(
                KTMCutCornerShape(cutSize: 8)
                    .stroke(KTMColors.surfaceHighlight, lineWidth: 1)
            )
    }
}

// ─── Custom KTM Button ───────────────────────────────────────────────

struct KTMButton: View {
    let text: String
    var icon: String? = nil
    var outlined: Bool = false
    var enabled: Bool = true
    let action: () -> Void
    
    var body: some View {
        KTMTactileButton(action: {
            if enabled { action() }
        }) {
            HStack(spacing: 8) {
                Text(text)
                    .font(KTMFonts.titleLarge(size: 14))
                if let icon = icon {
                    Image(systemName: icon)
                        .font(.system(size: 14, weight: .bold))
                }
            }
            .foregroundColor(outlined ? (enabled ? KTMColors.orange : KTMColors.textTertiary) : (enabled ? KTMColors.black : KTMColors.textTertiary))
            .padding(.vertical, 16)
            .frame(maxWidth: .infinity)
            .background(outlined ? KTMColors.darkGray : (enabled ? KTMColors.orange : KTMColors.surfaceHighlight))
            .clipShape(KTMCutCornerShape(cutSize: 8))
            .overlay(
                KTMCutCornerShape(cutSize: 8)
                    .stroke(outlined ? (enabled ? KTMColors.orange : KTMColors.textTertiary) : Color.clear, lineWidth: 1.5)
            )
        }
        .disabled(!enabled)
    }
}

// ─── Custom KTM Image Loader ─────────────────────────────────────────

struct KTMImage {
    static func bikeImage(named name: String) -> some View {
        return Group {
            if let path = Bundle.main.path(forResource: name, ofType: "png"),
               let uiImage = UIImage(contentsOfFile: path) {
                Image(uiImage: uiImage)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
            } else {
                Image(systemName: "motorcycle")
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .foregroundColor(KTMColors.orange)
            }
        }
    }
    
    static func appLogo() -> some View {
        Group {
            if let path = Bundle.main.path(forResource: "RideConnect", ofType: "png"),
               let uiImage = UIImage(contentsOfFile: path) {
                Image(uiImage: uiImage)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
            } else {
                Image(systemName: "poweroutlet.type.k")
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .foregroundColor(KTMColors.orange)
            }
        }
    }
}

// ─── Gauge Dial View (for Telemetry) ─────────────────────────────────

struct KTMRpmGauge: View {
    let value: Int
    let maxRpm: Int = 12000
    
    var body: some View {
        VStack(spacing: 8) {
            ZStack {
                // Background Track
                Circle()
                    .trim(from: 0.15, to: 0.85)
                    .stroke(KTMColors.surfaceHighlight, style: StrokeStyle(lineWidth: 16, lineCap: .round))
                    .rotationEffect(.degrees(90))
                    .frame(width: 180, height: 180)
                
                // Progress Track
                Circle()
                    .trim(from: 0.15, to: 0.15 + (0.70 * CGFloat(min(value, maxRpm)) / CGFloat(maxRpm)))
                    .stroke(
                        AngularGradient(colors: [KTMColors.orange, KTMColors.orangeLight, KTMColors.error], center: .center),
                        style: StrokeStyle(lineWidth: 16, lineCap: .round)
                    )
                    .rotationEffect(.degrees(90))
                    .frame(width: 180, height: 180)
                    .animation(.easeOut(duration: 0.15), value: value)
                
                // RPM Text
                VStack(spacing: 2) {
                    Text("\(value)")
                        .font(KTMFonts.titleLarge(size: 32))
                        .foregroundColor(KTMColors.textPrimary)
                    Text("RPM")
                        .font(KTMFonts.labelSmall(size: 12))
                        .foregroundColor(KTMColors.textTertiary)
                }
            }
        }
    }
}

// ─── Bluetooth Custom Vector Icon ─────────────────────────────────────

struct KTMBluetoothIcon: View {
    var body: some View {
        GeometryReader { geo in
            Path { path in
                let w = geo.size.width
                let h = geo.size.height
                
                path.move(to: CGPoint(x: w * 0.32, y: h * 0.73))
                path.addLine(to: CGPoint(x: w * 0.68, y: h * 0.37))
                path.addLine(to: CGPoint(x: w * 0.5, y: h * 0.15))
                path.addLine(to: CGPoint(x: w * 0.5, y: h * 0.85))
                path.addLine(to: CGPoint(x: w * 0.68, y: h * 0.63))
                path.addLine(to: CGPoint(x: w * 0.32, y: h * 0.27))
            }
            .stroke(style: StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round))
        }
    }
}
