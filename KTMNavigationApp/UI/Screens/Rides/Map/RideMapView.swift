import SwiftUI
import CoreLocation

struct RideMapView: View {
    let points: [GPSPointModel]
    
    @AppStorage("show_tab_bar") private var showTabBar = true
    @AppStorage("use_metric") private var useMetric = true
    
    private var sortedPoints: [GPSPointModel] {
        points.sorted { $0.timestamp < $1.timestamp }
    }
    
    private var coordinates: [CLLocationCoordinate2D] {
        sortedPoints.map {
            CLLocationCoordinate2D(latitude: $0.latitude, longitude: $0.longitude)
        }
    }
    
    private var speedsKmh: [Double] {
        sortedPoints.map { max(0.0, Double($0.speed) * 3.6) }
    }
    
    private var maxSpeedDisplay: String {
        let maxKmh = speedsKmh.max() ?? 0
        if useMetric {
            return String(format: "%.0f km/h", maxKmh)
        } else {
            return String(format: "%.0f mph", maxKmh * 0.621371)
        }
    }
    
    var body: some View {
        ZStack(alignment: .bottom) {
            if coordinates.isEmpty {
                KTMColors.black.edgesIgnoringSafeArea(.all)
                VStack(spacing: 12) {
                    Image(systemName: "map")
                        .font(.largeTitle)
                        .foregroundColor(KTMColors.textTertiary)
                    Text(KTMString("ride_detail_no_gps"))
                        .font(KTMFonts.bodyRegular(size: 14))
                        .foregroundColor(KTMColors.textSecondary)
                }
            } else {
                RideTraceMapView(
                    coordinates: coordinates,
                    speedsKmh: speedsKmh,
                    isInteractive: true,
                    lineWidth: 5.5
                )
                .edgesIgnoringSafeArea(.all)
                
                // Speed Heatmap Legend Pill
                HStack(spacing: 12) {
                    Text("SLOW")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(Color(red: 0.0, green: 0.90, blue: 0.46))
                    
                    LinearGradient(
                        colors: [
                            Color(red: 0.0, green: 0.90, blue: 0.46),
                            Color(red: 1.0, green: 0.84, blue: 0.0),
                            Color(red: 1.0, green: 0.09, blue: 0.27)
                        ],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                    .frame(width: 110, height: 6)
                    .clipShape(Capsule())
                    
                    Text("FAST • \(maxSpeedDisplay)")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(Color(red: 1.0, green: 0.25, blue: 0.35))
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(Color(red: 0.08, green: 0.09, blue: 0.11).opacity(0.92))
                .clipShape(Capsule())
                .overlay(
                    Capsule()
                        .stroke(Color.white.opacity(0.12), lineWidth: 1)
                )
                .shadow(color: Color.black.opacity(0.45), radius: 10, x: 0, y: 4)
                .padding(.bottom, 28)
            }
        }
        .navigationBarTitle(KTMString("ride_trace_map_title"), displayMode: .inline)
        .onAppear {
            showTabBar = false
        }
        .onDisappear {
            showTabBar = true
        }
    }
}
