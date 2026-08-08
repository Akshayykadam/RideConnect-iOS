import SwiftUI

struct SplashView: View {
    let onFinished: () -> Void
    
    @State private var scale: CGFloat = 0.8
    @State private var opacity: Double = 0.0
    @State private var textOffset: CGFloat = 20
    
    var body: some View {
        ZStack {
            KTMColors.black.edgesIgnoringSafeArea(.all)
            
            VStack(spacing: 24) {
                Spacer()
                
                // Glowing KTM Icon / Text
                ZStack {
                    Circle()
                        .fill(KTMColors.orange)
                        .frame(width: 140, height: 140)
                        .blur(radius: 40)
                        .opacity(opacity * 0.4)
                    
                    KTMImage.appLogo()
                        .frame(width: 140, height: 140)
                }
                .scaleEffect(scale)
                
                Spacer()
                
                VStack(spacing: 6) {
                    Text("RIDECONNECT")
                        .font(KTMFonts.titleLarge(size: 16))
                        .foregroundColor(KTMColors.textPrimary)
                        .tracking(3)
                        .bold()
                    Text("KTM MOTORCYCLE COMPANION")
                        .font(KTMFonts.labelSmall(size: 10))
                        .foregroundColor(KTMColors.orange)
                        .tracking(2)
                }
                .offset(y: textOffset)
                .opacity(opacity)
                .padding(.bottom, 48)
            }
        }
        .onAppear {
            withAnimation(.easeOut(duration: 0.8)) {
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
