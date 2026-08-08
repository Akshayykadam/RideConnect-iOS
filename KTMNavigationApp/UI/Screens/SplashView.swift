import SwiftUI

struct SplashView: View {
    let onFinished: () -> Void
    
    @State private var scale: CGFloat = 0.92
    @State private var opacity: Double = 0.0
    @State private var textOffset: CGFloat = 12
    
    var body: some View {
        ZStack {
            // Pure Deep Dark KTM Background
            KTMColors.black.edgesIgnoringSafeArea(.all)
            
            VStack(spacing: 28) {
                Spacer()
                
                // ─── Refined Industrial App Logo ─────────────────────────────
                ZStack {
                    // Subtle Precision Glow
                    Circle()
                        .fill(KTMColors.orange.opacity(0.22))
                        .frame(width: 140, height: 140)
                        .blur(radius: 30)
                    
                    KTMImage.appLogo()
                        .frame(width: 110, height: 110)
                        .shadow(color: Color.black.opacity(0.6), radius: 12, x: 0, y: 6)
                }
                .scaleEffect(scale)
                .opacity(opacity)
                
                // ─── Precision Technical Typography ─────────────────────────
                VStack(spacing: 6) {
                    Text("RIDECONNECT")
                        .font(KTMFonts.titleLarge(size: 22))
                        .foregroundColor(KTMColors.textPrimary)
                        .tracking(4.0)
                    
                    Text("KTM TFT COMPANION")
                        .font(KTMFonts.labelSmall(size: 10))
                        .foregroundColor(KTMColors.orange)
                        .tracking(3.0)
                }
                .offset(y: textOffset)
                .opacity(opacity)
                
                Spacer()
                
                // ─── Subtle Technical Build Line ─────────────────────────────
                Text("READY TO RACE")
                    .font(KTMFonts.labelSmall(size: 9))
                    .foregroundColor(KTMColors.textTertiary)
                    .tracking(3.5)
                    .opacity(opacity * 0.6)
                    .padding(.bottom, 40)
            }
        }
        .onAppear {
            withAnimation(.easeOut(duration: 0.6)) {
                self.scale = 1.0
                self.opacity = 1.0
                self.textOffset = 0
            }
            
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                withAnimation(.easeIn(duration: 0.25)) {
                    onFinished()
                }
            }
        }
    }
}
