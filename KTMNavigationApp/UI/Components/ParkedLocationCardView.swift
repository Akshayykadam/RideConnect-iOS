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
        VStack(alignment: .leading, spacing: 10) {
            // ─── Compact Header: P Badge + Bike/Distance + Share & Close ───
            HStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(KTMColors.orange.opacity(0.15))
                        .frame(width: 30, height: 30)
                    Image(systemName: "parkingsign")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(KTMColors.orange)
                }
                
                VStack(alignment: .leading, spacing: 2) {
                    Text(KTMString("parked_badge"))
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(KTMColors.orange)
                        .tracking(1.0)
                    
                    Text(parkedLocation.address)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(.white)
                        .lineLimit(1)
                }
                
                Spacer(minLength: 4)
                
                Button(action: {
                    KTMHaptics.light()
                    showingShareSheet = true
                }) {
                    Image(systemName: "square.and.arrow.up")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(Color.white.opacity(0.75))
                        .frame(width: 28, height: 28)
                        .background(Color.white.opacity(0.08))
                        .clipShape(Circle())
                }
                
                Button(action: {
                    KTMHaptics.light()
                    onDismiss()
                }) {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(Color.white.opacity(0.6))
                        .frame(width: 28, height: 28)
                        .background(Color.white.opacity(0.08))
                        .clipShape(Circle())
                }
            }
            
            // ─── Subtitle: Time + Walking Distance + Compact Walk CTA ───
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(parkedLocation.formattedTime)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(Color.white.opacity(0.55))
                        .lineLimit(1)
                    
                    if let distanceStr = ParkedLocationManager.shared.walkingDistanceToBike(from: userLocation) {
                        HStack(spacing: 4) {
                            Image(systemName: "figure.walk")
                                .font(.system(size: 10, weight: .bold))
                            Text(distanceStr)
                                .font(.system(size: 11, weight: .semibold))
                        }
                        .foregroundColor(KTMColors.orange)
                    }
                }
                
                Spacer()
                
                KTMTactileButton(action: onNavigateToBike) {
                    HStack(spacing: 6) {
                        Image(systemName: "figure.walk")
                            .font(.system(size: 12, weight: .bold))
                        Text(KTMString("parked_walk_btn"))
                            .font(.system(size: 12, weight: .bold))
                            .tracking(0.4)
                    }
                    .foregroundColor(KTMColors.black)
                    .padding(.horizontal, 14)
                    .frame(height: 36)
                    .background(KTMColors.orange)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .shadow(color: KTMColors.orange.opacity(0.35), radius: 6, x: 0, y: 2)
                }
            }
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color(red: 0.08, green: 0.09, blue: 0.11))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(Color.white.opacity(0.07), lineWidth: 1)
        )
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
