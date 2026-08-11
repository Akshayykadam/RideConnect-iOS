import SwiftUI
import CoreLocation

/// Premium KTM-themed card displaying last parked motorcycle details and quick actions
struct ParkedLocationCardView: View {
    let parkedLocation: ParkedLocation
    let userLocation: CLLocation?
    let onNavigateToBike: () -> Void
    let onDismiss: () -> Void
    
    @State private var showingShareSheet = false
    
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            // Header
            HStack(spacing: 12) {
                ZStack {
                    Circle()
                        .fill(KTMColors.orange.opacity(0.18))
                        .frame(width: 44, height: 44)
                    Image(systemName: "motorcycle")
                        .font(.system(size: 22, weight: .bold))
                        .foregroundColor(KTMColors.orange)
                }
                
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(parkedLocation.displayName.uppercased())
                            .font(.system(size: 15, weight: .bold))
                            .foregroundColor(.white)
                            .tracking(0.8)
                        
                        Text("PARKED")
                            .font(.system(size: 9, weight: .bold))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(KTMColors.orange.opacity(0.25))
                            .foregroundColor(KTMColors.orange)
                            .cornerRadius(4)
                    }
                    
                    Text("Last Recorded Position")
                        .font(.system(size: 11, weight: .regular))
                        .foregroundColor(Color.white.opacity(0.6))
                }
                
                Spacer()
                
                Button(action: onDismiss) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 22))
                        .foregroundColor(Color.white.opacity(0.4))
                }
            }
            
            Divider()
                .background(Color.white.opacity(0.12))
            
            // Address & Timestamp Details
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "mappin.and.ellipse")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(KTMColors.orange)
                        .frame(width: 16)
                    
                    VStack(alignment: .leading, spacing: 2) {
                        Text(parkedLocation.address)
                            .font(.system(size: 14, weight: .medium))
                            .foregroundColor(.white)
                            .lineLimit(2)
                        
                        Text("\(parkedLocation.formattedTime) • \(parkedLocation.dateString)")
                            .font(.system(size: 11, weight: .regular))
                            .foregroundColor(Color.white.opacity(0.6))
                    }
                }
                
                if let distanceStr = ParkedLocationManager.shared.walkingDistanceToBike(from: userLocation) {
                    HStack(spacing: 6) {
                        Image(systemName: "figure.walk")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(KTMColors.orange)
                        Text(distanceStr)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(KTMColors.orange)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(KTMColors.orange.opacity(0.12))
                    .cornerRadius(6)
                    .padding(.leading, 26)
                }
            }
            
            // Action Buttons
            HStack(spacing: 12) {
                Button(action: onNavigateToBike) {
                    HStack(spacing: 8) {
                        Image(systemName: "figure.walk.circle.fill")
                            .font(.system(size: 16, weight: .bold))
                        Text("WALK TO BIKE")
                            .font(.system(size: 13, weight: .bold))
                            .tracking(0.6)
                    }
                    .foregroundColor(.black)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(KTMColors.orange)
                    .cornerRadius(8)
                }
                
                Button(action: { showingShareSheet = true }) {
                    Image(systemName: "square.and.arrow.up")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundColor(.white)
                        .padding(12)
                        .background(Color.white.opacity(0.1))
                        .cornerRadius(8)
                }
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(Color(red: 0.1, green: 0.1, blue: 0.12).opacity(0.95))
                .overlay(
                    RoundedRectangle(cornerRadius: 16)
                        .stroke(KTMColors.orange.opacity(0.3), lineWidth: 1)
                )
        )
        .shadow(color: Color.black.opacity(0.5), radius: 12, x: 0, y: 6)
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
