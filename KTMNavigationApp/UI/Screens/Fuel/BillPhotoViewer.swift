import SwiftUI

// ═══════════════════════════════════════════════════════════════════
//  BillPhotoViewer — Full-screen overlay for viewing attached bill
// ═══════════════════════════════════════════════════════════════════

struct BillPhotoViewer: View {
    let imagePath: String
    let onDismiss: () -> Void

    @State private var scale: CGFloat = 1.0
    @State private var offset: CGSize = .zero
    @State private var lastScale: CGFloat = 1.0

    private var uiImage: UIImage? {
        UIImage(contentsOfFile: imagePath)
    }

    var body: some View {
        ZStack {
            Color.black.opacity(0.95)
                .edgesIgnoringSafeArea(.all)
                .onTapGesture { onDismiss() }

            if let img = uiImage {
                Image(uiImage: img)
                    .resizable()
                    .scaledToFit()
                    .scaleEffect(scale)
                    .offset(offset)
                    .gesture(
                        MagnificationGesture()
                            .onChanged { val in scale = lastScale * val }
                            .onEnded { val in
                                lastScale = scale
                                if scale < 1 { withAnimation { scale = 1; lastScale = 1; offset = .zero } }
                            }
                    )
                    .simultaneousGesture(
                        DragGesture()
                            .onChanged { val in if scale > 1 { offset = val.translation } }
                            .onEnded { _ in if scale <= 1 { withAnimation { offset = .zero } } }
                    )
                    .padding(24)
            } else {
                VStack(spacing: 12) {
                    Image(systemName: "photo.slash")
                        .font(.system(size: 40))
                        .foregroundColor(KTMColors.textTertiary)
                    Text(KTMString("fuel_image_not_found"))
                        .font(KTMFonts.bodyRegular(size: 14))
                        .foregroundColor(KTMColors.textTertiary)
                }
            }

            // Close button
            VStack {
                HStack {
                    Spacer()
                    Button(action: onDismiss) {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 28))
                            .foregroundColor(KTMColors.textPrimary.opacity(0.8))
                            .shadow(color: .black.opacity(0.6), radius: 4)
                    }
                    .padding(20)
                }
                Spacer()
            }
        }
    }
}
