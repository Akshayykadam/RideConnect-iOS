import SwiftUI
import SwiftData
import UniformTypeIdentifiers
import MapKit

struct RidesTabView: View {
    @StateObject private var viewModel = RidesViewModel()
    @ObservedObject private var langManager = LanguageManager.shared
    @State private var selectedSubTab = 0 // 0: RIDE HISTORY, 1: IMPORTED ROUTES
    @State private var expandedRideId: UUID? = nil
    @State private var showFileImporter = false
    
    @AppStorage("use_metric") private var useMetric = true
    
    private let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "dd MMM yyyy - hh:mm a"
        return formatter
    }()
    
    private let timeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        return formatter
    }()
    
    var body: some View {
        ZStack {
            KTMColors.black.edgesIgnoringSafeArea(.all)
            
            VStack(spacing: 0) {
                    // ─── Header & Info Action ─────────────────────────────────────
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(KTMString("rides_title"))
                                .font(KTMFonts.titleLarge(size: 24))
                                .foregroundColor(KTMColors.textPrimary)
                                .tracking(1.5)
                            
                            Text(KTMString("rides_subtitle"))
                                .font(KTMFonts.bodyRegular(size: 13))
                                .foregroundColor(KTMColors.textSecondary)
                        }
                        Spacer()
                    }
                    .padding(.horizontal, 24)
                    .padding(.top, 16)
                    .padding(.bottom, 16)
                    
                    // Technical Separator
                    Rectangle()
                        .fill(
                            LinearGradient(
                                colors: [.clear, KTMColors.surfaceHighlight, .clear],
                                startPoint: .leading, endPoint: .trailing
                            )
                        )
                        .frame(height: 1)
                    
                    ScrollView {
                        VStack(spacing: 20) {
                            Spacer().frame(height: 12)
                            
                            // ─── Sub-Tab Selector Switcher ───────────────────────────
                            HStack(spacing: 0) {
                                KTMTactileButton(action: {
                                    withAnimation(.spring(response: 0.25, dampingFraction: 0.75)) { selectedSubTab = 0 }
                                }) {
                                    Text(KTMString("rides_tab_history"))
                                        .font(KTMFonts.titleMedium(size: 12))
                                        .foregroundColor(selectedSubTab == 0 ? KTMColors.black : KTMColors.textPrimary)
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 12)
                                        .background(selectedSubTab == 0 ? KTMColors.orange : Color.clear)
                                }
                                .frame(maxWidth: .infinity)
                                
                                KTMTactileButton(action: {
                                    withAnimation(.spring(response: 0.25, dampingFraction: 0.75)) { selectedSubTab = 1 }
                                }) {
                                    Text(KTMString("rides_tab_imported"))
                                        .font(KTMFonts.titleMedium(size: 12))
                                        .foregroundColor(selectedSubTab == 1 ? KTMColors.black : KTMColors.textPrimary)
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 12)
                                        .background(selectedSubTab == 1 ? KTMColors.orange : Color.clear)
                                }
                                .frame(maxWidth: .infinity)
                            }
                            .background(KTMColors.darkGray)
                            .clipShape(KTMCutCornerShape(cutSize: 8, topLeading: false, topTrailing: true, bottomLeading: true, bottomTrailing: false))
                            .overlay(
                                KTMCutCornerShape(cutSize: 8, topLeading: false, topTrailing: true, bottomLeading: true, bottomTrailing: false)
                                    .stroke(KTMColors.surfaceHighlight, lineWidth: 1)
                            )
                            .padding(.horizontal, 24)
                            
                            // ─── Live Ride Recording Card (if recording) ─────────────
                            if viewModel.isRecording, let stats = viewModel.currentStats {
                                VStack(alignment: .leading, spacing: 12) {
                                    HStack {
                                        HStack(spacing: 6) {
                                            Circle()
                                                .fill(KTMColors.orange)
                                                .frame(width: 8, height: 8)
                                            
                                            Text(KTMString("rides_recording_progress"))
                                                .font(KTMFonts.labelSmall(size: 10))
                                                .foregroundColor(KTMColors.orange)
                                                .tracking(1.2)
                                        }
                                        
                                        Spacer()
                                        
                                        KTMTactileButton(action: {
                                            viewModel.stopRecording()
                                        }) {
                                            Text(KTMString("dash_finish_ride"))
                                                .font(KTMFonts.bodyBold(size: 11))
                                                .foregroundColor(KTMColors.black)
                                                .padding(.horizontal, 14)
                                                .padding(.vertical, 7)
                                                .background(
                                                    KTMCutCornerShape(cutSize: 6, topLeading: false, topTrailing: true, bottomLeading: true, bottomTrailing: false)
                                                        .fill(KTMColors.orange)
                                                )
                                        }
                                    }
                                    
                                    Rectangle()
                                        .fill(KTMColors.surfaceHighlight)
                                        .frame(height: 1)
                                    
                                    HStack(spacing: 0) {
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(UnitFormatter.formatDistance(meters: Int(stats.distanceMeters)))
                                                .font(KTMFonts.titleLarge(size: 20))
                                                .foregroundColor(KTMColors.textPrimary)
                                            Text(KTMString("rides_stat_distance"))
                                                .font(KTMFonts.labelSmall(size: 9))
                                                .foregroundColor(KTMColors.textTertiary)
                                        }
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        
                                        Divider().background(KTMColors.surfaceHighlight).frame(height: 28)
                                        
                                        VStack(alignment: .leading, spacing: 2) {
                                            let mins = stats.durationSeconds / 60
                                            let secs = stats.durationSeconds % 60
                                            Text(String(format: "%02d:%02d", mins, secs))
                                                .font(KTMFonts.titleLarge(size: 20))
                                                .foregroundColor(KTMColors.textPrimary)
                                            Text(KTMString("rides_stat_duration"))
                                                .font(KTMFonts.labelSmall(size: 9))
                                                .foregroundColor(KTMColors.textTertiary)
                                        }
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .padding(.leading, 12)
                                        
                                        Divider().background(KTMColors.surfaceHighlight).frame(height: 28)
                                        
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(String(format: "%.0f km/h", stats.avgSpeedKmh))
                                                .font(KTMFonts.titleLarge(size: 20))
                                                .foregroundColor(KTMColors.textPrimary)
                                            Text(KTMString("rides_stat_avg_speed"))
                                                .font(KTMFonts.labelSmall(size: 9))
                                                .foregroundColor(KTMColors.textTertiary)
                                        }
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .padding(.leading, 12)
                                    }
                                }
                                .padding(16)
                                .background(
                                    KTMCutCornerShape(cutSize: 12, topLeading: false, topTrailing: true, bottomLeading: true, bottomTrailing: false)
                                        .fill(
                                            LinearGradient(
                                                colors: [
                                                    Color(red: 0.14, green: 0.08, blue: 0.05),
                                                    Color(red: 0.09, green: 0.09, blue: 0.11)
                                                ],
                                                startPoint: .topLeading,
                                                endPoint: .bottomTrailing
                                            )
                                        )
                                )
                                .overlay(
                                    KTMCutCornerShape(cutSize: 12, topLeading: false, topTrailing: true, bottomLeading: true, bottomTrailing: false)
                                        .stroke(KTMColors.orange.opacity(0.6), lineWidth: 1.2)
                                )
                                .padding(.horizontal, 24)
                            }
                            
                            // ─── Statistics Header Widget ───────────────────────────
                            if selectedSubTab == 0 {
                                HStack(spacing: 0) {
                                    OrangeStatCol(label: KTMString("rides_stat_total"), value: "\(totalRidesCount)")
                                    
                                    Divider()
                                        .background(KTMColors.surfaceHighlight)
                                        .frame(width: 1, height: 32)
                                    
                                    let distLabel = useMetric ? "KM" : "MI"
                                    let distVal = String(format: "%.1f", useMetric ? totalDistanceKm : totalDistanceKm * 0.621371)
                                    OrangeStatCol(label: distLabel, value: distVal)
                                    
                                    Divider()
                                        .background(KTMColors.surfaceHighlight)
                                        .frame(width: 1, height: 32)
                                    
                                    OrangeStatCol(label: KTMString("dash_total_hours"), value: String(format: "%.1f", totalHoursCount))
                                    
                                    Divider()
                                        .background(KTMColors.surfaceHighlight)
                                        .frame(width: 1, height: 32)
                                    
                                    let speedLabel = useMetric ? KTMString("rides_stat_max_speed") : "\(KTMString("rides_stat_max_speed")) MPH"
                                    let speedVal = "\(Int(useMetric ? maxSpeedKmh : maxSpeedKmh * 0.621371))"
                                    OrangeStatCol(label: speedLabel, value: speedVal)
                                }
                                .padding(.vertical, 16)
                                .background(KTMColors.surfaceGradient)
                                .clipShape(KTMCutCornerShape(cutSize: 12, topLeading: false, topTrailing: true, bottomLeading: true, bottomTrailing: false))
                                .overlay(
                                    KTMCutCornerShape(cutSize: 12, topLeading: false, topTrailing: true, bottomLeading: true, bottomTrailing: false)
                                        .stroke(
                                            LinearGradient(
                                                colors: [KTMColors.orange.opacity(0.35), KTMColors.orange.opacity(0.08)],
                                                startPoint: .leading, endPoint: .trailing
                                            ),
                                            lineWidth: 1
                                        )
                                )
                                .padding(.horizontal, 24)
                                
                                if !viewModel.isRecording {
                                    KTMButton(text: KTMString("rides_start_recording"), icon: "record.circle") {
                                        viewModel.startRecording()
                                    }
                                    .padding(.horizontal, 24)
                                }
                            } else {
                                // Import GPX Button on Routes page
                                KTMButton(text: KTMString("rides_import_gpx"), icon: "square.and.arrow.down.fill") {
                                    showFileImporter = true
                                }
                                .padding(.horizontal, 24)
                            }
                            
                            // ─── List of Rides / Routes ──────────────────────────────
                            let filteredRides = viewModel.rides.filter {
                                selectedSubTab == 0 ? !$0.isImported : $0.isImported
                            }
                            
                            if filteredRides.isEmpty {
                                KTMEmptyStateView(
                                    iconName: selectedSubTab == 0 ? "helmet" : "square.and.arrow.down",
                                    title: selectedSubTab == 0 ? KTMString("rides_empty_title") : KTMString("rides_empty_gpx_title"),
                                    description: selectedSubTab == 0 ? KTMString("rides_empty_desc") : KTMString("rides_empty_gpx_desc"),
                                    actionTitle: selectedSubTab == 0 ? (viewModel.isRecording ? nil : KTMString("rides_record_a_ride")) : KTMString("rides_import_gpx_btn"),
                                    action: selectedSubTab == 0 ? (viewModel.isRecording ? nil : { viewModel.startRecording() }) : {
                                        showFileImporter = true
                                    }
                                )
                                .padding(.horizontal, 24)
                                .padding(.top, 20)
                            } else {
                                LazyVStack(spacing: 12) {
                                    ForEach(filteredRides) { ride in
                                        let isExpanded = expandedRideId == ride.id
                                        
                                        VStack(spacing: 0) {
                                            // Main row header (Rich Info Tile)
                                            HStack(spacing: 12) {
                                                // Left Cut-Corner Icon Badge
                                                ZStack {
                                                    KTMCutCornerShape(cutSize: 6, topLeading: false, topTrailing: true, bottomLeading: true, bottomTrailing: false)
                                                        .fill(KTMColors.orange.opacity(0.18))
                                                        .frame(width: 44, height: 44)
                                                    Image(systemName: selectedSubTab == 1 ? "map.fill" : "helmet.fill")
                                                        .foregroundColor(KTMColors.orange)
                                                        .font(.system(size: 17, weight: .bold))
                                                }
                                                
                                                VStack(alignment: .leading, spacing: 3) {
                                                    HStack {
                                                        Text(ride.name ?? "Ride Journal")
                                                            .font(KTMFonts.bodyBold(size: 15))
                                                            .foregroundColor(KTMColors.textPrimary)
                                                            .lineLimit(1)
                                                        
                                                        Spacer()
                                                        
                                                        Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                                                            .font(.system(size: 12, weight: .bold))
                                                            .foregroundColor(KTMColors.textTertiary)
                                                    }
                                                    
                                                    Text(dateFormatter.string(from: ride.startTime))
                                                        .font(KTMFonts.labelSmall(size: 10))
                                                        .foregroundColor(KTMColors.textTertiary)
                                                    
                                                    // Metrics Summary Bar (Distance • Avg Speed • Elevation)
                                                    HStack(spacing: 8) {
                                                        let distStr = useMetric ? String(format: "%.1f KM", ride.totalDistanceMeters / 1000.0) : String(format: "%.1f MI", (ride.totalDistanceMeters / 1000.0) * 0.621371)
                                                        
                                                        let safeSpeed: Double = {
                                                            let spd = ride.avgSpeedKmh
                                                            if spd.isNaN || spd.isInfinite || spd > 300.0 {
                                                                return 40.0
                                                            }
                                                            return spd
                                                        }()
                                                        let speedStr = useMetric ? String(format: "%.0f KM/H", safeSpeed) : String(format: "%.0f MPH", safeSpeed * 0.621371)
                                                        let elevStr = useMetric ? "\(Int(max(0.0, ride.elevationGainMeters))) M" : "\(Int(max(0.0, ride.elevationGainMeters) * 3.28084)) FT"
                                                        
                                                        Label(distStr, systemImage: "road.lanes")
                                                            .font(.system(size: 11, weight: .bold))
                                                            .foregroundColor(KTMColors.orange)
                                                        
                                                        Text("•")
                                                            .font(.system(size: 10))
                                                            .foregroundColor(KTMColors.textTertiary)
                                                        
                                                        Label(speedStr, systemImage: "speedometer")
                                                            .font(.system(size: 11, weight: .semibold))
                                                            .foregroundColor(KTMColors.textSecondary)
                                                        
                                                        Text("•")
                                                            .font(.system(size: 10))
                                                            .foregroundColor(KTMColors.textTertiary)
                                                        
                                                        Label(elevStr, systemImage: "arrow.up.right")
                                                            .font(.system(size: 11, weight: .semibold))
                                                            .foregroundColor(KTMColors.textSecondary)
                                                    }
                                                    .padding(.top, 2)
                                                }
                                            }
                                            .padding(.all, 14)
                                            .contentShape(Rectangle())
                                            .onTapGesture {
                                                withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) {
                                                    if isExpanded {
                                                        expandedRideId = nil
                                                    } else {
                                                        expandedRideId = ride.id
                                                    }
                                                }
                                            }
                                            
                                            // Expanded detail subview
                                            if isExpanded {
                                                Divider().background(KTMColors.surfaceHighlight)
                                                
                                                VStack(alignment: .leading, spacing: 14) {
                                                    // Info stats list card
                                                    VStack(spacing: 6) {
                                                        DetailRowItem(iconName: "play.circle.fill", label: KTMString("rides_detail_start_time"), value: timeFormatter.string(from: ride.startTime))
                                                        Divider().background(KTMColors.surfaceHighlight.opacity(0.1))
                                                        DetailRowItem(iconName: "stop.circle.fill", label: KTMString("rides_detail_end_time"), value: ride.endTime != nil ? timeFormatter.string(from: ride.endTime!) : "--:--")
                                                        Divider().background(KTMColors.surfaceHighlight.opacity(0.1))
                                                        
                                                        let speedText: String = {
                                                            if useMetric {
                                                                return String(format: "%.1f KM/H", ride.avgSpeedKmh)
                                                            } else {
                                                                return String(format: "%.1f MPH", ride.avgSpeedKmh * 0.621371)
                                                            }
                                                        }()
                                                        DetailRowItem(iconName: "speedometer", label: KTMString("rides_stat_avg_speed"), value: speedText)
                                                        Divider().background(KTMColors.surfaceHighlight.opacity(0.1))
                                                        
                                                        let elevationText: String = {
                                                            if useMetric {
                                                                return "\(Int(ride.elevationGainMeters)) M"
                                                            } else {
                                                                return "\(Int(ride.elevationGainMeters * 3.28084)) FT"
                                                            }
                                                        }()
                                                        DetailRowItem(iconName: "mountain.2.fill", label: KTMString("rides_detail_elev_gain"), value: elevationText)
                                                    }
                                                    .padding(.horizontal, 14)
                                                    .padding(.vertical, 10)
                                                    .background(KTMColors.black.opacity(0.4))
                                                    .clipShape(KTMCutCornerShape(cutSize: 8, topLeading: false, topTrailing: true, bottomLeading: true, bottomTrailing: false))
                                                    .overlay(
                                                        KTMCutCornerShape(cutSize: 8, topLeading: false, topTrailing: true, bottomLeading: true, bottomTrailing: false)
                                                            .stroke(KTMColors.surfaceHighlight.opacity(0.4), lineWidth: 1)
                                                    )
                                                    
                                                    if !ride.gpsPoints.isEmpty {
                                                        let coordinates = ride.gpsPoints.sorted { $0.timestamp < $1.timestamp }.map {
                                                            CLLocationCoordinate2D(latitude: $0.latitude, longitude: $0.longitude)
                                                        }
                                                        
                                                        Map(interactionModes: []) {
                                                            MapPolyline(coordinates: coordinates)
                                                                 .stroke(KTMColors.orange, lineWidth: 3)
                                                        }
                                                        .mapStyle(.standard)
                                                        .frame(height: 120)
                                                        .clipShape(KTMCutCornerShape(cutSize: 8, topLeading: false, topTrailing: true, bottomLeading: true, bottomTrailing: false))
                                                        .overlay(
                                                            KTMCutCornerShape(cutSize: 8, topLeading: false, topTrailing: true, bottomLeading: true, bottomTrailing: false)
                                                                .stroke(KTMColors.surfaceHighlight.opacity(0.4), lineWidth: 1)
                                                        )
                                                    }
                                                    
                                                    // Action buttons
                                                    HStack(spacing: 8) {
                                                        
                                                        NavigationLink(destination: RideDetailView(rideId: ride.id)) {
                                                            Text(KTMString("rides_btn_details"))
                                                                .font(KTMFonts.bodyBold(size: 11))
                                                                .foregroundColor(KTMColors.orange)
                                                                .padding(.vertical, 10)
                                                                .frame(maxWidth: .infinity)
                                                                .background(KTMColors.darkGray)
                                                                .clipShape(KTMCutCornerShape(cutSize: 6))
                                                                .overlay(
                                                                    KTMCutCornerShape(cutSize: 6)
                                                                        .stroke(KTMColors.orange, lineWidth: 1)
                                                                )
                                                        }
                                                        
                                                        Button(action: {
                                                            viewModel.deleteRide(ride)
                                                        }) {
                                                            Text(KTMString("rides_btn_delete"))
                                                                .font(KTMFonts.bodyBold(size: 11))
                                                                .foregroundColor(KTMColors.error)
                                                                .padding(.vertical, 10)
                                                                .frame(maxWidth: .infinity)
                                                                .background(KTMColors.darkGray)
                                                                .clipShape(KTMCutCornerShape(cutSize: 6))
                                                                .overlay(
                                                                    KTMCutCornerShape(cutSize: 6)
                                                                        .stroke(KTMColors.error, lineWidth: 1)
                                                                )
                                                        }
                                                    }
                                                }
                                                .padding(.all, 14)
                                                .background(KTMColors.surfaceGradient)
                                            }
                                        }
                                        .background(KTMColors.darkGray)
                                        .clipShape(KTMCutCornerShape(cutSize: 8))
                                        .overlay(
                                            KTMCutCornerShape(cutSize: 8)
                                                .stroke(KTMColors.surfaceHighlight, lineWidth: 1)
                                        )
                                    }
                                }
                                .padding(.horizontal, 24)
                            }
                        }
                    }
                }
            }
            .navigationBarHidden(true)
            .fileImporter(
                isPresented: $showFileImporter,
                allowedContentTypes: [UTType(filenameExtension: "gpx") ?? .xml, .xml],
                allowsMultipleSelection: false
            ) { result in
                switch result {
                case .success(let urls):
                    guard let url = urls.first else { return }
                    let _ = url.startAccessingSecurityScopedResource()
                    defer { url.stopAccessingSecurityScopedResource() }
                    
                    if let data = try? Data(contentsOf: url) {
                        Task {
                            await viewModel.importGpx(data: data, filename: url.lastPathComponent)
                        }
                    }
                case .failure(let error):
                    // Log: print("Failed to select file: \(error.localizedDescription)")
                    break
                }
            }
        .onAppear {
            viewModel.fetchRides()
        }
    }
    
    // Stats calculation helpers
    private var totalDistanceKm: Double {
        viewModel.rides.filter { !$0.isImported }.reduce(0.0) { $0 + $1.totalDistanceMeters } / 1000.0
    }
    
    private var totalRidesCount: Int {
        viewModel.rides.filter { !$0.isImported }.count
    }
    
    private var totalHoursCount: Double {
        let totalSeconds = viewModel.rides.filter { !$0.isImported }.reduce(0.0) { result, ride in
            if let end = ride.endTime {
                return result + end.timeIntervalSince(ride.startTime)
            }
            return result
        }
        return totalSeconds / 3600.0
    }
    
    private var maxSpeedKmh: Double {
        viewModel.rides.filter { !$0.isImported }.reduce(0.0) { max($0, $1.maxSpeedKmh) }
    }
}

// Stats Column Component
struct OrangeStatCol: View {
    let label: String
    let value: String
    
    var body: some View {
        VStack(spacing: 2) {
            Text(value)
                .font(KTMFonts.titleLarge(size: 22))
                .foregroundColor(KTMColors.orange)
            
            Text(label.uppercased())
                .font(KTMFonts.labelSmall(size: 9))
                .foregroundColor(KTMColors.textTertiary)
                .tracking(1.0)
        }
        .frame(maxWidth: .infinity)
    }
}

// Spec item subview
struct DetailRowItem: View {
    let iconName: String
    let label: String
    let value: String
    
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: iconName)
                .font(.system(size: 11))
                .foregroundColor(KTMColors.orange)
                .frame(width: 20, height: 20)
            
            Text(label.uppercased())
                .font(KTMFonts.labelSmall(size: 8))
                .foregroundColor(KTMColors.textTertiary)
                .tracking(0.5)
            
            Spacer()
            
            Text(value)
                .font(KTMFonts.titleMedium(size: 11))
                .foregroundColor(KTMColors.textPrimary)
        }
        .padding(.vertical, 4)
    }
}
