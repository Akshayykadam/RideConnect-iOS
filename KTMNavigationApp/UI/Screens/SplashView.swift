import SwiftUI

/// High-energy KTM digital splash screen matching Android design 1:1.
/// Features a dynamic digital glitch canvas background, spring-scaled logo,
/// and a custom 9-segment slanted progress bar with letter-spaced loading title.
struct SplashView: View {
    let onFinished: () -> Void
    
    @State private var scale: CGFloat = 0.8
    @State private var opacity: Double = 0.0
    @State private var progress: Double = 0.0
    @State private var frameSeed: Int = 0
    
    // 250ms flicker timer for high-frequency digital glitch effect
    private let glitchTimer = Timer.publish(every: 0.06, on: .main, in: .common).autoconnect()
    
    var body: some View {
        ZStack {
            // ─── 1. KtmBlack Solid Background ─────────────────────────────
            KTMColors.black.edgesIgnoringSafeArea(.all)
            
            // ─── 2. Digital Glitch / Flicker Background Canvas ────────────
            GlitchBackgroundCanvas(frameSeed: frameSeed)
                .edgesIgnoringSafeArea(.all)
            
            // ─── 3. Top / Centered Logo Content ───────────────────────────
            VStack {
                KTMImage.splashTextLogo()
                    .frame(width: 300, height: 260)
                    .scaleEffect(scale)
                    .opacity(opacity)
                    .padding(.top, 100)
                
                Spacer()
                
                // ─── 4. Bottom Loading Section ────────────────────────────
                VStack(spacing: 12) {
                    Text(KTMString("splash_loading_text"))
                        .font(.system(size: 9, weight: .bold))
                        .foregroundColor(KTMColors.textSecondary)
                        .tracking(3.0)
                    
                    SegmentedProgressBar(progress: progress)
                        .frame(width: 240, height: 8)
                }
                .opacity(opacity)
                .padding(.bottom, 48)
            }
        }
        .onReceive(glitchTimer) { _ in
            frameSeed = (frameSeed + 1) % 45
        }
        .onAppear {
            // Animate scale with bouncy spring
            withAnimation(.spring(response: 0.45, dampingFraction: 0.6, blendDuration: 0.3)) {
                scale = 1.0
            }
            // Animate opacity
            withAnimation(.easeOut(duration: 0.2)) {
                opacity = 1.0
            }
            // Animate progress bar fill over 500ms
            withAnimation(.linear(duration: 0.55)) {
                progress = 1.0
            }
            
            // Finish splash after ~600ms
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.65) {
                withAnimation(.easeIn(duration: 0.2)) {
                    onFinished()
                }
            }
        }
    }
}

// ─── Digital Glitch Canvas Background ────────────────────────────────

private struct GlitchBackgroundCanvas: View {
    let frameSeed: Int
    
    var body: some View {
        Canvas { context, size in
            let w = size.width
            let h = size.height
            
            var generator = SeededRandomGenerator(seed: UInt64(frameSeed + 1))
            let glitchCount = Int.random(in: 10...25, using: &generator)
            
            for _ in 0..<glitchCount {
                let rx = CGFloat.random(in: 0...w, using: &generator)
                let ry = CGFloat.random(in: 0...h, using: &generator)
                
                let rectW = CGFloat.random(in: 30...200, using: &generator)
                let rectH = CGFloat.random(in: 1...4, using: &generator)
                
                let colorVal = Double.random(in: 0...1, using: &generator)
                let color: Color
                if colorVal < 0.75 {
                    color = KTMColors.orange // 75% KTM Orange
                } else if colorVal < 0.90 {
                    color = Color(red: 1.0, green: 0.55, blue: 0.0) // 15% Darker orange
                } else {
                    color = Color(red: 1.0, green: 0.96, blue: 0.96) // 10% Off-white
                }
                
                let alphaVal = Double.random(in: 0.05...0.30, using: &generator)
                
                // Draw horizontal glitch rect
                let rect = CGRect(x: rx, y: ry, width: rectW, height: rectH)
                context.fill(Path(rect), with: .color(color.opacity(alphaVal)))
                
                // Displaced double slice (color channel splitting)
                if Double.random(in: 0...1, using: &generator) < 0.25 {
                    let shiftX = CGFloat.random(in: -15...15, using: &generator)
                    let doubleRect = CGRect(x: rx + shiftX, y: ry + 1, width: rectW * 0.7, height: rectH)
                    context.fill(Path(doubleRect), with: .color(Color.white.opacity(alphaVal * 0.4)))
                }
            }
        }
    }
}

// ─── Slanted Segmented Progress Bar (9 Segments, 30° Slant) ──────────

private struct SegmentedProgressBar: View {
    let progress: Double
    var segmentCount: Int = 9
    var activeColor: Color = KTMColors.orange
    var inactiveColor: Color = Color(red: 0.12, green: 0.12, blue: 0.12)
    var slantAngleDegrees: Double = 30.0
    var segmentGap: CGFloat = 4.0
    
    var body: some View {
        Canvas { context, size in
            let width = size.width
            let height = size.height
            
            let totalGaps = CGFloat(segmentCount - 1) * segmentGap
            let segmentWidth = (width - totalGaps) / CGFloat(segmentCount)
            let slantOffset = height * CGFloat(tan(slantAngleDegrees * .pi / 180.0))
            
            for i in 0..<segmentCount {
                let startX = CGFloat(i) * (segmentWidth + segmentGap)
                let endX = startX + segmentWidth
                
                var path = Path()
                let r: CGFloat = 2.0
                let dx = r
                let dy = r
                
                path.move(to: CGPoint(x: startX + slantOffset + dx, y: 0))
                path.addLine(to: CGPoint(x: endX + slantOffset - dx, y: 0))
                path.addQuadCurve(to: CGPoint(x: endX + slantOffset - dx * 0.5, y: dy * 0.5), control: CGPoint(x: endX + slantOffset, y: 0))
                
                path.addLine(to: CGPoint(x: endX + dx * 0.5, y: height - dy * 0.5))
                path.addQuadCurve(to: CGPoint(x: endX - dx, y: height), control: CGPoint(x: endX, y: height))
                
                path.addLine(to: CGPoint(x: startX + dx, y: height))
                path.addQuadCurve(to: CGPoint(x: startX + dx * 0.5, y: height - dy * 0.5), control: CGPoint(x: startX, y: height))
                
                path.addLine(to: CGPoint(x: startX + slantOffset - dx * 0.5, y: dy * 0.5))
                path.addQuadCurve(to: CGPoint(x: startX + slantOffset + dx, y: 0), control: CGPoint(x: startX + slantOffset, y: 0))
                
                let threshold = Double(i + 1) / Double(segmentCount)
                let color = progress >= threshold ? activeColor : inactiveColor
                
                context.fill(path, with: .color(color))
            }
        }
    }
}

// Deterministic seed generator for stable canvas frame draws
private struct SeededRandomGenerator: RandomNumberGenerator {
    private var state: UInt64
    
    init(seed: UInt64) {
        self.state = seed
    }
    
    mutating func next() -> UInt64 {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        return state
    }
}

