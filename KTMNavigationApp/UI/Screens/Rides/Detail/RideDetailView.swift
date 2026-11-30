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
                            ZStack(alignment: .topTrailing) {
                                if ride.gpsPoints.isEmpty {
                                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                                        .fill(Color(red: 0.08, green: 0.09, blue: 0.11))
                                        .frame(height: 190)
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
                                    let sorted = ride.gpsPoints.sorted { $0.timestamp < $1.timestamp }
                                    let coordinates = sorted.map {
                                        CLLocationCoordinate2D(latitude: $0.latitude, longitude: $0.longitude)
                                    }
                                    let speeds = sorted.map { max(0.0, Double($0.speed) * 3.6) }
                                    
                                    RideTraceMapView(coordinates: coordinates, speedsKmh: speeds, isInteractive: false, lineWidth: 4.5)
                                        .frame(height: 190)
                                        .overlay(
                                            LinearGradient(
                                                colors: [.clear, Color.black.opacity(0.45)],
                                                startPoint: .center,
                                                endPoint: .bottom
                                            )
                                        )
                                        .overlay(alignment: .bottom) {
                                            HStack(spacing: 6) {
                                                Image(systemName: "map.fill")
                                                    .font(.system(size: 11, weight: .semibold))
                                                Text(KTMString("rides_view_map"))
                                                    .font(.system(size: 11, weight: .bold))
                                                    .tracking(0.8)
                                            }
                                            .foregroundColor(.white)
                                            .padding(.vertical, 7)
                                            .padding(.horizontal, 14)
                                            .background(Color(red: 0.08, green: 0.09, blue: 0.11).opacity(0.88))
                                            .clipShape(Capsule())
                                            .overlay(
                                                Capsule()
                                                    .stroke(Color.white.opacity(0.14), lineWidth: 1)
                                            )
                                            .padding(.bottom, 12)
                                        }
                                }
                                
                                Image(systemName: "arrow.up.left.and.arrow.down.right")
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundColor(.white)
                                    .padding(8)
                                    .background(Color(red: 0.08, green: 0.09, blue: 0.11).opacity(0.85))
                                    .clipShape(Circle())
                                    .overlay(
                                        Circle()
                                            .stroke(Color.white.opacity(0.14), lineWidth: 1)
                                    )
                                    .padding(12)
                            }
                            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 18, style: .continuous)
                                    .stroke(Color.white.opacity(0.08), lineWidth: 1)
                            )
                        }
                        .buttonStyle(.plain)
                        .padding(.horizontal)
                        
                        // ─── Minimal Navigate to End Action ──────────────────────────
                        if let endPoint = ride.gpsPoints.sorted(by: { $0.timestamp < $1.timestamp }).last {
                            Button(action: {
                                KTMHaptics.medium()
                                let payload = "geo:\(endPoint.latitude),\(endPoint.longitude)"
                                NotificationCenter.default.post(name: .didReceiveSharedLocationUrl, object: payload)
                            }) {
                                HStack(spacing: 10) {
                                    Image(systemName: "location.fill")
                                        .font(.system(size: 13, weight: .bold))
                                        .foregroundColor(KTMColors.orange)
                                        .frame(width: 28, height: 28)
                                        .background(KTMColors.orange.opacity(0.14))
                                        .clipShape(Circle())
                                    
                                    Text(KTMString("rides_navigate_end"))
                                        .font(.system(size: 14, weight: .semibold))
                                        .foregroundColor(.white)
                                    
                                    Spacer()
                                    
                                    Image(systemName: "chevron.right")
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundColor(Color.white.opacity(0.4))
                                }
                                .padding(.horizontal, 14)
                                .frame(height: 46)
                                .background(Color(red: 0.08, green: 0.09, blue: 0.11))
                                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                                        .stroke(Color.white.opacity(0.08), lineWidth: 1)
                                )
                            }
                            .buttonStyle(KTMTactileButtonStyle())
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
                        let movingMin = max(1, Int(movingTimeSec / 60.0))
                        
                        // ─── Route Metrics Cards ──────────────────────────────────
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
                        Spacer().frame(height: 16)
                    }
                }
            } else {
                ProgressView()
            }
        }
        .navigationBarTitle(viewModel.ride?.name ?? "Ride Summary", displayMode: .inline)
        .toolbar {
            if let url = gpxExportURL {
                ToolbarItem(placement: .navigationBarTrailing) {
                    ShareLink(item: url) {
                        Image(systemName: "square.and.arrow.up")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(.white)
                    }
                }
            }
        }
        .onAppear {
            viewModel.loadRide(id: rideId)
            self.gpxExportURL = viewModel.generateGpxExport(id: rideId)
        }
    }

}

struct DetailStatCard: View {
    let label: String
    let value: String
    let unit: String
    let icon: String
    let color: Color
    
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                ZStack {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(color.opacity(0.14))
                        .frame(width: 28, height: 28)
                    
                    Image(systemName: icon)
                        .foregroundColor(color)
                        .font(.system(size: 13, weight: .bold))
                }
                
                Text(label.uppercased())
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(Color.white.opacity(0.55))
                    .tracking(0.6)
                    .lineLimit(1)
                
                Spacer(minLength: 0)
            }
            
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(value)
                    .font(.system(size: 24, weight: .bold, design: .rounded))
                    .foregroundColor(.white)
                
                Text(unit.uppercased())
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(Color.white.opacity(0.45))
            }
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color(red: 0.08, green: 0.09, blue: 0.11))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(Color.white.opacity(0.07), lineWidth: 1)
        )
    }
}
