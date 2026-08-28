import SwiftUI
import MapKit

struct RideDetailView: View {
    let rideId: UUID
    @StateObject private var viewModel = RideDetailViewModel()
    @ObservedObject private var langManager = LanguageManager.shared
    @State private var gpxExportURL: URL?
    @AppStorage("use_metric") private var useMetric = true
    
    private let displayFormatter: DateComponentsFormatter = {
        let formatter = DateComponentsFormatter()
        formatter.allowedUnits = [.hour, .minute, .second]
        formatter.unitsStyle = .abbreviated
        return formatter
    }()
    
    var body: some View {
        ZStack {
            KTMColors.black.edgesIgnoringSafeArea(.all)
            
            if let ride = viewModel.ride {
                ScrollView {
                    VStack(spacing: 20) {
                        
                        // ─── Map Navigation Link ──────────────────────────────────
                        NavigationLink(destination: RideMapView(points: ride.gpsPoints)) {
                            ZStack(alignment: .bottomTrailing) {
                                if ride.gpsPoints.isEmpty {
                                    Rectangle()
                                        .fill(KTMColors.darkGray)
                                        .frame(height: 180)
                                        .overlay(
                                            VStack(spacing: 12) {
                                                Image(systemName: "map")
                                                    .font(.largeTitle)
                                                    .foregroundColor(KTMColors.textTertiary)
                                                Text(KTMString("ride_detail_no_gps"))
                                                    .font(KTMFonts.labelSmall(size: 11))
                                                    .foregroundColor(KTMColors.textSecondary)
                                            }
                                        )
                                } else {
                                    let coordinates = ride.gpsPoints.sorted { $0.timestamp < $1.timestamp }.map {
                                        CLLocationCoordinate2D(latitude: $0.latitude, longitude: $0.longitude)
                                    }
                                    
                                    Map(interactionModes: []) {
                                        MapPolyline(coordinates: coordinates)
                                            .stroke(KTMColors.orange, lineWidth: 4)
                                        
                                        if let start = coordinates.first {
                                            Annotation("Start", coordinate: start) {
                                                Image(systemName: "play.circle.fill")
                                                    .foregroundColor(KTMColors.success)
                                                    .font(.caption)
                                            }
                                        }
                                        
                                        if let end = coordinates.last {
                                            Annotation("End", coordinate: end) {
                                                Image(systemName: "flag.circle.fill")
                                                    .foregroundColor(KTMColors.error)
                                                    .font(.caption)
                                            }
                                        }
                                    }
                                    .mapStyle(.standard)
                                    .frame(height: 180)
                                    .overlay(
                                        Color.black.opacity(0.15)
                                    )
                                    .overlay(
                                        VStack(spacing: 12) {
                                            Spacer()
                                            Text(KTMString("rides_view_map"))
                                                .font(KTMFonts.labelSmall(size: 11))
                                                .foregroundColor(KTMColors.orange)
                                                .bold()
                                                .padding(.vertical, 6)
                                                .padding(.horizontal, 14)
                                                .background(KTMColors.black.opacity(0.75))
                                                .clipShape(KTMCutCornerShape(cutSize: 4))
                                                .padding(.bottom, 12)
                                        }
                                    )
                                }
                                
                                Image(systemName: "arrow.up.right.and.arrow.down.left.rectangle")
                                    .foregroundColor(KTMColors.orange)
                                    .padding()
                            }
                        }
                        .buttonStyle(.plain)
                        .padding(.horizontal)
                        
                        // ─── Navigate to End Point Action Button ─────────────────
                        if let endPoint = ride.gpsPoints.sorted(by: { $0.timestamp < $1.timestamp }).last {
                            Button(action: {
                                KTMHaptics.medium()
                                let name = ride.name ?? "Route Destination"
                                let payload = "geo:\(endPoint.latitude),\(endPoint.longitude)"
                                NotificationCenter.default.post(name: .didReceiveSharedLocationUrl, object: payload)
                            }) {
                                HStack(spacing: 10) {
                                    Image(systemName: "location.fill")
                                        .font(.system(size: 15, weight: .bold))
                                    Text(KTMString("rides_navigate_end"))
                                        .font(KTMFonts.bodyBold(size: 14))
                                        .tracking(0.6)
                                }
                                .foregroundColor(.black)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 14)
                                .background(
                                    LinearGradient(
                                        colors: [KTMColors.orange, Color(red: 1.0, green: 0.35, blue: 0.0)],
                                        startPoint: .leading, endPoint: .trailing
                                    )
                                )
                                .clipShape(KTMCutCornerShape(cutSize: 8))
                                .shadow(color: KTMColors.orange.opacity(0.4), radius: 8, x: 0, y: 4)
                            }
                            .padding(.horizontal)
                        }
                        
                        // Calculate metrics
                        let movingTimeSec: Double = {
                            let sortedPoints = ride.gpsPoints.sorted { $0.timestamp < $1.timestamp }
                            var totalSec = 0.0
                            for i in 1..<sortedPoints.count {
                                let prev = sortedPoints[i-1]
                                let curr = sortedPoints[i]
                                if curr.speed > 0.5 && prev.speed > 0.5 {
                                    let diff = curr.timestamp.timeIntervalSince(prev.timestamp)
                                    if diff < 10 {
                                        totalSec += diff
                                    }
                                }
                            }
                            return totalSec
                        }()
                        
                        let durationSec = (ride.endTime ?? ride.startTime).timeIntervalSince(ride.startTime)
                        let durationMin = max(1, Int(durationSec / 60.0))
                        let movingMin = max(0, Int(movingTimeSec / 60.0))
                        
                        // ─── Stats Grid (Route Metrics) ──────────────────────────────
                        VStack(alignment: .leading, spacing: 12) {
                            Text(KTMString("rides_route_metrics"))
                                .font(KTMFonts.labelSmall(size: 11))
                                .foregroundColor(KTMColors.textTertiary)
                                .padding(.horizontal)
                                .padding(.top, 14)
                            
                            VStack(spacing: 12) {
                                // Row 1: TOP SPEED + DISTANCE
                                HStack(spacing: 12) {
                                    DetailStatCard(
                                        label: KTMString("rides_stat_top_speed"),
                                        value: String(format: "%.0f", useMetric ? ride.maxSpeedKmh : ride.maxSpeedKmh * 0.621371),
                                        unit: useMetric ? "KM/H" : "MPH",
                                        icon: "gauge.with.needle",
                                        color: KTMColors.orange
                                    )
                                    
                                    DetailStatCard(
                                        label: KTMString("rides_stat_distance"),
                                        value: String(format: "%.1f", useMetric ? ride.totalDistanceMeters / 1000.0 : (ride.totalDistanceMeters / 1000.0) * 0.621371),
                                        unit: useMetric ? "KM" : "MI",
                                        icon: "road.lanes",
                                        color: KTMColors.orange
                                    )
                                }
                                
                                // Row 2: MOVING TIME + TOTAL TIME
                                HStack(spacing: 12) {
                                    DetailStatCard(
                                        label: KTMString("rides_stat_moving_time"),
                                        value: "\(movingMin)",
                                        unit: "MIN",
                                        icon: "clock.fill",
                                        color: KTMColors.orange
                                    )
                                    
                                    DetailStatCard(
                                        label: KTMString("rides_stat_total_time"),
                                        value: "\(durationMin)",
                                        unit: "MIN",
                                        icon: "timer",
                                        color: KTMColors.orange
                                    )
                                }
                                
                                // Row 3: ELEV. GAIN + AVG SPEED
                                HStack(spacing: 12) {
                                    DetailStatCard(
                                        label: KTMString("rides_detail_elev_gain"),
                                        value: String(format: "%.0f", useMetric ? max(0.0, ride.elevationGainMeters) : max(0.0, ride.elevationGainMeters) * 3.28084),
                                        unit: useMetric ? "M" : "FT",
                                        icon: "arrow.up.right",
                                        color: KTMColors.orange
                                    )
                                    
                                    let safeAvgSpeed: Double = {
                                        let speed = useMetric ? ride.avgSpeedKmh : ride.avgSpeedKmh * 0.621371
                                        if speed.isNaN || speed.isInfinite || speed > 300.0 {
                                            let durHours = Double(max(1, durationMin)) / 60.0
                                            let dist = useMetric ? ride.totalDistanceMeters / 1000.0 : (ride.totalDistanceMeters / 1000.0) * 0.621371
                                            return min(250.0, dist / durHours)
                                        }
                                        return speed
                                    }()
                                    
                                    DetailStatCard(
                                        label: KTMString("rides_stat_avg_speed"),
                                        value: String(format: "%.0f", safeAvgSpeed),
                                        unit: useMetric ? "KM/H" : "MPH",
                                        icon: "speedometer",
                                        color: KTMColors.orange
                                    )
                                }
                            }
                            .padding(.horizontal)
                        }
                        
                        // ─── Speed Profile Chart ──────────────────────────────────────
                        if !ride.gpsPoints.isEmpty {
                            VStack(alignment: .leading, spacing: 10) {
                                Text(KTMString("rides_speed_profile"))
                                    .font(KTMFonts.labelSmall(size: 11))
                                    .foregroundColor(KTMColors.textTertiary)
                                    .padding(.horizontal)
                                
                                ProfileChartView(
                                    points: ride.gpsPoints,
                                    valueExtractor: { useMetric ? Double($0.speed * 3.6) : Double($0.speed * 3.6 * 0.621371) },
                                    unit: useMetric ? "KM/H" : "MPH",
                                    lineColor: KTMColors.orange,
                                    gradientColors: [KTMColors.orange.opacity(0.4), KTMColors.orange.opacity(0.0)]
                                )
                                .frame(height: 175)
                                .padding(.horizontal)
                            }
                        }
                        
                        // ─── Elevation Profile Chart ──────────────────────────────────
                        if !ride.gpsPoints.isEmpty {
                            VStack(alignment: .leading, spacing: 10) {
                                Text(KTMString("rides_elevation_profile"))
                                    .font(KTMFonts.labelSmall(size: 11))
                                    .foregroundColor(KTMColors.textTertiary)
                                    .padding(.horizontal)
                                
                                ProfileChartView(
                                    points: ride.gpsPoints,
                                    valueExtractor: { useMetric ? $0.altitude : $0.altitude * 3.28084 },
                                    unit: useMetric ? "M" : "FT",
                                    lineColor: Color(red: 0.3, green: 0.69, blue: 0.31),
                                    gradientColors: [Color(red: 0.3, green: 0.69, blue: 0.31).opacity(0.4), Color.clear]
                                )
                                .frame(height: 175)
                                .padding(.horizontal)
                            }
                        }
                        

                        // ─── Segment Efforts ─────────────────────────────────────────
                        if !ride.segmentEfforts.isEmpty {
                            VStack(alignment: .leading, spacing: 12) {
                                Text(KTMString("rides_matched_segments"))
                                    .font(KTMFonts.labelSmall(size: 11))
                                    .foregroundColor(KTMColors.textTertiary)
                                    .padding(.horizontal)
                                
                                ForEach(ride.segmentEfforts) { effort in
                                    if let segment = effort.segment {
                                        NavigationLink(destination: SegmentLeaderboardView(segmentId: segment.id)) {
                                            KTMCard {
                                                HStack {
                                                    VStack(alignment: .leading, spacing: 4) {
                                                        Text(segment.name)
                                                            .font(KTMFonts.bodyBold(size: 14))
                                                            .foregroundColor(KTMColors.textPrimary)
                                                        Text(String(format: "Time: %.1fs", Double(effort.durationMs) / 1000.0))
                                                            .font(KTMFonts.bodyRegular(size: 12))
                                                            .foregroundColor(KTMColors.textSecondary)
                                                    }
                                                    Spacer()
                                                    
                                                    VStack(alignment: .trailing, spacing: 4) {
                                                        Text(String(format: "%.1f km/h", effort.avgSpeedKmh))
                                                            .font(KTMFonts.bodyBold(size: 14))
                                                            .foregroundColor(KTMColors.orange)
                                                        Text(KTMString("rides_view_leaderboard"))
                                                            .font(KTMFonts.labelSmall(size: 9))
                                                            .foregroundColor(KTMColors.textTertiary)
                                                    }
                                                }
                                            }
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                                .padding(.horizontal)
                            }
                        }
                        
                        // ─── Export Trigger ──────────────────────────────────────────
                        if let url = gpxExportURL {
                            ShareLink(item: url) {
                                Label(KTMString("rides_share_gpx"), systemImage: "square.and.arrow.up")
                                    .font(KTMFonts.bodyBold(size: 13))
                                    .foregroundColor(KTMColors.black)
                                    .padding(.vertical, 14)
                                    .frame(maxWidth: .infinity)
                                    .background(KTMColors.orange)
                                    .clipShape(KTMCutCornerShape(cutSize: 6))
                            }
                            .padding(.horizontal)
                            .padding(.bottom, 32)
                        }
                    }
                }
            } else {
                ProgressView()
            }
        }
        .navigationBarTitle(viewModel.ride?.name ?? "Ride Summary", displayMode: .inline)
        .onAppear {
            viewModel.loadRide(id: rideId)
            self.gpxExportURL = viewModel.generateGpxExport(id: rideId)
        }
    }

}

// Detail Stat Card Layout matching Android style
struct DetailStatCard: View {
    let label: String
    let value: String
    let unit: String
    let icon: String
    let color: Color
    
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 10) {
                // Circular icon frame
                ZStack {
                    Circle()
                        .fill(color.opacity(0.12))
                        .frame(width: 36, height: 36)
                        .overlay(
                            Circle()
                                .stroke(color.opacity(0.25), lineWidth: 1)
                        )
                    
                    Image(systemName: icon)
                        .foregroundColor(color)
                        .font(.system(size: 16, weight: .bold))
                }
                
                Text(label)
                    .font(KTMFonts.labelSmall(size: 11))
                    .foregroundColor(KTMColors.textSecondary)
                    .bold()
                    .tracking(0.5)
                
                Spacer()
            }
            
            HStack(alignment: .bottom, spacing: 4) {
                Text(value)
                    .font(KTMFonts.titleLarge(size: 26))
                    .foregroundColor(KTMColors.textPrimary)
                    .bold()
                
                Text(unit)
                    .font(KTMFonts.labelSmall(size: 11))
                    .foregroundColor(KTMColors.textTertiary)
                    .bold()
                    .padding(.bottom, 4)
            }
        }
        .padding(16)
        .background(
            LinearGradient(
                colors: [color.opacity(0.08), KTMColors.surface],
                startPoint: .top,
                endPoint: .bottom
            )
        )
        .clipShape(KTMCutCornerShape(cutSize: 8, topLeading: false, topTrailing: true, bottomLeading: true, bottomTrailing: false))
        .overlay(
            KTMCutCornerShape(cutSize: 8, topLeading: false, topTrailing: true, bottomLeading: true, bottomTrailing: false)
                .stroke(
                    LinearGradient(
                        colors: [color.opacity(0.3), color.opacity(0.05)],
                        startPoint: .leading,
                        endPoint: .trailing
                    ),
                    lineWidth: 1
                )
        )
    }
}
