import SwiftUI
import MapKit

struct RideMapView: View {
    let points: [GPSPointModel]
    
    @State private var position: MapCameraPosition = .automatic
    @AppStorage("show_tab_bar") private var showTabBar = true
    
    private var coordinates: [CLLocationCoordinate2D] {
        points.sorted { $0.timestamp < $1.timestamp }.map {
            CLLocationCoordinate2D(latitude: $0.latitude, longitude: $0.longitude)
        }
    }
    
    var body: some View {
        ZStack {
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
                Map(position: $position) {
                    MapPolyline(coordinates: coordinates)
                        .stroke(KTMColors.orange, lineWidth: 5)
                    
                    // Mark start point
                    if let start = coordinates.first {
                        Annotation(KTMString("btn_start"), coordinate: start) {
                            Image(systemName: "play.circle.fill")
                                .foregroundColor(KTMColors.success)
                                .font(.title3)
                        }
                    }
                    
                    // Mark end point
                    if let end = coordinates.last {
                        Annotation(KTMString("nav_dest_title"), coordinate: end) {
                            Image(systemName: "flag.circle.fill")
                                .foregroundColor(KTMColors.error)
                                .font(.title3)
                        }
                    }
                }
                .mapStyle(.standard)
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
