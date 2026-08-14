import SwiftUI
import MapKit

struct NavigationTabView: View {
    @StateObject private var viewModel = NavigationViewModel()
    @AppStorage("use_metric") private var useMetric = true
    @AppStorage("preferred_nav_provider") private var preferredProvider = "AUTO_DETECT"
    @AppStorage("voice_guidance_enabled") private var isVoiceEnabled = true
    @AppStorage("map_appearance_dark") private var isMapDark = true
    @AppStorage("enable_nav_simulator") private var isSimulatorEnabled = false
    
    @ObservedObject private var parkedManager = ParkedLocationManager.shared
    
    @State private var isSatellite = false
    @State private var recenterTrigger = 0
    @State private var focusParkedTrigger = 0
    @FocusState private var isSearchFocused: Bool
    
    var body: some View {
        ZStack(alignment: .top) {
            // ─── 1. Fullscreen Map Layer ─────────────────────────────────
            MapKitMapView(
                destinationCoordinate: viewModel.selectedDestination,
                destinationTitle: viewModel.selectedDestinationTitle,
                routePolylineCoordinates: viewModel.remainingRouteCoordinates,
                isPickingDestination: viewModel.isPickingDestinationOnMap,
                isSatellite: isSatellite,
                showsTraffic: true,
                recenterTrigger: recenterTrigger,
                isMapDark: isMapDark,
                focusParkedTrigger: focusParkedTrigger,
                parkedLocation: parkedManager.parkedLocation,
                onSelectCoordinate: { coord in
                    KTMHaptics.medium()
                    dismissKeyboard()
                    viewModel.isPickingDestinationOnMap = false
                    viewModel.selectMapCoordinate(coord, title: "Selected Location")
                }
            )
            .edgesIgnoringSafeArea(.all)
            .onTapGesture {
                dismissKeyboard()
            }
            
            // ─── 2. Top Floating Navigation Header ───────────────────────
            VStack(spacing: 8) {
                if viewModel.navState != .idle {
                    if isSimulatorEnabled {
                        SimulatorControlHudView()
                            .padding(.horizontal, 14)
                            .padding(.top, 4)
                    }
                    
                    if let update = viewModel.currentUpdate {
                        // Active Navigation Turn HUD (Corner Cut)
                        ActiveNavigationHudBanner(update: update) {
                            KTMHaptics.medium()
                            viewModel.stopNavigation()
                        }
                        .padding(.horizontal, 14)
                        .padding(.top, 4)
                        .transition(.move(edge: .top).combined(with: .opacity))
                    } else {
                        // Calculating Route Progress Banner
                        HStack(spacing: 12) {
                            ProgressView()
                                .progressViewStyle(CircularProgressViewStyle(tint: KTMColors.orange))
                            VStack(alignment: .leading, spacing: 2) {
                                Text("CALCULATING MOTORCYCLE ROUTE...")
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundColor(KTMColors.orange)
                                    .tracking(0.8)
                                Text(viewModel.selectedDestinationTitle ?? "Target Destination")
                                    .font(.system(size: 12, weight: .regular))
                                    .foregroundColor(.white)
                                    .lineLimit(1)
                            }
                            Spacer()
                            Button(action: {
                                KTMHaptics.medium()
                                viewModel.stopNavigation()
                            }) {
                                Image(systemName: "xmark.circle.fill")
                                    .font(.system(size: 20))
                                    .foregroundColor(Color.white.opacity(0.4))
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                        .background(
                            KTMCutCornerShape(cutSize: 10)
                                .fill(Color(red: 0.08, green: 0.09, blue: 0.11).opacity(0.94))
                        )
                        .padding(.horizontal, 14)
                        .padding(.top, 4)
                    }
                } else {
                    // Floating Search Capsule (Corner Cut)
                    VStack(spacing: 0) {
                        HStack(spacing: 12) {
                            Image(systemName: "magnifyingglass")
                                .foregroundColor(KTMColors.orange)
                                .font(.system(size: 16, weight: .semibold))
                            
                            TextField("Search destination or drop pin...", text: Binding(
                                get: { viewModel.searchQuery },
                                set: { viewModel.updateSearchQuery($0) }
                            ))
                            .foregroundColor(.white)
                            .font(.system(size: 14, weight: .regular))
                            .autocapitalization(.none)
                            .disableAutocorrection(true)
                            .focused($isSearchFocused)
                            .onSubmit {
                                dismissKeyboard()
                                viewModel.handleSearchSubmit()
                            }
                            
                            if !viewModel.searchQuery.isEmpty {
                                Button(action: {
                                    KTMHaptics.light()
                                    viewModel.updateSearchQuery("")
                                }) {
                                    Image(systemName: "xmark.circle.fill")
                                        .foregroundColor(Color.white.opacity(0.4))
                                        .font(.system(size: 16))
                                }
                            }
                            
                            Divider()
                                .background(Color.white.opacity(0.15))
                                .frame(height: 20)
                            
                            // Paste Link/Address Button
                            Button(action: {
                                KTMHaptics.medium()
                                dismissKeyboard()
                                viewModel.pasteFromClipboard()
                            }) {
                                ZStack {
                                    KTMCutCornerShape(cutSize: 6, topLeading: false, topTrailing: true, bottomLeading: true, bottomTrailing: false)
                                        .fill(KTMColors.orange.opacity(0.18))
                                        .frame(width: 32, height: 32)
                                    
                                    Image(systemName: "doc.on.clipboard")
                                        .font(.system(size: 14, weight: .bold))
                                        .foregroundColor(KTMColors.orange)
                                }
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                        .background(
                            KTMCutCornerShape(cutSize: 10)
                                .fill(Color(red: 0.08, green: 0.09, blue: 0.11).opacity(0.94))
                        )
                        .overlay(
                            KTMCutCornerShape(cutSize: 10)
                                .stroke(Color.white.opacity(0.12), lineWidth: 1)
                        )
                        .shadow(color: Color.black.opacity(0.4), radius: 12, x: 0, y: 6)
                        .padding(.horizontal, 14)
                        .padding(.top, 4)
                        
                        // Search Suggestions Dropdown (Corner Cut)
                        if !viewModel.searchResults.isEmpty {
                            ScrollView {
                                VStack(spacing: 0) {
                                    ForEach(viewModel.searchResults, id: \.self) { result in
                                        Button(action: {
                                            KTMHaptics.medium()
                                            dismissKeyboard()
                                            viewModel.selectSearchResult(result)
                                        }) {
                                            HStack(spacing: 12) {
                                                Image(systemName: "mappin.circle.fill")
                                                    .foregroundColor(KTMColors.orange)
                                                    .font(.system(size: 18))
                                                
                                                VStack(alignment: .leading, spacing: 2) {
                                                    Text(result.title)
                                                        .font(.system(size: 14, weight: .medium))
                                                        .foregroundColor(.white)
                                                    Text(result.subtitle)
                                                        .font(.system(size: 11, weight: .regular))
                                                        .foregroundColor(Color.white.opacity(0.55))
                                                        .lineLimit(1)
                                                }
                                                Spacer()
                                            }
                                            .padding(.horizontal, 16)
                                            .padding(.vertical, 11)
                                            .contentShape(Rectangle())
                                        }
                                        Divider().background(Color.white.opacity(0.08))
                                    }
                                }
                            }
                            .frame(maxHeight: 220)
                            .background(
                                KTMCutCornerShape(cutSize: 10)
                                    .fill(Color(red: 0.09, green: 0.10, blue: 0.12).opacity(0.96))
                            )
                            .overlay(
                                KTMCutCornerShape(cutSize: 10)
                                    .stroke(Color.white.opacity(0.12), lineWidth: 1)
                            )
                            .padding(.horizontal, 14)
                            .padding(.top, 6)
                            .shadow(color: Color.black.opacity(0.5), radius: 12, x: 0, y: 8)
                        } else if isSearchFocused && !viewModel.searchHistory.isEmpty {
                            // Recent Search History Dropdown (max 3 items, single delete, clear all)
                            VStack(spacing: 0) {
                                HStack {
                                    Text("RECENT SEARCHES")
                                        .font(.system(size: 10, weight: .bold))
                                        .foregroundColor(KTMColors.orange)
                                        .tracking(0.8)
                                    Spacer()
                                    Button(action: {
                                        KTMHaptics.light()
                                        viewModel.clearAllSearchHistory()
                                    }) {
                                        Text("CLEAR ALL")
                                            .font(.system(size: 10, weight: .bold))
                                            .foregroundColor(Color.white.opacity(0.5))
                                            .tracking(0.5)
                                    }
                                }
                                .padding(.horizontal, 16)
                                .padding(.top, 12)
                                .padding(.bottom, 8)
                                
                                Divider().background(Color.white.opacity(0.12))
                                
                                ForEach(viewModel.searchHistory.prefix(3)) { item in
                                    HStack(spacing: 12) {
                                        Button(action: {
                                            KTMHaptics.medium()
                                            dismissKeyboard()
                                            viewModel.selectMapCoordinate(item.coordinate, title: item.title)
                                            viewModel.startSelectedDestinationNavigation()
                                        }) {
                                            HStack(spacing: 12) {
                                                Image(systemName: "clock.arrow.circlepath")
                                                    .foregroundColor(KTMColors.orange)
                                                    .font(.system(size: 16))
                                                
                                                VStack(alignment: .leading, spacing: 2) {
                                                    Text(item.title)
                                                        .font(.system(size: 13, weight: .semibold))
                                                        .foregroundColor(.white)
                                                        .lineLimit(1)
                                                    if !item.subtitle.isEmpty {
                                                        Text(item.subtitle)
                                                            .font(.system(size: 11, weight: .regular))
                                                            .foregroundColor(Color.white.opacity(0.5))
                                                            .lineLimit(1)
                                                    }
                                                }
                                                Spacer()
                                            }
                                            .contentShape(Rectangle())
                                        }
                                        
                                        Button(action: {
                                            KTMHaptics.light()
                                            viewModel.removeSearchHistoryItem(item)
                                        }) {
                                            Image(systemName: "xmark.circle.fill")
                                                .font(.system(size: 16))
                                                .foregroundColor(Color.white.opacity(0.35))
                                                .padding(6)
                                        }
                                    }
                                    .padding(.horizontal, 16)
                                    .padding(.vertical, 10)
                                    
                                    Divider().background(Color.white.opacity(0.06))
                                }
                            }
                            .background(
                                KTMCutCornerShape(cutSize: 10)
                                    .fill(Color(red: 0.09, green: 0.10, blue: 0.12).opacity(0.96))
                            )
                            .overlay(
                                KTMCutCornerShape(cutSize: 10)
                                    .stroke(Color.white.opacity(0.12), lineWidth: 1)
                            )
                            .padding(.horizontal, 14)
                            .padding(.top, 6)
                            .shadow(color: Color.black.opacity(0.5), radius: 12, x: 0, y: 8)
                        }
                    }
                }
            }
            .zIndex(10)
            
            // ─── 3. Right Floating Map Controls (Corner Cut) ─────────────
            HStack {
                Spacer()
                
                VStack(spacing: 12) {
                    // Parked Location Focus Button (ONLY if parked location exists)
                    if parkedManager.parkedLocation != nil {
                        PremiumMapButton(icon: "motorcycle", isActive: false) {
                            KTMHaptics.medium()
                            focusParkedTrigger += 1
                        }
                    }
                    
                    // Voice Guidance Mute / Unmute Button
                    PremiumMapButton(icon: isVoiceEnabled ? "speaker.wave.2.fill" : "speaker.slash.fill", isActive: !isVoiceEnabled) {
                        KTMHaptics.light()
                        isVoiceEnabled.toggle()
                        if !isVoiceEnabled {
                            VoiceGuidanceManager.shared.stop()
                        }
                    }
                    
                    // Map Dark / Light Mode Toggle Button
                    PremiumMapButton(icon: isMapDark ? "moon.fill" : "sun.max.fill", isActive: isMapDark) {
                        KTMHaptics.light()
                        isMapDark.toggle()
                    }
                    
                    // Drop Pin / Pick Destination on Map Button
                    PremiumMapButton(icon: "mappin.and.ellipse", isActive: viewModel.isPickingDestinationOnMap) {
                        KTMHaptics.medium()
                        withAnimation(.spring(response: 0.35, dampingFraction: 0.75)) {
                            viewModel.isPickingDestinationOnMap.toggle()
                        }
                    }
                    
                    // Recenter to Current Location
                    PremiumMapButton(icon: "location.fill", isActive: false) {
                        KTMHaptics.light()
                        recenterTrigger += 1
                    }
                    
                    // Map Style (Satellite / Street)
                    PremiumMapButton(icon: isSatellite ? "globe.americas.fill" : "map.fill", isActive: isSatellite) {
                        KTMHaptics.light()
                        withAnimation(.spring(response: 0.35, dampingFraction: 0.75)) {
                            isSatellite.toggle()
                        }
                    }
                }
                .padding(.trailing, 16)
                .padding(.top, viewModel.navState != .idle ? 120 : 72)
                .opacity((isSearchFocused || !viewModel.searchResults.isEmpty) ? 0 : 1)
            }
            
            // ─── 4. Bottom Floating Action Sheets ─────────────────────────
            VStack {
                Spacer()
                
                // Pin Placement Guide Banner
                if viewModel.isPickingDestinationOnMap {
                    HStack(spacing: 8) {
                        Image(systemName: "hand.tap.fill")
                            .foregroundColor(.black)
                            .font(.system(size: 13, weight: .bold))
                        Text("TAP MAP TO PLACE DESTINATION PIN")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(.black)
                            .tracking(0.5)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 9)
                    .background(KTMColors.orange)
                    .clipShape(KTMCutCornerShape(cutSize: 8))
                    .padding(.bottom, 125)
                    .shadow(color: Color.black.opacity(0.4), radius: 8, x: 0, y: 4)
                }
                
                // A) Destination Selected Bottom Card (Corner Cut)
                if viewModel.navState == .idle, let destTitle = viewModel.selectedDestinationTitle {
                    VStack(spacing: 16) {
                        HStack(alignment: .center, spacing: 14) {
                            ZStack {
                                KTMCutCornerShape(cutSize: 6, topLeading: false, topTrailing: true, bottomLeading: true, bottomTrailing: false)
                                    .fill(KTMColors.orange.opacity(0.18))
                                    .frame(width: 44, height: 44)
                                Image(systemName: "flag.fill")
                                    .foregroundColor(KTMColors.orange)
                                    .font(.system(size: 18, weight: .bold))
                            }
                            
                            VStack(alignment: .leading, spacing: 3) {
                                HStack(spacing: 4) {
                                    Image(systemName: "location.fill")
                                        .font(.system(size: 9))
                                        .foregroundColor(KTMColors.orange)
                                    Text("ROUTE FROM CURRENT LOCATION")
                                        .font(.system(size: 10, weight: .bold))
                                        .foregroundColor(KTMColors.orange)
                                        .tracking(0.8)
                                }
                                
                                Text(destTitle)
                                    .font(.system(size: 17, weight: .semibold))
                                    .foregroundColor(.white)
                                    .lineLimit(1)
                                
                                Text("Calculates motorcycle directions from your live GPS position")
                                    .font(.system(size: 11, weight: .regular))
                                    .foregroundColor(Color.white.opacity(0.6))
                            }
                            
                            Spacer()
                            
                            Button(action: {
                                KTMHaptics.light()
                                viewModel.stopNavigation()
                            }) {
                                Image(systemName: "xmark.circle.fill")
                                    .font(.system(size: 24))
                                    .foregroundColor(Color.white.opacity(0.35))
                            }
                        }
                        
                        // Start Navigation Button (Corner Cut)
                        Button(action: {
                            KTMHaptics.medium()
                            dismissKeyboard()
                            viewModel.startSelectedDestinationNavigation()
                        }) {
                            HStack(spacing: 8) {
                                Image(systemName: "location.fill")
                                    .font(.system(size: 15, weight: .bold))
                                Text("START NAVIGATION")
                                    .font(.system(size: 14, weight: .bold))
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
                    }
                    .padding(18)
                    .background(
                        KTMCutCornerShape(cutSize: 14, topLeading: true, topTrailing: true, bottomLeading: false, bottomTrailing: false)
                            .fill(Color(red: 0.08, green: 0.09, blue: 0.11).opacity(0.96))
                    )
                    .overlay(
                        KTMCutCornerShape(cutSize: 14, topLeading: true, topTrailing: true, bottomLeading: false, bottomTrailing: false)
                            .stroke(KTMColors.orange, lineWidth: 1.5)
                    )
                    .padding(.horizontal, 14)
                    .padding(.bottom, 130)
                    .shadow(color: Color.black.opacity(0.6), radius: 16, x: 0, y: 8)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }
                
                // B) Active Navigation Status Card (Corner Cut)
                if viewModel.navState != .idle, let update = viewModel.currentUpdate {
                    VStack(spacing: 14) {
                        HStack(spacing: 16) {
                            StatBox(label: "ETA", value: "\(update.etaMinutes) MIN", icon: "clock.fill")
                            
                            Divider().background(Color.white.opacity(0.12)).frame(height: 28)
                            
                            StatBox(label: "DISTANCE", value: formatDistance(meters: update.remainingDistanceMeters), icon: "arrow.triangle.turn.up.right.diamond.fill")
                            
                            Divider().background(Color.white.opacity(0.12)).frame(height: 28)
                            
                            StatBox(label: "KTM TFT", value: "CONNECTED", icon: "dot.radiowaves.left.and.right")
                        }
                        
                        // End Navigation Button (Corner Cut)
                        Button(action: {
                            KTMHaptics.medium()
                            viewModel.stopNavigation()
                        }) {
                            HStack(spacing: 6) {
                                Image(systemName: "stop.fill")
                                    .font(.system(size: 13, weight: .bold))
                                Text("END NAVIGATION")
                                    .font(.system(size: 13, weight: .bold))
                            }
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 13)
                            .background(Color.red.opacity(0.25))
                            .clipShape(KTMCutCornerShape(cutSize: 8))
                            .overlay(
                                KTMCutCornerShape(cutSize: 8)
                                    .stroke(Color.red.opacity(0.6), lineWidth: 1)
                            )
                        }
                    }
                    .padding(16)
                    .background(
                        KTMCutCornerShape(cutSize: 14, topLeading: true, topTrailing: true, bottomLeading: false, bottomTrailing: false)
                            .fill(Color(red: 0.08, green: 0.09, blue: 0.11).opacity(0.96))
                    )
                    .overlay(
                        KTMCutCornerShape(cutSize: 14, topLeading: true, topTrailing: true, bottomLeading: false, bottomTrailing: false)
                            .stroke(KTMColors.orange.opacity(0.8), lineWidth: 1.5)
                    )
                    .padding(.horizontal, 14)
                    .padding(.bottom, 130)
                    .shadow(color: Color.black.opacity(0.6), radius: 14, x: 0, y: 6)
                }
            }
            
            // ─── 5. Arrival Dialog (Corner Cut) ───────────────────────────
            if viewModel.showArrivalDialog {
                ZStack {
                    Color.black.opacity(0.75).edgesIgnoringSafeArea(.all)
                    
                    VStack(spacing: 16) {
                        ZStack {
                            Circle()
                                .fill(KTMColors.success.opacity(0.18))
                                .frame(width: 64, height: 64)
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundColor(KTMColors.success)
                                .font(.system(size: 36))
                        }
                        
                        VStack(spacing: 4) {
                            Text("DESTINATION REACHED")
                                .font(.system(size: 18, weight: .bold))
                                .foregroundColor(.white)
                                .tracking(1.0)
                            Text("You have arrived at your destination.")
                                .font(.system(size: 13, weight: .regular))
                                .foregroundColor(Color.white.opacity(0.7))
                        }
                        
                        Button(action: {
                            KTMHaptics.success()
                            viewModel.dismissArrivalDialog()
                        }) {
                            Text("DISMISS")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundColor(.black)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                                .background(KTMColors.orange)
                                .clipShape(KTMCutCornerShape(cutSize: 8))
                        }
                    }
                    .padding(24)
                    .background(
                        KTMCutCornerShape(cutSize: 16)
                            .fill(Color(red: 0.12, green: 0.13, blue: 0.16))
                    )
                    .overlay(
                        KTMCutCornerShape(cutSize: 16)
                            .stroke(KTMColors.success.opacity(0.6), lineWidth: 1.5)
                    )
                    .padding(.horizontal, 32)
                }
                .transition(.opacity)
            }
        }
    }
    
    private func dismissKeyboard() {
        isSearchFocused = false
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }
    
    private func formatDistance(meters: Int) -> String {
        UnitFormatter.formatDistance(meters: meters).uppercased()
    }
}

// ─── Active Turn Navigation HUD Banner (KTM Signature Cut Corner) ────

struct ActiveNavigationHudBanner: View {
    let update: NavigationUpdate
    let onStop: () -> Void
    
    var body: some View {
        HStack(spacing: 14) {
            ZStack {
                KTMCutCornerShape(cutSize: 8, topLeading: false, topTrailing: true, bottomLeading: true, bottomTrailing: false)
                    .fill(KTMColors.orange)
                    .frame(width: 48, height: 48)
                
                Image(systemName: update.turnIcon.sfSymbolName)
                    .font(.system(size: 24, weight: .bold))
                    .foregroundColor(.black)
            }
            
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(UnitFormatter.formatDistance(meters: update.distanceToTurnMeters))
                        .font(.system(size: 19, weight: .bold))
                        .foregroundColor(KTMColors.orange)
                    
                    Text("•")
                        .foregroundColor(Color.white.opacity(0.3))
                    
                    Text("NEXT MANEUVER")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundColor(Color.white.opacity(0.5))
                }
                
                Text(update.turnInstruction)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(.white)
                    .lineLimit(1)
            }
            
            Spacer()
            
            Button(action: onStop) {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 22))
                    .foregroundColor(Color.white.opacity(0.4))
            }
        }
        .padding(12)
        .background(
            KTMCutCornerShape(cutSize: 12, topLeading: false, topTrailing: true, bottomLeading: true, bottomTrailing: false)
                .fill(Color(red: 0.08, green: 0.09, blue: 0.11).opacity(0.96))
        )
        .overlay(
            KTMCutCornerShape(cutSize: 12, topLeading: false, topTrailing: true, bottomLeading: true, bottomTrailing: false)
                .stroke(KTMColors.orange.opacity(0.85), lineWidth: 1.2)
        )
        .shadow(color: Color.black.opacity(0.5), radius: 10, x: 0, y: 4)
    }
}

// ─── Premium Cut-Corner Map Action Button ────────────────────────────

struct PremiumMapButton: View {
    let icon: String
    let isActive: Bool
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            ZStack {
                KTMCutCornerShape(cutSize: 6, topLeading: false, topTrailing: true, bottomLeading: true, bottomTrailing: false)
                    .fill(Color(red: 0.10, green: 0.11, blue: 0.13).opacity(0.94))
                    .frame(width: 44, height: 44)
                
                KTMCutCornerShape(cutSize: 6, topLeading: false, topTrailing: true, bottomLeading: true, bottomTrailing: false)
                    .stroke(isActive ? KTMColors.orange : Color.white.opacity(0.15), lineWidth: 1.2)
                    .frame(width: 44, height: 44)
                
                Image(systemName: icon)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundColor(isActive ? KTMColors.orange : .white)
            }
            .shadow(color: Color.black.opacity(0.35), radius: 6, x: 0, y: 3)
        }
    }
}

// ─── Clean Nav Stat Box ──────────────────────────────────────────────

struct StatBox: View {
    let label: String
    let value: String
    let icon: String
    
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 9, weight: .bold))
                    .foregroundColor(KTMColors.orange)
                Text(label)
                    .font(.system(size: 9, weight: .bold))
                    .foregroundColor(Color.white.opacity(0.5))
            }
            
            Text(value)
                .font(.system(size: 13, weight: .bold))
                .foregroundColor(.white)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
