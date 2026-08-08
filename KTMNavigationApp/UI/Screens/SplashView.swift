import SwiftUI

struct SplashView: View {
    let onFinished: () -> Void
    
    @State private var opacity: Double = 0.0
    
    var body: some View {
        ZStack {
            // Solid Pure Black Background
            KTMColors.black.edgesIgnoringSafeArea(.all)
            
            VStack {
                Spacer()
                
                // Centered App Logo in middle
                KTMImage.appLogo()
                    .frame(width: 120, height: 120)
                    .opacity(opacity)
                
                Spacer()
                
                // Minimal App Name at bottom
                VStack(spacing: 4) {
                    Text("RIDECONNECT")
                        .font(KTMFonts.titleLarge(size: 20))
                        .foregroundColor(KTMColors.textPrimary)
                        .tracking(3.5)
                    
                    Text("KTM TFT COMPANION")
                        .font(KTMFonts.labelSmall(size: 10))
                        .foregroundColor(KTMColors.orange)
                        .tracking(2.5)
                }
                .opacity(opacity)
                .padding(.bottom, 48)
            }
        }
        .onAppear {
            withAnimation(.easeOut(duration: 0.5)) {
                self.opacity = 1.0
            }
            
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) {
                withAnimation(.easeIn(duration: 0.25)) {
                    onFinished()
                }
            }
        }
    }
}
