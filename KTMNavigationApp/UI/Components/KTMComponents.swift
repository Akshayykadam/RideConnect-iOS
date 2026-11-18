import SwiftUI

// ─── Custom Click Haptic & Button Styling ────────────────────────────

struct KTMTactileButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.975 : 1.0)
            .animation(.spring(response: 0.18, dampingFraction: 0.8), value: configuration.isPressed)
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
            KTMHaptics.medium()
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
            .background(Color(red: 0.08, green: 0.09, blue: 0.12))
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .shadow(color: Color.black.opacity(0.3), radius: 8, x: 0, y: 3)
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
                    .font(KTMFonts.titleLarge(size: 15))
                if let icon = icon {
                    Image(systemName: icon)
                        .font(.system(size: 14, weight: .bold))
                }
            }
            .foregroundColor(outlined ? (enabled ? KTMColors.orange : KTMColors.textTertiary) : (enabled ? KTMColors.black : KTMColors.textTertiary))
            .padding(.vertical, 16)
            .frame(maxWidth: .infinity)
            .background(outlined ? KTMColors.darkGray : (enabled ? KTMColors.orange : KTMColors.surfaceHighlight))
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                Group {
                    if outlined {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(enabled ? KTMColors.orange : KTMColors.textTertiary, lineWidth: 1)
                    }
                }
            )
            .shadow(color: enabled && !outlined ? KTMColors.orange.opacity(0.2) : Color.clear, radius: 8, x: 0, y: 3)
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
            }
        }
    }
    
    static func guideImage(named name: String) -> some View {
        Group {
            if let path = Bundle.main.path(forResource: name, ofType: "png") ?? Bundle.main.path(forResource: name, ofType: "webp"),
               let uiImage = UIImage(contentsOfFile: path) {
                Image(uiImage: uiImage)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
            } else {
                Image(systemName: "hand.tap.fill")
                    .resizable()
                    .aspectRatio(contentMode: .fit)
            }
        }
    }
    
    static func splashTextLogo() -> some View {
        Group {
            if let path = Bundle.main.path(forResource: "splash_text_logo", ofType: "png"),
               let uiImage = UIImage(contentsOfFile: path) {
                Image(uiImage: uiImage)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
            } else if let path = Bundle.main.path(forResource: "AppLogo", ofType: "png") ?? Bundle.main.path(forResource: "RideConnect", ofType: "png"),
                      let uiImage = UIImage(contentsOfFile: path) {
                Image(uiImage: uiImage)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
            } else {
                Text("RIDECONNECT")
                    .font(KTMFonts.titleLarge(size: 28))
                    .foregroundColor(KTMColors.orange)
            }
        }
    }

    static func appLogo() -> some View {
        Group {
            if let path = Bundle.main.path(forResource: "AppLogo", ofType: "png") ?? Bundle.main.path(forResource: "appstore", ofType: "png") ?? Bundle.main.path(forResource: "RideConnect", ofType: "png"),
               let uiImage = UIImage(contentsOfFile: path) {
                Image(uiImage: uiImage)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 28, style: .continuous)
                            .stroke(KTMColors.surfaceHighlight, lineWidth: 1)
                    )
            } else if let uiImage = UIImage(contentsOfFile: "/Users/akshaykadam/Desktop/RideConnect/AppIcons/appstore.png") {
                Image(uiImage: uiImage)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
            } else {
                Image(systemName: "location.fill")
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

// ─── Haptic Generator Helper ──────────────────────────────────────────

struct KTMHaptics {
    private static let lightGen = UIImpactFeedbackGenerator(style: .light)
    private static let mediumGen = UIImpactFeedbackGenerator(style: .medium)
    private static let heavyGen = UIImpactFeedbackGenerator(style: .heavy)
    private static let selectionGen = UISelectionFeedbackGenerator()
    private static let notifyGen = UINotificationFeedbackGenerator()
    
    static func light() {
        lightGen.impactOccurred()
    }
    
    static func medium() {
        mediumGen.impactOccurred()
    }
    
    static func heavy() {
        heavyGen.impactOccurred()
    }
    
    static func selection() {
        selectionGen.selectionChanged()
    }
    
    static func success() {
        notifyGen.notificationOccurred(.success)
    }
    
    static func warning() {
        notifyGen.notificationOccurred(.warning)
    }
    
    static func error() {
        notifyGen.notificationOccurred(.error)
    }
}

// ─── Cached Date Formatters ──────────────────────────────────────────

struct KTMDateFormatters {
    static let dateTime: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "dd MMM yyyy - hh:mm a"
        return formatter
    }()
    
    static let time: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        return formatter
    }()
    
    static let dateOnly: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "dd MMM yyyy"
        return formatter
    }()

    static let mediumDate: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        return formatter
    }()

    static let shortDate: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .short
        formatter.timeStyle = .none
        return formatter
    }()
}


