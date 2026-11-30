import SwiftUI
import CoreLocation

struct OfflineMapsSheet: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var manager = OfflineMapManager.shared

    var currentMapCenter: CLLocationCoordinate2D? = nil

    @State private var selectedTab: Int = 0 // 0: States, 1: Riding Zones, 2: Countries, 3: Saved
    @State private var selectedCountryCode: String = "IN"
    @State private var searchQuery: String = ""
    @State private var showCustomAreaPrompt = false
    @State private var customAreaName = ""

    private var filteredRegions: [OfflineRegion] {
        let base: [OfflineRegion]
        switch selectedTab {
        case 0:
            base = manager.regions.filter { $0.type == .state && $0.countryCode == selectedCountryCode }
        case 1:
            base = manager.regions.filter { $0.type == .ridingZone }
        case 2:
            base = manager.regions.filter { $0.type == .country }
        default:
            base = manager.regions.filter { $0.status == .downloaded || $0.status == .downloading || $0.isCustomArea }
        }
        let q = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        if q.isEmpty { return base }
        return base.filter { $0.name.localizedCaseInsensitiveContains(q) }
    }

    var body: some View {
        NavigationView {
            ZStack {
                KTMColors.black.ignoresSafeArea()

                VStack(spacing: 12) {
                    // Storage Summary + Download Current Area
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("OFFLINE VECTOR MAPS")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundColor(KTMColors.orange)
                                .tracking(0.8)
                            Text("\(manager.downloadedCount) region(s) • \(manager.totalDownloadedMb) MB cached")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundColor(.white)
                        }
                        Spacer()
                        Button(action: {
                            KTMHaptics.medium()
                            customAreaName = "My Riding Area"
                            showCustomAreaPrompt = true
                        }) {
                            HStack(spacing: 6) {
                                Image(systemName: "plus.circle.fill")
                                    .font(.system(size: 13))
                                Text("This Area")
                                    .font(.system(size: 12, weight: .bold))
                            }
                            .foregroundColor(.black)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(KTMColors.orange)
                            .clipShape(Capsule())
                        }
                    }
                    .padding(14)
                    .background(KTMColors.darkGray)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .padding(.horizontal, 16)

                    // Search Bar
                    HStack(spacing: 8) {
                        Image(systemName: "magnifyingglass")
                            .foregroundColor(.white.opacity(0.5))
                        TextField("Search states, zones, countries...", text: $searchQuery)
                            .foregroundColor(.white)
                            .font(.system(size: 14))
                        if !searchQuery.isEmpty {
                            Button(action: { searchQuery = "" }) {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundColor(.white.opacity(0.4))
                            }
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .background(KTMColors.darkGray)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .padding(.horizontal, 16)

                    // Tabs
                    Picker("Category", selection: $selectedTab) {
                        Text("States").tag(0)
                        Text("Zones").tag(1)
                        Text("Countries").tag(2)
                        Text("Saved").tag(3)
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal, 16)

                    // Country Filter Chips (when States tab is selected)
                    if selectedTab == 0 {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(PreconfiguredOfflineRegions.supportedCountries) { country in
                                    let isSelected = selectedCountryCode == country.code
                                    Button(action: {
                                        KTMHaptics.light()
                                        selectedCountryCode = country.code
                                    }) {
                                        Text("\(country.flag) \(country.name)")
                                            .font(.system(size: 12, weight: .semibold))
                                            .foregroundColor(isSelected ? .black : .white)
                                            .padding(.horizontal, 12)
                                            .padding(.vertical, 6)
                                            .background(isSelected ? KTMColors.orange : KTMColors.darkGray)
                                            .clipShape(Capsule())
                                    }
                                }
                            }
                            .padding(.horizontal, 16)
                        }
                    }

                    // Regions List
                    if filteredRegions.isEmpty {
                        Spacer()
                        VStack(spacing: 8) {
                            Image(systemName: "map.fill")
                                .font(.system(size: 32))
                                .foregroundColor(.white.opacity(0.25))
                            Text(selectedTab == 3 ? "No saved offline regions yet" : "No matching regions")
                                .font(.system(size: 14, weight: .medium))
                                .foregroundColor(.white.opacity(0.5))
                        }
                        Spacer()
                    } else {
                        List {
                            ForEach(filteredRegions) { region in
                                OfflineRegionRow(
                                    region: region,
                                    onDownload: {
                                        KTMHaptics.medium()
                                        manager.downloadRegion(region)
                                    },
                                    onDelete: {
                                        KTMHaptics.warning()
                                        manager.deleteRegion(region)
                                    }
                                )
                                .listRowBackground(KTMColors.darkGray)
                                .listRowSeparatorTint(Color.white.opacity(0.08))
                            }
                        }
                        .listStyle(.plain)
                        .scrollContentBackground(.hidden)
                    }
                }
                .padding(.top, 8)
            }
            .navigationTitle("Offline Maps")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") { dismiss() }
                        .foregroundColor(KTMColors.orange)
                        .fontWeight(.bold)
                }
            }
            .onAppear {
                let loc = currentMapCenter ?? DeviceSensorProvider.shared.location?.coordinate
                selectedCountryCode = PreconfiguredOfflineRegions.detectCountryCode(lat: loc?.latitude, lon: loc?.longitude)
            }
            .alert("Download Current Area", isPresented: $showCustomAreaPrompt) {
                TextField("Area Name", text: $customAreaName)
                Button("Download (~18 MB)") {
                    let center = currentMapCenter
                        ?? DeviceSensorProvider.shared.location?.coordinate
                        ?? CLLocationCoordinate2D(latitude: 18.5204, longitude: 73.8567)
                    manager.downloadCustomArea(name: customAreaName, center: center, radiusKm: 35.0)
                    selectedTab = 3
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Caches a 35 km radius of OpenFreeMap vector tiles around your current map view for offline riding.")
            }
        }
    }
}

