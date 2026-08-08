import SwiftUI
import MapKit

struct NavigationTabView: View {
    @StateObject private var viewModel = NavigationViewModel()
    @AppStorage("use_metric") private var useMetric = true
    @AppStorage("preferred_nav_provider") private var preferredProvider = "AUTO_DETECT"
    
    @State private var isSatellite = false
    @State private var showsTraffic = true
    @State private var recenterTrigger = 0
    
    var body: some View {
        ZStack(alignment: .top) {
            // ─── 1. Full Screen 2D Motorcycle Map Layer (Edge-to-Edge) ────
            MapKitMapView(
                destinationCoordinate: viewModel.selectedDestination,
                destinationTitle: viewModel.selectedDestinationTitle,
                routePolylineCoordinates: viewModel.remainingRouteCoordinates,
                isPickingDestination: viewModel.isPickingDestinationOnMap,
                isSatellite: isSatellite,
                showsTraffic: showsTraffic,
                recenterTrigger: recenterTrigger,
                onSelectCoordinate: { coord in
                    KTMHaptics.medium()
                    viewModel.isPickingDestinationOnMap = false
                    viewModel.selectMapCoordinate(coord, title: "Pinned Location")
                }
            )
            .edgesIgnoringSafeArea(.all)
            
            // ─── 2. Ultra-Sleek Floating Top Search Capsule ───────────────
            VStack(spacing: 8) {
                // Floating Compact Search Bar (Minimal top padding)
                HStack(spacing: 10) {
                    Image(systemName: "magnifyingglass")
                        .foregroundColor(KTMColors.orange)
                        .font(.system(size: 15, weight: .bold))
                    
                    TextField("Where to? (Search address or paste link)...", text: Binding(
                        get: { viewModel.searchQuery },
                        set: { viewModel.updateSearchQuery($0) }
                    ))
                    .foregroundColor(KTMColors.textPrimary)
                    .font(KTMFonts.bodyRegular(size: 13))
                    .autocapitalization(.none)
                    .disableAutocorrection(true)
                    
                    if !viewModel.searchQuery.isEmpty {
                        Button(action: {
                            KTMHaptics.light()
                            viewModel.updateSearchQuery("")
                        }) {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundColor(KTMColors.textTertiary)
                                .font(.system(size: 14))
                        }
                    }
                    
                    Rectangle()
                        .fill(KTMColors.surfaceHighlight)
                        .frame(width: 1, height: 20)
                    
                    // Pin Map Toggle Button
                    Button(action: {
                        KTMHaptics.medium()
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                            viewModel.isPickingDestinationOnMap.toggle()
                        }
                    }) {
                        Image(systemName: viewModel.isPickingDestinationOnMap ? "mappin.and.ellipse.circle.fill" : "mappin.and.ellipse")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundColor(viewModel.isPickingDestinationOnMap ? KTMColors.orange : KTMColors.textSecondary)
                    }
                    
                    // Demo Simulation Button
                    if viewModel.navState == .idle && viewModel.selectedDestination == nil {
                        Button(action: {
                            KTMHaptics.medium()
                            viewModel.startSimulation()
                        }) {
                            Image(systemName: "play.fill")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundColor(KTMColors.orange)
                                .padding(6)
                                .background(KTMColors.orange.opacity(0.15))
                                .clipShape(Circle())
                        }
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(
                    LinearGradient(
                        colors: [KTMColors.darkGray.opacity(0.96), KTMColors.black.opacity(0.92)],
                        startPoint: .top, endPoint: .bottom
                    )
                )
                .clipShape(KTMCutCornerShape(cutSize: 8))
                .overlay(
                    KTMCutCornerShape(cutSize: 8)
                        .stroke(KTMColors.surfaceHighlight, lineWidth: 1)
                )
                .padding(.horizontal, 14)
                .padding(.top, 4)
                .shadow(color: Color.black.opacity(0.5), radius: 10, x: 0, y: 4)
                
                // Search Autocomplete Dropdown List
                if !viewModel.searchResults.isEmpty {
                    ScrollView {
                        VStack(spacing: 0) {
                            ForEach(viewModel.searchResults, id: \.self) { result in
                                Button(action: {
                                    KTMHaptics.medium()
                                    viewModel.selectSearchResult(result)
                                }) {
                                    HStack(spacing: 12) {
                                        ZStack {
                                            Circle()
                                                .fill(KTMColors.orange.opacity(0.15))
                                                .frame(width: 28, height: 28)
                                            Image(systemName: "mappin.circle.fill")
                                                .foregroundColor(KTMColors.orange)
                                                .font(.system(size: 14))
                                        }
                                        
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(result.title)
                                                .font(KTMFonts.bodyBold(size: 13))
                                                .foregroundColor(KTMColors.textPrimary)
                                            Text(result.subtitle)
                                                .font(KTMFonts.labelSmall(size: 10))
                                                .foregroundColor(KTMColors.textSecondary)
                                                .lineLimit(1)
                                        }
                                        Spacer()
                                    }
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 10)
                                    .contentShape(Rectangle())
                                }
                                Divider().background(KTMColors.surfaceHighlight.opacity(0.3))
                            }
                        }
                    }
                    .frame(maxHeight: 180)
                    .background(KTMColors.black.opacity(0.95))
                    .clipShape(KTMCutCornerShape(cutSize: 10))
                    .overlay(
                        KTMCutCornerShape(cutSize: 10)
                            .stroke(KTMColors.orange.opacity(0.6), lineWidth: 1)
                    )
                    .padding(.horizontal, 16)
                    .shadow(color: Color.black.opacity(0.5), radius: 8, x: 0, y: 4)
                }
                
                // Pin Placement Banner Notice
                if viewModel.isPickingDestinationOnMap {
                    HStack(spacing: 8) {
                        Image(systemName: "hand.tap.fill")
                            .foregroundColor(KTMColors.black)
                            .font(.system(size: 12, weight: .bold))
                        Text("TAP ANYWHERE ON MAP TO SET DESTINATION PIN")
                            .font(KTMFonts.labelSmall(size: 10))
                            .foregroundColor(KTMColors.black)
                            .bold()
                            .tracking(0.5)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 7)
                    .background(KTMColors.orange)
                    .clipShape(Capsule())
                    .shadow(color: KTMColors.orange.opacity(0.4), radius: 8, x: 0, y: 4)
                }
                
                // Active Turn Instruction Card (Top Floating Banner)
                if viewModel.navState != .idle, let update = viewModel.currentUpdate {
                    HStack(spacing: 14) {
                        ZStack {
                            KTMCutCornerShape(cutSize: 8)
                                .fill(KTMColors.orange)
                                .frame(width: 46, height: 46)
                            
                            Image(systemName: update.turnIcon.sfSymbolName)
                                .font(.system(size: 22, weight: .black))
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
                    .padding(12)
                    .background(KTMColors.black.opacity(0.92))
                    .clipShape(KTMCutCornerShape(cutSize: 10))
                    .overlay(
                        KTMCutCornerShape(cutSize: 10)
                            .stroke(KTMColors.orange, lineWidth: 1.5)
                    )
                    .padding(.horizontal, 16)
                    .shadow(color: Color.black.opacity(0.5), radius: 10, x: 0, y: 4)
                }
            }
            
            // ─── 3. Right Side Floating Map Feature Controls ──────────────
            HStack {
                Spacer()
                
                VStack(spacing: 10) {
                    // Recenter User Location Button
                    MapControlButton(icon: "location.fill", isActive: false) {
                        KTMHaptics.light()
                        recenterTrigger += 1
                    }
                    
                    // Satellite / Hybrid Map Style Toggle
                    MapControlButton(icon: isSatellite ? "globe.americas.fill" : "map.fill", isActive: isSatellite) {
                        KTMHaptics.light()
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                            isSatellite.toggle()
                        }
                    }
                    
                    // Live Traffic Layer Toggle
                    MapControlButton(icon: "road.lanes", isActive: showsTraffic) {
                        KTMHaptics.light()
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                            showsTraffic.toggle()
                        }
                    }
                }
                .padding(.trailing, 16)
                .padding(.top, 64)
            }
            
            // ─── 4. Bottom Floating Action & Navigation Cards ────────────
            VStack {
                Spacer()
                
                // A) Destination Preview Action Card (When Destination Pinned & Idle)
                if viewModel.navState == .idle, let destTitle = viewModel.selectedDestinationTitle {
                    VStack(alignment: .leading, spacing: 14) {
                        HStack(alignment: .top, spacing: 12) {
                            ZStack {
                                Circle()
                                    .fill(KTMColors.orange.opacity(0.18))
                                    .frame(width: 42, height: 42)
                                Image(systemName: "mappin.and.ellipse")
                                    .foregroundColor(KTMColors.orange)
                                    .font(.system(size: 18, weight: .bold))
                            }
                            
                            VStack(alignment: .leading, spacing: 4) {
                                Text("MOTORCYCLE ROUTE PINNED")
                                    .font(KTMFonts.labelSmall(size: 10))
                                    .foregroundColor(KTMColors.orange)
                                    .tracking(1.0)
                                    .bold()
                                
                                Text(destTitle)
                                    .font(KTMFonts.titleLarge(size: 18))
                                    .foregroundColor(KTMColors.textPrimary)
                                    .lineLimit(1)
                                
                                Text("Ready to stream bike turn directions to KTM TFT display.")
                                    .font(KTMFonts.bodyRegular(size: 12))
                                    .foregroundColor(KTMColors.textSecondary)
                            }
                            
                            Spacer()
                            
                            Button(action: {
                                KTMHaptics.light()
                                viewModel.stopNavigation()
                            }) {
                                Image(systemName: "xmark.circle.fill")
                                    .font(.system(size: 22))
                                    .foregroundColor(KTMColors.textTertiary)
                            }
                        }
                        
                        // Primary CTA: Start Motorcycle Navigation Button
                        KTMButton(text: "START MOTORCYCLE RIDE", icon: "location.fill") {
                            KTMHaptics.medium()
                            viewModel.startSelectedDestinationNavigation()
                        }
                    }
                    .padding(16)
                    .background(KTMColors.black.opacity(0.94))
                    .clipShape(KTMCutCornerShape(cutSize: 14, topLeading: true, topTrailing: true, bottomLeading: false, bottomTrailing: false))
                    .overlay(
                        KTMCutCornerShape(cutSize: 14, topLeading: true, topTrailing: true, bottomLeading: false, bottomTrailing: false)
                            .stroke(KTMColors.orange, lineWidth: 1.5)
                    )
                    .padding(.horizontal, 14)
                    .padding(.bottom, 16)
                    .shadow(color: Color.black.opacity(0.6), radius: 12, x: 0, y: 6)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }
                
                // B) Active Navigation Bottom Trip Sheet
                if viewModel.navState != .idle, let update = viewModel.currentUpdate {
                    VStack(spacing: 14) {
                        HStack(spacing: 12) {
                            NavStatItem(iconName: "clock.fill", label: "ETA", value: "\(update.etaMinutes) MIN")
                            
                            Spacer()
                            Divider().background(KTMColors.surfaceHighlight).frame(height: 26)
                            Spacer()
                            
                            let remainingStr = formatDistance(meters: update.remainingDistanceMeters)
                            NavStatItem(iconName: "arrow.triangle.turn.up.right.diamond.fill", label: "REMAINING", value: remainingStr)
                            
                            Spacer()
                            Divider().background(KTMColors.surfaceHighlight).frame(height: 26)
                            Spacer()
                            
                            NavStatItem(iconName: "map.fill", label: "MODE", value: "BIKE ROUTE")
                        }
                        
                        KTMButton(text: "STOP NAVIGATION", icon: "stop.fill") {
                            KTMHaptics.medium()
                            viewModel.stopNavigation()
                        }
                    }
                    .padding(16)
                    .background(KTMColors.black.opacity(0.92))
                    .clipShape(KTMCutCornerShape(cutSize: 12, topLeading: true, topTrailing: true, bottomLeading: false, bottomTrailing: false))
                    .overlay(
                        KTMCutCornerShape(cutSize: 12, topLeading: true, topTrailing: true, bottomLeading: false, bottomTrailing: false)
                            .stroke(KTMColors.orange.opacity(0.8), lineWidth: 1.5)
                    )
                    .padding(.horizontal, 14)
                    .padding(.bottom, 16)
                }
            }
            
            // ─── 5. Destination Arrival Popup Dialog ──────────────────────
            if viewModel.showArrivalDialog {
                ZStack {
                    Color.black.opacity(0.85)
                        .edgesIgnoringSafeArea(.all)
                    
                    VStack(spacing: 18) {
                        ZStack {
                            Circle()
                                .fill(KTMColors.success.opacity(0.15))
                                .frame(width: 68, height: 68)
                            
                            Image(systemName: "flag.checkered.circle.fill")
                                .foregroundColor(KTMColors.success)
                                .font(.system(size: 40))
                        }
                        
                        Text("DESTINATION REACHED!")
                            .font(.system(size: 22, weight: .black)).italic()
                            .foregroundColor(KTMColors.success)
                            .tracking(1.5)
                        
                        Text("You have arrived safely at your destination: \(viewModel.selectedDestinationTitle ?? "Pinned Location").")
                            .font(KTMFonts.bodyRegular(size: 14))
                            .foregroundColor(KTMColors.textSecondary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 12)
                            .lineSpacing(4)
                        
                        KTMButton(text: "DISMISS & STOP", icon: "checkmark.circle.fill") {
                            KTMHaptics.medium()
                            viewModel.dismissArrivalDialog()
                        }
                        .padding(.top, 6)
                    }
                    .padding(.all, 24)
                    .background(KTMColors.darkGray)
                    .clipShape(KTMCutCornerShape(cutSize: 16))
                    .overlay(
                        KTMCutCornerShape(cutSize: 16)
                            .stroke(KTMColors.success, lineWidth: 2)
                    )
                    .padding(.horizontal, 24)
                }
                .transition(.asymmetric(insertion: .scale(scale: 0.95).combined(with: .opacity), removal: .opacity))
            }
        }
    }
    
    // Helper subcomponents
    @ViewBuilder
    private func MapControlButton(icon: String, isActive: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .bold))
                .foregroundColor(isActive ? KTMColors.black : KTMColors.orange)
                .frame(width: 40, height: 40)
                .background(isActive ? KTMColors.orange : KTMColors.black.opacity(0.85))
                .clipShape(KTMCutCornerShape(cutSize: 6))
                .overlay(
                    KTMCutCornerShape(cutSize: 6)
                        .stroke(KTMColors.orange, lineWidth: isActive ? 1.5 : 0.5)
                )
                .shadow(color: Color.black.opacity(0.4), radius: 6, x: 0, y: 3)
        }
    }
    
    @ViewBuilder
    private func NavStatItem(iconName: String, label: String, value: String) -> some View {
        VStack(spacing: 3) {
            Image(systemName: iconName)
                .foregroundColor(KTMColors.orange)
                .font(.system(size: 13, weight: .bold))
            
            Text(value)
                .font(KTMFonts.titleLarge(size: 15))
                .foregroundColor(KTMColors.textPrimary)
                .bold()
            
            Text(label)
                .font(KTMFonts.labelSmall(size: 8))
                .foregroundColor(KTMColors.textTertiary)
                .tracking(0.5)
        }
        .frame(maxWidth: .infinity)
    }
    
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
        default: return "BIKE ROUTE"
        }
    }
}
