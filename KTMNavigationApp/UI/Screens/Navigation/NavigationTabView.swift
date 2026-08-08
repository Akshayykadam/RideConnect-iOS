import SwiftUI
import MapKit

struct NavigationTabView: View {
    @StateObject private var viewModel = NavigationViewModel()
    @AppStorage("use_metric") private var useMetric = true
    @AppStorage("preferred_nav_provider") private var preferredProvider = "AUTO_DETECT"
    
    var body: some View {
        ZStack {
            KTMColors.black.edgesIgnoringSafeArea(.all)
            
            VStack(spacing: 0) {
                // ─── Header Title ─────────────────────────────────────────────
                VStack(alignment: .leading, spacing: 4) {
                    Text("NAVIGATION")
                        .font(KTMFonts.titleLarge(size: 24))
                        .foregroundColor(KTMColors.textPrimary)
                        .tracking(1.5)
                    
                    Text(viewModel.isBluetoothConnected ? "Ready to stream coordinates to TFT" : "BLE not connected — local display only")
                        .font(KTMFonts.bodyRegular(size: 13))
                        .foregroundColor(viewModel.isBluetoothConnected ? KTMColors.success : KTMColors.textSecondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 24)
                .padding(.top, 16)
                .padding(.bottom, 12)
                
                // Technical Separator
                Rectangle()
                    .fill(
                        LinearGradient(
                            colors: [.clear, KTMColors.surfaceHighlight, .clear],
                            startPoint: .leading, endPoint: .trailing
                        )
                    )
                    .frame(height: 1)
                
                // ─── Search & Controls Bar ────────────────────────────────────
                VStack(spacing: 8) {
                    HStack(spacing: 8) {
                        HStack(spacing: 8) {
                            Image(systemName: "magnifyingglass")
                                .foregroundColor(KTMColors.orange)
                            
                            TextField("Search destination...", text: Binding(
                                get: { viewModel.searchQuery },
                                set: { viewModel.updateSearchQuery($0) }
                            ))
                            .foregroundColor(KTMColors.textPrimary)
                            .autocapitalization(.none)
                            .disableAutocorrection(true)
                            
                            if !viewModel.searchQuery.isEmpty {
                                Button(action: { viewModel.updateSearchQuery("") }) {
                                    Image(systemName: "xmark.circle.fill")
                                        .foregroundColor(KTMColors.textTertiary)
                                }
                            }
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                        .background(KTMColors.darkGray)
                        .clipShape(KTMCutCornerShape(cutSize: 8))
                        .overlay(
                            KTMCutCornerShape(cutSize: 8)
                                .stroke(KTMColors.surfaceHighlight, lineWidth: 1)
                        )
                        
                        // Pin Mode Toggle Button
                        Button(action: {
                            viewModel.isPickingDestinationOnMap.toggle()
                        }) {
                            Image(systemName: viewModel.isPickingDestinationOnMap ? "mappin.and.ellipse.circle.fill" : "mappin.and.ellipse")
                                .font(.system(size: 18, weight: .bold))
                                .foregroundColor(viewModel.isPickingDestinationOnMap ? KTMColors.black : KTMColors.orange)
                                .padding(10)
                                .background(viewModel.isPickingDestinationOnMap ? KTMColors.orange : KTMColors.darkGray)
                                .clipShape(KTMCutCornerShape(cutSize: 8))
                                .overlay(
                                    KTMCutCornerShape(cutSize: 8)
                                        .stroke(KTMColors.orange, lineWidth: 1)
                                )
                        }
                    }
                    .padding(.horizontal, 24)
                    .padding(.top, 8)
                    
                    // Search Predictions Dropdown Overlay
                    if !viewModel.searchResults.isEmpty {
                        ScrollView {
                            VStack(spacing: 0) {
                                ForEach(viewModel.searchResults, id: \.self) { result in
                                    Button(action: {
                                        viewModel.selectSearchResult(result)
                                    }) {
                                        HStack(spacing: 12) {
                                            Image(systemName: "mappin.circle.fill")
                                                .foregroundColor(KTMColors.orange)
                                            VStack(alignment: .leading, spacing: 2) {
                                                Text(result.title)
                                                    .font(KTMFonts.bodyBold(size: 14))
                                                    .foregroundColor(KTMColors.textPrimary)
                                                Text(result.subtitle)
                                                    .font(KTMFonts.labelSmall(size: 10))
                                                    .foregroundColor(KTMColors.textSecondary)
                                                    .lineLimit(1)
                                            }
                                            Spacer()
                                        }
                                        .padding(.horizontal, 16)
                                        .padding(.vertical, 10)
                                        .contentShape(Rectangle())
                                    }
                                    Divider().background(KTMColors.surfaceHighlight.opacity(0.3))
                                }
                            }
                        }
                        .frame(maxHeight: 180)
                        .background(KTMColors.darkGray)
                        .clipShape(KTMCutCornerShape(cutSize: 8))
                        .overlay(
                            KTMCutCornerShape(cutSize: 8)
                                .stroke(KTMColors.orange.opacity(0.5), lineWidth: 1)
                        )
                        .padding(.horizontal, 24)
                    }
                }
                
                // ─── Main Map Content Layer ───────────────────────────────────
                ZStack(alignment: .top) {
                    MapKitMapView(
                        destinationCoordinate: viewModel.selectedDestination,
                        destinationTitle: viewModel.selectedDestinationTitle,
                        routePolylineCoordinates: viewModel.remainingRouteCoordinates,
                        isPickingDestination: viewModel.isPickingDestinationOnMap,
                        onSelectCoordinate: { coord in
                            viewModel.isPickingDestinationOnMap = false
                            viewModel.selectMapCoordinate(coord, title: "Pinned Destination")
                        }
                    )
                    .edgesIgnoringSafeArea(.all)
                    
                    // Tap on map notification banner when in picking mode
                    if viewModel.isPickingDestinationOnMap {
                        HStack(spacing: 8) {
                            Image(systemName: "hand.tap.fill")
                                .foregroundColor(KTMColors.black)
                            Text("TAP ANYWHERE ON MAP TO SET DESTINATION")
                                .font(KTMFonts.labelSmall(size: 10))
                                .foregroundColor(KTMColors.black)
                                .bold()
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                        .background(KTMColors.orange)
                        .clipShape(Capsule())
                        .padding(.top, 12)
                    }
                    
                    // ─── Active Turn Navigation HUD Banner Overlay ────────────
                    if viewModel.navState != .idle, let update = viewModel.currentUpdate {
                        VStack(spacing: 0) {
                            HStack(spacing: 16) {
                                ZStack {
                                    KTMCutCornerShape(cutSize: 8, topLeading: false, topTrailing: true, bottomLeading: true, bottomTrailing: false)
                                        .fill(KTMColors.orange)
                                        .frame(width: 52, height: 52)
                                    
                                    Image(systemName: update.turnIcon.sfSymbolName)
                                        .font(.system(size: 26, weight: .black))
                                        .foregroundColor(KTMColors.black)
                                }
                                
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(formatDistance(meters: update.distanceToTurnMeters))
                                        .font(KTMFonts.titleLarge(size: 20))
                                        .foregroundColor(KTMColors.orange)
                                        .bold()
                                    
                                    Text(update.turnInstruction.uppercased())
                                        .font(KTMFonts.bodyBold(size: 13))
                                        .foregroundColor(KTMColors.textPrimary)
                                        .lineLimit(2)
                                }
                                Spacer()
                            }
                            .padding(14)
                            .background(KTMColors.darkGray.opacity(0.95))
                            .clipShape(KTMCutCornerShape(cutSize: 12, topLeading: false, topTrailing: true, bottomLeading: true, bottomTrailing: false))
                            .overlay(
                                KTMCutCornerShape(cutSize: 12, topLeading: false, topTrailing: true, bottomLeading: true, bottomTrailing: false)
                                    .stroke(KTMColors.orange, lineWidth: 1.5)
                            )
                            .padding(.horizontal, 16)
                            .padding(.top, 12)
                            
                            Spacer()
                            
                            // Bottom Trip Stats Overlay Card
                            VStack(spacing: 12) {
                                HStack(spacing: 12) {
                                    NavStatItem(iconName: "clock.fill", label: "ETA", value: "\(update.etaMinutes) MIN")
                                    
                                    Spacer()
                                    Divider().background(KTMColors.surfaceHighlight).frame(height: 28)
                                    Spacer()
                                    
                                    let remainingStr = formatDistance(meters: update.remainingDistanceMeters)
                                    NavStatItem(iconName: "arrow.triangle.turn.up.right.diamond.fill", label: "LEFT", value: remainingStr)
                                    
                                    Spacer()
                                    Divider().background(KTMColors.surfaceHighlight).frame(height: 28)
                                    Spacer()
                                    
                                    NavStatItem(iconName: "map.fill", label: "VIA", value: preferredNavName)
                                }
                                
                                KTMButton(text: "STOP NAVIGATION", icon: "stop.fill") {
                                    viewModel.stopNavigation()
                                }
                            }
                            .padding(16)
                            .background(KTMColors.darkGray.opacity(0.95))
                            .clipShape(KTMCutCornerShape(cutSize: 12, topLeading: false, topTrailing: true, bottomLeading: true, bottomTrailing: false))
                            .overlay(
                                KTMCutCornerShape(cutSize: 12, topLeading: false, topTrailing: true, bottomLeading: true, bottomTrailing: false)
                                    .stroke(KTMColors.surfaceHighlight, lineWidth: 1)
                            )
                            .padding(.horizontal, 16)
                            .padding(.bottom, 16)
                        }
                    }
                }
            }
            
            // ─── DESTINATION REACHED MODAL DIALOG POPUP ─────────────────────
            if viewModel.showArrivalDialog {
                ZStack {
                    Color.black.opacity(0.85)
                        .edgesIgnoringSafeArea(.all)
                    
                    VStack(spacing: 16) {
                        ZStack {
                            Circle()
                                .fill(KTMColors.success.opacity(0.15))
                                .frame(width: 64, height: 64)
                            
                            Image(systemName: "flag.checkered.circle.fill")
                                .foregroundColor(KTMColors.success)
                                .font(.system(size: 36))
                        }
                        
                        Text("DESTINATION REACHED!")
                            .font(.system(size: 20, weight: .black)).italic()
                            .foregroundColor(KTMColors.success)
                            .tracking(1.5)
                        
                        Text("You have safely arrived at your destination: \(viewModel.selectedDestinationTitle ?? "Pinned Location").")
                            .font(KTMFonts.bodyRegular(size: 14))
                            .foregroundColor(KTMColors.textSecondary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 12)
                            .lineSpacing(4)
                        
                        KTMButton(text: "DISMISS & STOP", icon: "checkmark.circle.fill") {
                            viewModel.dismissArrivalDialog()
                        }
                        .padding(.top, 8)
                    }
                    .padding(.all, 24)
                    .background(KTMColors.darkGray)
                    .clipShape(KTMCutCornerShape(cutSize: 20, topLeading: false, topTrailing: true, bottomLeading: true, bottomTrailing: false))
                    .overlay(
                        KTMCutCornerShape(cutSize: 20, topLeading: false, topTrailing: true, bottomLeading: true, bottomTrailing: false)
                            .stroke(KTMColors.success, lineWidth: 2)
                    )
                    .padding(.horizontal, 24)
                }
                .transition(.asymmetric(insertion: .scale(scale: 0.95).combined(with: .opacity), removal: .opacity))
            }
        }
    }
    
    // Sub-component for nav stats items
    @ViewBuilder
    private func NavStatItem(iconName: String, label: String, value: String) -> some View {
        VStack(spacing: 2) {
            Image(systemName: iconName)
                .foregroundColor(KTMColors.orange)
                .font(.system(size: 14))
            
            Text(value)
                .font(KTMFonts.titleLarge(size: 14))
                .foregroundColor(KTMColors.textPrimary)
            
            Text(label)
                .font(KTMFonts.labelSmall(size: 8))
                .foregroundColor(KTMColors.textTertiary)
        }
        .frame(maxWidth: .infinity)
    }
    
    // Formatting distance helper
    private func formatDistance(meters: Int) -> String {
        if meters <= 0 { return "--" }
        if useMetric {
            if meters >= 1000 {
                return String(format: "%.1f KM", Double(meters) / 1000.0)
            } else {
                return "\(meters) M"
            }
        } else {
            let miles = Double(meters) / 1609.344
            if miles >= 0.1 {
                return String(format: "%.1f MI", miles)
            } else {
                let feet = Int(Double(meters) * 3.28084)
                return "\(feet) FT"
            }
        }
    }
    
    private var preferredNavName: String {
        if viewModel.currentUpdate?.turnInstruction.contains("Simulated") == true {
            return "SIMULATOR"
        }
        switch preferredProvider {
        case "GOOGLE_MAPS": return "GOOGLE MAPS"
        case "ORGANIC_MAPS": return "ORGANIC MAPS"
        case "WAZE": return "WAZE"
        case "KURVIGER": return "KURVIGER"
        case "OSMAND": return "OSMAND"
        case "CALIMOTO": return "CALIMOTO"
        default: return "AUTO-DETECT"
        }
    }
}