private struct OfflineRegionRow: View {
    let region: OfflineRegion
    let onDownload: () -> Void
    let onDelete: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(region.name)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(.white)

                    HStack(spacing: 6) {
                        Text("z\(Int(region.minZoom))–z\(Int(region.maxZoom))")
                        Text("•")
                        if region.status == .downloaded && region.downloadedBytes > 0 {
                            Text("\(max(1, Int(region.downloadedBytes / (1024 * 1024)))) MB")
                        } else {
                            Text("~\(region.sizeMb) MB")
                        }
                        if region.status == .downloaded {
                            Text("• Ready Offline")
                                .foregroundColor(KTMColors.success)
                        } else if region.status == .failed {
                            Text("• Failed")
                                .foregroundColor(KTMColors.error)
                        }
                    }
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(.white.opacity(0.6))
                }

                Spacer()

                switch region.status {
                case .notDownloaded, .failed:
                    Button(action: onDownload) {
                        Image(systemName: "arrow.down.circle.fill")
                            .font(.system(size: 24))
                            .foregroundColor(KTMColors.orange)
                    }
                    .buttonStyle(.plain)

                case .downloading:
                    HStack(spacing: 6) {
                        ProgressView()
                            .tint(KTMColors.orange)
                        Text("\(region.progressPercent)%")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundColor(KTMColors.orange)
                    }

                case .downloaded:
                    Button(action: onDelete) {
                        Image(systemName: "trash.circle.fill")
                            .font(.system(size: 24))
                            .foregroundColor(KTMColors.error.opacity(0.85))
                    }
                    .buttonStyle(.plain)
                }
            }

            if region.status == .downloading {
                ProgressView(value: Double(region.progressPercent), total: 100.0)
                    .tint(KTMColors.orange)
            }
        }
        .padding(.vertical, 4)
    }
}
