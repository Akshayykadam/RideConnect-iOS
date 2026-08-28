import SwiftUI
import CoreLocation

/// Modern 2-side cut KTM-themed card displaying last parked motorcycle details and quick actions
struct ParkedLocationCardView: View {
    let parkedLocation: ParkedLocation
    let userLocation: CLLocation?
    let onNavigateToBike: () -> Void
    let onDismiss: () -> Void
    
    @State private var showingShareSheet = false
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // ─── Top Bar: Category (Left) & Parked Badge + Close (Right) ───
            HStack(alignment: .center, spacing: 8) {
                Text(KTMString("parked_title"))
                    .font(KTMFonts.labelSmall(size: 10))
                    .foregroundColor(KTMColors.orange)
                    .tracking(1.4)
                
                Spacer()
                
                // Parked Status Badge (2-Side Cut Pill)
                HStack(spacing: 4) {
                    Circle()
                        .fill(KTMColors.orange)
                        .frame(width: 5, height: 5)
                    
                    Text(KTMString("parked_badge"))
                        .font(KTMFonts.bodyBold(size: 9))
                        .foregroundColor(KTMColors.orange)
                        .tracking(1.0)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(
                    KTMCutCornerShape(cutSize: 4, topLeading: true, topTrailing: false, bottomLeading: false, bottomTrailing: true)
                        .fill(KTMColors.orange.opacity(0.16))
                )
                .overlay(
                    KTMCutCornerShape(cutSize: 4, topLeading: true, topTrailing: false, bottomLeading: false, bottomTrailing: true)
                        .stroke(KTMColors.orange.opacity(0.4), lineWidth: 0.8)
                )
                
                // Close Button
                Button(action: {
                    KTMHaptics.light()
                    onDismiss()
                }) {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(KTMColors.textSecondary)
                        .padding(7)
                        .background(KTMColors.surfaceHighlight)
                        .clipShape(Circle())
                }
            }
            
            // ─── Bike Title: Full Width, Punchy & Clean ─────────────────
            Text(parkedLocation.displayName.uppercased())
                .font(KTMFonts.titleLarge(size: 18))
                .foregroundColor(KTMColors.textPrimary)
                .tracking(0.6)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
            
            // ─── Hairline Divider ─────────────────────────────────────────
            Rectangle()
                .fill(KTMColors.surfaceHighlight)
                .frame(height: 1)
            
            // ─── Address & Timestamp Details ──────────────────────────────
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "mappin.and.ellipse")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundColor(KTMColors.orange)
                        .frame(width: 18)
                        .padding(.top, 1)
                    
                    VStack(alignment: .leading, spacing: 3) {
                        Text(parkedLocation.address)
                            .font(KTMFonts.bodyBold(size: 14))
                            .foregroundColor(KTMColors.textPrimary)
                            .lineLimit(2)
                        
                        Text("\(parkedLocation.formattedTime) • \(parkedLocation.dateString)")
                            .font(KTMFonts.bodyRegular(size: 11))
                            .foregroundColor(KTMColors.textSecondary)
                    }
                }
                
                if let distanceStr = ParkedLocationManager.shared.walkingDistanceToBike(from: userLocation) {
                    HStack(spacing: 6) {
                        Image(systemName: "figure.walk")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(KTMColors.orange)
                        
                        Text(distanceStr)
                            .font(KTMFonts.bodyBold(size: 11))
                            .foregroundColor(KTMColors.orange)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(
                        KTMCutCornerShape(cutSize: 4, topLeading: true, topTrailing: false, bottomLeading: false, bottomTrailing: true)
                            .fill(KTMColors.orange.opacity(0.14))
                    )
                    .overlay(
                        KTMCutCornerShape(cutSize: 4, topLeading: true, topTrailing: false, bottomLeading: false, bottomTrailing: true)
                            .stroke(KTMColors.orange.opacity(0.3), lineWidth: 0.8)
                    )
                    .padding(.leading, 28)
                }
            }
            
            // ─── Action Buttons (2-Side Cut Styling) ──────────────────────
            HStack(spacing: 10) {
                KTMTactileButton(action: onNavigateToBike) {
                    HStack(spacing: 8) {
                        Image(systemName: "figure.walk.circle.fill")
                            .font(.system(size: 15, weight: .bold))
                        
                        Text(KTMString("parked_walk_btn"))
                            .font(KTMFonts.bodyBold(size: 12))
                            .tracking(0.8)
                    }
                    .foregroundColor(KTMColors.black)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(
                        KTMCutCornerShape(cutSize: 8, topLeading: true, topTrailing: false, bottomLeading: false, bottomTrailing: true)
                            .fill(KTMColors.orange)
                    )
                }
                
                KTMTactileButton(action: {
                    showingShareSheet = true
                }) {
                    Image(systemName: "square.and.arrow.up")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(KTMColors.textPrimary)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                        .background(
                            KTMCutCornerShape(cutSize: 8, topLeading: false, topTrailing: true, bottomLeading: true, bottomTrailing: false)
                                .fill(KTMColors.surfaceHighlight)
                        )
                        .overlay(
                            KTMCutCornerShape(cutSize: 8, topLeading: false, topTrailing: true, bottomLeading: true, bottomTrailing: false)
                                .stroke(Color.white.opacity(0.1), lineWidth: 1)
                        )
                }
            }
        }
        .padding(16)
        .background(
            KTMCutCornerShape(cutSize: 14, topLeading: true, topTrailing: false, bottomLeading: false, bottomTrailing: true)
                .fill(
                    LinearGradient(
                        colors: [
                            Color(red: 0.12, green: 0.13, blue: 0.16),
                            Color(red: 0.08, green: 0.08, blue: 0.10)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .overlay(
                    KTMCutCornerShape(cutSize: 14, topLeading: true, topTrailing: false, bottomLeading: false, bottomTrailing: true)
                        .stroke(
                            LinearGradient(
                                colors: [
                                    KTMColors.orange.opacity(0.55),
                                    KTMColors.orange.opacity(0.15)
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: 1.2
                        )
                )
        )
        .shadow(color: Color.black.opacity(0.6), radius: 14, x: 0, y: 7)
        .sheet(isPresented: $showingShareSheet) {
            ShareSheet(activityItems: ["My motorcycle is parked at: \(parkedLocation.address)\nhttps://maps.apple.com/?ll=\(parkedLocation.latitude),\(parkedLocation.longitude)"])
        }
    }
}

/// Helper SwiftUI ShareSheet
struct ShareSheet: UIViewControllerRepresentable {
    let activityItems: [Any]
    
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: activityItems, applicationActivities: nil)
    }
    
    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