// ─── Status Badge Component ──────────────────────────────────────────

struct KTMStatusBadge: View {
    let title: String
    let color: Color
    var pulse: Bool = false
    
    @State private var isPulsing = false
    
    var body: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(color)
                .frame(width: 7, height: 7)
                .scaleEffect(pulse && isPulsing ? 1.3 : 1.0)
                .opacity(pulse && isPulsing ? 0.7 : 1.0)
            
            Text(title.uppercased())
                .font(KTMFonts.labelSmall(size: 9))
                .foregroundColor(KTMColors.black)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 4)
        .background(color)
        .clipShape(Capsule())
        .onAppear {
            if pulse {
                withAnimation(.easeInOut(duration: 1.0).repeatForever(autoreverses: true)) {
                    isPulsing = true
                }
            }
        }
    }
}

// ─── Empty State View Component ───────────────────────────────────────

struct KTMEmptyStateView: View {
    let iconName: String
    let title: String
    let description: String
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil
    
    var body: some View {
        VStack(spacing: 16) {
            ZStack {
                Circle()
                    .fill(KTMColors.darkGray)
                    .frame(width: 80, height: 80)
                
                Image(systemName: iconName)
                    .font(.system(size: 32, weight: .semibold))
                    .foregroundColor(KTMColors.orange)
            }
            
            VStack(spacing: 6) {
                Text(title)
                    .font(KTMFonts.titleLarge(size: 18))
                    .foregroundColor(KTMColors.textPrimary)
                
                Text(description)
                    .font(KTMFonts.bodyRegular(size: 14))
                    .foregroundColor(KTMColors.textSecondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 32)
            }
            
            if let actionTitle = actionTitle, let action = action {
                KTMButton(text: actionTitle, outlined: true) {
                    KTMHaptics.medium()
                    action()
                }
                .frame(maxWidth: 220)
                .padding(.top, 8)
            }
        }
        .padding(.vertical, 40)
    }
}

// ─── Top Notification Banner Alert ───────────────────────────────────

struct KTMBannerAlert: View {
    let message: String
    let iconName: String
    let color: Color
    let onDismiss: () -> Void
    
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: iconName)
                .font(.system(size: 18, weight: .bold))
                .foregroundColor(color)
            
            Text(message)
                .font(KTMFonts.bodyMedium(size: 13))
                .foregroundColor(KTMColors.textPrimary)
                .lineLimit(2)
            
            Spacer()
            
            Button(action: onDismiss) {
                Image(systemName: "xmark")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(KTMColors.textTertiary)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(KTMColors.darkGray)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .shadow(color: Color.black.opacity(0.4), radius: 8, x: 0, y: 4)
        .padding(.horizontal, 16)
    }
}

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

struct KTMBluetoothOffIcon: View {
    var color: Color = KTMColors.error
    
    var body: some View {
        ZStack {
            KTMBluetoothIcon()
                .foregroundColor(color)
                .frame(width: 18, height: 24)
            
            Rectangle()
                .fill(color)
                .frame(width: 2.2, height: 28)
                .rotationEffect(.degrees(-45))
        }
        .frame(width: 24, height: 28)
    }
}



