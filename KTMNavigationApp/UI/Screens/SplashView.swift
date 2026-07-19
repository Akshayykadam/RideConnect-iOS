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
                
                //Glowing KTM Icon / Text
                ZStack {
                    Circle()
                        .fill(KTMColors.orange)
                        .frame(width: 120, height: 120)
                        .blur(radius: 40)
                        .opacity(opacity * 0.6)
                    
                    VStack(spacing: 4) {
                        Text("RIDE")
                            .font(.system(size: 40, weight: .black, design: .monospaced))
                            .foregroundColor(KTMColors.textPrimary)
                        Text("CONNECT")
                            .font(.system(size: 20, weight: .bold, design: .default))
                            .foregroundColor(KTMColors.orange)
                            .tracking(6)
                    }
                }
                .scaleEffect(scale)
                
                Spacer()
                
                VStack(spacing: 8) {
                    Text("KTM COMPANION ENGINE")
                        .font(KTMFonts.labelSmall(size: 11))
                        .foregroundColor(KTMColors.textSecondary)
                        .tracking(3)
                    Text("NATIVE IOS PORT")
                        .font(KTMFonts.labelSmall(size: 9))
                        .foregroundColor(KTMColors.textTertiary)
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
