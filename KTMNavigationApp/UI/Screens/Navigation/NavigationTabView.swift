import SwiftUI
import MapKit

struct NavigationTabView: View {
    @StateObject private var viewModel = NavigationViewModel()
    @ObservedObject private var squadManager = SquadManager.shared
    @ObservedObject private var langManager = LanguageManager.shared
    @StateObject private var squadViewModel = SquadViewModel()
    
    @AppStorage("use_metric") private var useMetric = true
    @AppStorage("preferred_nav_provider") private var preferredProvider = "AUTO_DETECT"
    @AppStorage("voice_guidance_enabled") private var isVoiceEnabled = true
    @AppStorage("map_appearance_dark") private var isMapDark = true
    
    @ObservedObject private var parkedManager = ParkedLocationManager.shared
    @ObservedObject private var sensorProvider = DeviceSensorProvider.shared
    
    @AppStorage("nav_shows_traffic") private var showsTraffic = true
    
    @State private var recenterTrigger = 0
    @State private var focusParkedTrigger = 0
    @State private var showSquadSheet = false
    @State private var focusMemberTrigger = 0
    @State private var focusedMemberCoordinate: CLLocationCoordinate2D? = nil
    @State private var fitAllSquadTrigger = 0
    @State private var dismissedDestination: String? = nil
    @State private var mapCenterCoordinate = CLLocationCoordinate2D(latitude: 18.5204, longitude: 73.8567) // Default Pune
    
    @FocusState private var isOriginFocused: Bool
    @FocusState private var isDestFocused: Bool
    @FocusState private var focusedWaypointId: UUID?
    
    var body: some View {
        ZStack(alignment: .top) {
            // ─── 1. Fullscreen Map Layer ─────────────────────────────────
            MapKitMapView(
                originCoordinate: viewModel.selectedOrigin,
                originTitle: viewModel.selectedOriginTitle,
                waypoints: viewModel.waypoints,
                destinationCoordinate: viewModel.selectedDestination,
                destinationTitle: viewModel.selectedDestinationTitle,
                routePolylineCoordinates: viewModel.remainingRouteCoordinates,
                allRoutes: viewModel.navState == .idle ? viewModel.availableRoutes : [],
                selectedRouteIndex: viewModel.selectedRouteIndex,
                onSelectRoute: { idx in
                    viewModel.selectRoute(at: idx)
                },
                onSelectCoordinate: { coord in
                    dismissKeyboard()
                    viewModel.selectDestinationCoordinate(coord, title: KTMString("nav_pinned_dest"))
                    Task {
                        let geocoder = CLGeocoder()
                        let loc = CLLocation(latitude: coord.latitude, longitude: coord.longitude)
                        if let placemarks = try? await geocoder.reverseGeocodeLocation(loc),
                           let pm = placemarks.first {
                            let name = pm.name ?? pm.thoroughfare ?? pm.locality ?? KTMString("nav_pinned_dest")
                            await MainActor.run {
                                viewModel.selectedDestinationTitle = name
                                viewModel.destSearchText = name
                            }
                        }
                    }
                },
                currentHeading: sensorProvider.heading,
                isPickingDestination: viewModel.isPickingDestinationOnMap,
                isPickingOrigin: viewModel.isPickingOriginOnMap,
                isSatellite: false,
                showsTraffic: showsTraffic,
                recenterTrigger: recenterTrigger,
                isMapDark: isMapDark,
                focusParkedTrigger: focusParkedTrigger,
                parkedLocation: parkedManager.parkedLocation,
                squadMembers: squadManager.squadMembers,
                focusMemberTrigger: focusMemberTrigger,
                focusedMemberCoordinate: focusedMemberCoordinate,
                fitAllSquadTrigger: fitAllSquadTrigger,
                mapCenterCoordinate: $mapCenterCoordinate
            )
            .edgesIgnoringSafeArea(.all)
            
            // ─── 2. Android-Style Center Fixed Pin Crosshair HUD ─────────
            if viewModel.isPickingOriginOnMap || viewModel.isPickingDestinationOnMap {
                CenterFixedPinCrosshairView(
                    isOrigin: viewModel.isPickingOriginOnMap,
                    onConfirm: {
                        confirmPinPlacement()
                    }
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                .edgesIgnoringSafeArea(.all)
                .transition(.opacity)
            }
            
            // ─── 3. Top Floating Navigation & Route Header ───────────────
            VStack(spacing: 8) {
                if let errorMsg = viewModel.routingErrorMessage {
                    HStack(spacing: 10) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(KTMColors.orange)
                        Text(errorMsg)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(.white)
                            .lineLimit(2)
                        Spacer()
                        Button(action: {
                            KTMHaptics.light()
                            viewModel.routingErrorMessage = nil
                        }) {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 16))
                                .foregroundColor(Color.white.opacity(0.4))
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(
                        KTMCutCornerShape(cutSize: 8)
                            .fill(Color(red: 0.16, green: 0.08, blue: 0.08).opacity(0.96))
                    )
                    .overlay(
                        KTMCutCornerShape(cutSize: 8)
                            .stroke(KTMColors.orange.opacity(0.6), lineWidth: 1)
                    )
                    .padding(.horizontal, 16)
                    .padding(.top, 4)
                    .transition(.move(edge: .top).combined(with: .opacity))
                }
                
                if viewModel.navState != .idle {
                    if let update = viewModel.currentUpdate {
                        // Active Navigation Turn HUD (2-Cut Corner)
                        ActiveNavigationHudBanner(update: update) {
                            KTMHaptics.medium()
                            viewModel.stopNavigation()
                        }
                        .padding(.horizontal, 16)
                        .padding(.top, 8)
                        .transition(.move(edge: .top).combined(with: .opacity))
                    } else {
                        // Calculating Route Progress Banner
                        HStack(spacing: 12) {
                            ProgressView()
                                .progressViewStyle(CircularProgressViewStyle(tint: KTMColors.orange))
                            VStack(alignment: .leading, spacing: 2) {
                                Text(KTMString("nav_calc_route"))
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundColor(KTMColors.orange)
                                    .tracking(0.8)
                                Text(viewModel.selectedDestinationTitle ?? KTMString("nav_target_dest"))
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
                        .overlay(
                            KTMCutCornerShape(cutSize: 10)
                                .stroke(Color.white.opacity(0.12), lineWidth: 1)
                        )
                        .padding(.horizontal, 16)
                        .padding(.top, 8)
                    }
                } else if !viewModel.isPickingDestinationOnMap && !viewModel.isPickingOriginOnMap {
                    Group {
                        // ─── Dual Origin-Destination Route Planner (Uber-style 2-Cut) ──
                        DualRoutePlannerHeader(
                            viewModel: viewModel,
                            isOriginFocused: $isOriginFocused,
                            isDestFocused: $isDestFocused,
                            focusedWaypointId: $focusedWaypointId,
                            onPaste: {
                                KTMHaptics.medium()
                                dismissKeyboard()
                                viewModel.pasteFromClipboard()
                            },
                            onPickStartOnMap: {
                                KTMHaptics.medium()
                                dismissKeyboard()
                                withAnimation(.spring(response: 0.35, dampingFraction: 0.75)) {
                                    viewModel.isPickingDestinationOnMap = false
                                    viewModel.isPickingOriginOnMap.toggle()
                                }
                            },
                            onPickDestOnMap: {
                                KTMHaptics.medium()
                                dismissKeyboard()
                                withAnimation(.spring(response: 0.35, dampingFraction: 0.75)) {
                                    viewModel.isPickingOriginOnMap = false
                                    viewModel.isPickingDestinationOnMap.toggle()
                                }
                            }
                        )
                        .padding(.top, 8)
                        .transition(.move(edge: .top).combined(with: .opacity))
                    
                    // Search Suggestions Dropdown (2-Cut Corner)
                    if !viewModel.searchResults.isEmpty {
                        ScrollView {
                            VStack(spacing: 0) {
                                ForEach(viewModel.searchResults, id: \.self) { result in
                                    SearchResultItemRow(
                                        result: result,
                                        isOrigin: viewModel.activeSearchTarget == .origin,
                                        onSelect: {
                                            KTMHaptics.medium()
                                            dismissKeyboard()
                                            viewModel.selectSearchResult(result)
                                        }
                                    )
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
                        .padding(.horizontal, 16)
                        .padding(.top, 2)
                        .shadow(color: Color.black.opacity(0.5), radius: 12, x: 0, y: 8)
                        .transition(.opacity.combined(with: .scale(scale: 0.98, anchor: .top)))
                    } else if (isOriginFocused || isDestFocused || focusedWaypointId != nil) && !viewModel.searchHistory.isEmpty {
                        // Recent Search History Dropdown (max 3 items)
                        VStack(spacing: 0) {
                            HStack {
                                Text(KTMString("nav_recent_searches"))
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundColor(KTMColors.orange)
                                    .tracking(0.8)
                                Spacer()
                                Button(action: {
                                    KTMHaptics.light()
                                    viewModel.clearAllSearchHistory()
                                }) {
                                    Text(KTMString("btn_clear"))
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
                                SearchHistoryItemRow(
                                    item: item,
                                    onSelect: {
                                        KTMHaptics.medium()
                                        dismissKeyboard()
                                        switch viewModel.activeSearchTarget {
                                        case .origin:
                                            viewModel.selectOriginCoordinate(item.coordinate, title: item.title)
                                        case .destination:
                                            viewModel.selectDestinationCoordinate(item.coordinate, title: item.title)
                                        case .waypoint(let id):
                                            viewModel.updateWaypoint(id: id, coordinate: item.coordinate, title: item.title)
                                        }
                                    },
                                    onRemove: {
                                        KTMHaptics.light()
                                        viewModel.removeSearchHistoryItem(item)
                                    }
                                )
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
                        .padding(.horizontal, 16)
                        .padding(.top, 2)
                        .shadow(color: Color.black.opacity(0.5), radius: 12, x: 0, y: 8)
                        .transition(.opacity.combined(with: .scale(scale: 0.98, anchor: .top)))
                    }
                    }
                    .animation(.spring(response: 0.24, dampingFraction: 0.8), value: viewModel.searchResults.isEmpty)
                    .animation(.spring(response: 0.24, dampingFraction: 0.8), value: isOriginFocused || isDestFocused || focusedWaypointId != nil)
                }
                
                // Live Squad Connected Floating Pill
                if squadManager.isInSquad, let squad = squadManager.currentSquad {
                    VStack(spacing: 4) {
                        HStack(spacing: 8) {
                            Button(action: {
                                KTMHaptics.medium()
                                showSquadSheet = true
                            }) {
                                HStack(spacing: 8) {
                                    PulsingBadge(color: KTMColors.success)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text("\(KTMString("nav_squad_code_pill")): \(squad.code)")
                                            .font(.system(size: 11, weight: .bold))
                                            .foregroundColor(KTMColors.orange)
                                            .tracking(0.8)
                                        
                                        let leader = squad.getLeader()
                                        let sweeper = squad.getSweeper()
                                        let distLeader = leader.flatMap { squadManager.distanceToMemberMeters($0) } ?? 0.0
                                        let distSweeper = sweeper.flatMap { squadManager.distanceToMemberMeters($0) } ?? 0.0
                                        
                                        let subInfo: String = {
                                            var text = "\(squadManager.squadMembers.count) \(KTMString("nav_riders_count"))"
                                            if let leader = leader, leader.id != squadManager.myUserId, distLeader > 10 {
                                                let lStr = distLeader >= 1000 ? String(format: "%.1fkm", distLeader / 1000.0) : "\(Int(distLeader))m"
                                                text += " · ★ \(lStr)"
                                            }
                                            if let sweeper = sweeper, sweeper.id != squadManager.myUserId, distSweeper > 10 {
                                                let sStr = distSweeper >= 1000 ? String(format: "%.1fkm", distSweeper / 1000.0) : "\(Int(distSweeper))m"
                                                text += " · 🛡 \(sStr)"
                                            }
                                            return text
                                        }()
                                        
                                        Text(subInfo)
                                            .font(.system(size: 10, weight: .semibold))
                                            .foregroundColor(KTMColors.success)
                                    }
                                    
                                    Spacer()
                                    
                                    Image(systemName: "chevron.right")
                                        .font(.system(size: 11, weight: .bold))
                                        .foregroundColor(KTMColors.orange)
                                }
                            }
                            
                            // "FIT SQUAD" Map Zoom Button
                            Button(action: {
                                KTMHaptics.light()
                                fitAllSquadTrigger += 1
                            }) {
                                Image(systemName: "arrow.up.left.and.arrow.down.right")
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundColor(KTMColors.orange)
                                    .frame(width: 32, height: 32)
                                    .background(KTMColors.surface)
                                    .clipShape(KTMCutCornerShape(cutSize: 6))
                                    .overlay(
                                        KTMCutCornerShape(cutSize: 6)
                                            .stroke(KTMColors.orange.opacity(0.4), lineWidth: 1)
                                    )
                            }
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(
                            KTMCutCornerShape(cutSize: 8)
                                .fill(Color(red: 0.10, green: 0.11, blue: 0.13).opacity(0.95))
                        )
                        .overlay(
                            KTMCutCornerShape(cutSize: 8)
                                .stroke(KTMColors.orange.opacity(0.5), lineWidth: 1)
                        )
                        
                        // Straggler Alert HUD Banner
                        if let alertMsg = squadManager.stragglerAlert {
                            HStack {
                                Image(systemName: "exclamationmark.triangle.fill")
                                    .foregroundColor(Color(red: 1.0, green: 0.7, blue: 0.0))
                                Text(alertMsg)
                                    .font(KTMFonts.labelSmall(size: 10))
                                    .foregroundColor(Color(red: 1.0, green: 0.88, blue: 0.5))
                                    .lineLimit(1)
                                Spacer()
                                Button(KTMString("btn_dismiss")) {
                                    squadManager.dismissStragglerAlert()
                                }
                                .font(KTMFonts.labelSmall(size: 9))
                                .foregroundColor(.white)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(Color(red: 0.2, green: 0.15, blue: 0.0))
                            .clipShape(KTMCutCornerShape(cutSize: 6))
                            .overlay(
                                KTMCutCornerShape(cutSize: 6)
                                    .stroke(Color(red: 1.0, green: 0.7, blue: 0.0), lineWidth: 1)
                            )
                        }
                        
                        // Leader Destination Sync Interactive Banner
                        if let squadDest = squad.destination,
                           !squadDest.name.isEmpty,
                           !squad.isLeader(squadManager.myUserId),
                           squadDest.name != dismissedDestination {
                            HStack {
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(KTMString("nav_leader_set_dest"))
                                        .font(KTMFonts.labelSmall(size: 9))
                                        .foregroundColor(KTMColors.orange)
                                        .tracking(0.6)
                                    Text(squadDest.name)
                                        .font(KTMFonts.titleLarge(size: 11))
                                        .foregroundColor(.white)
                                        .lineLimit(1)
                                }
                                
                                Spacer()
                                
                                Button(KTMString("btn_reroute")) {
                                    KTMHaptics.success()
                                    dismissedDestination = squadDest.name
                                    let coord = CLLocationCoordinate2D(latitude: squadDest.latitude, longitude: squadDest.longitude)
                                    viewModel.selectedDestination = coord
                                    viewModel.selectedDestinationTitle = squadDest.name
                                    viewModel.startMapKitNavigation(to: coord, title: squadDest.name)
                                }
                                .font(KTMFonts.bodyBold(size: 10))
                                .foregroundColor(.black)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(KTMColors.orange)
                                .clipShape(KTMCutCornerShape(cutSize: 4))
                                
                                Button(action: {
                                    KTMHaptics.light()
                                    dismissedDestination = squadDest.name
                                }) {
                                    Image(systemName: "xmark")
                                        .font(.system(size: 10, weight: .bold))
                                        .foregroundColor(KTMColors.textTertiary)
                                }
                                .padding(.leading, 4)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(Color(red: 0.10, green: 0.12, blue: 0.16))
                            .clipShape(KTMCutCornerShape(cutSize: 6))
                            .overlay(
                                KTMCutCornerShape(cutSize: 6)
                                    .stroke(KTMColors.orange.opacity(0.8), lineWidth: 1)
                            )
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 2)
                    .shadow(color: Color.black.opacity(0.4), radius: 6, x: 0, y: 3)
                }
            }
            
            // ─── 4. Right Map Quick-Action Controls (All Essential Buttons) ──
            HStack {
                Spacer()
                VStack(spacing: 10) {
                    // 1. Squad Beacon Quick-Access Button
                    PremiumMapButton(
                        icon: "person.3.fill",
                        isActive: squadManager.isInSquad
                    ) {
                        KTMHaptics.medium()
                        FtueManager.shared.onTargetInteracted(key: .squadButton)
                        showSquadSheet = true
                    }
                    .ftueTarget(.squadButton, shape: .cutCorner)
                    
                    // 2. Parked Bike Location Button
                    PremiumMapButton(
                        icon: "motorcycle",
                        isActive: parkedManager.parkedLocation != nil
                    ) {
                        KTMHaptics.medium()
                        focusParkedTrigger += 1
                    }
                    
                    // 3. Drop Pin Mode Toggle Button (Android-style center crosshair)
                    PremiumMapButton(
                        icon: "mappin.and.ellipse",
                        isActive: viewModel.isPickingDestinationOnMap || viewModel.isPickingOriginOnMap
                    ) {
                        KTMHaptics.medium()
                        withAnimation(.spring(response: 0.35, dampingFraction: 0.75)) {
                            if viewModel.isPickingDestinationOnMap || viewModel.isPickingOriginOnMap {
                                viewModel.isPickingDestinationOnMap = false
                                viewModel.isPickingOriginOnMap = false
                            } else {
                                if let userLoc = DeviceSensorProvider.shared.location?.coordinate, (mapCenterCoordinate.latitude == 0 || mapCenterCoordinate.latitude == 18.5204) {
                                    mapCenterCoordinate = userLoc
                                }
                                viewModel.isPickingDestinationOnMap = true
                            }
                        }
                    }
                    
                    // 4. Dark / Light Mode Map Toggle
                    PremiumMapButton(
                        icon: isMapDark ? "moon.fill" : "sun.max.fill",
                        isActive: isMapDark
                    ) {
                        KTMHaptics.light()
                        withAnimation(.spring(response: 0.35, dampingFraction: 0.75)) {
                            isMapDark.toggle()
                        }
                    }
                    
                    // 5. Live Traffic Overlay Toggle
                    PremiumMapButton(
                        icon: showsTraffic ? "car.2.fill" : "car.2",
                        isActive: showsTraffic
                    ) {
                        KTMHaptics.light()
                        withAnimation(.spring(response: 0.35, dampingFraction: 0.75)) {
                            showsTraffic.toggle()
                        }
                    }
                    
                    // 6. Toggle Route Planner Expansion / Camera Mode
                    PremiumMapButton(
                        icon: "arrow.triangle.swap",
                        isActive: viewModel.isRoutePlannerExpanded
                    ) {
                        KTMHaptics.medium()
                        FtueManager.shared.onTargetInteracted(key: .mapModeButton)
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) {
                            viewModel.isRoutePlannerExpanded.toggle()
                        }
                    }
                    .ftueTarget(.mapModeButton, shape: .cutCorner)
                    
                    // 6. Recenter to Current Location
                    PremiumMapButton(icon: "location.fill", isActive: false) {
                        KTMHaptics.light()
                        DeviceSensorProvider.shared.refreshTrackingState()
                        recenterTrigger += 1
                    }
                }
                .padding(.trailing, 16)
                .padding(.top, (viewModel.isPickingDestinationOnMap || viewModel.isPickingOriginOnMap || viewModel.navState != .idle) ? 80 : (viewModel.isRoutePlannerExpanded ? (squadManager.isInSquad ? 260 : 210) : (squadManager.isInSquad ? 135 : 80)))
                .animation(.spring(response: 0.35, dampingFraction: 0.75), value: viewModel.isRoutePlannerExpanded)
                .animation(.spring(response: 0.35, dampingFraction: 0.75), value: squadManager.isInSquad)
                .opacity((isOriginFocused || isDestFocused || focusedWaypointId != nil || !viewModel.searchResults.isEmpty) ? 0 : 1)
            }
            
            // ─── 5. Bottom Floating Action Sheets ─────────────────────────
            VStack {
                Spacer()
                
                // Android-Style Pin Confirmation Card
                if viewModel.isPickingOriginOnMap || viewModel.isPickingDestinationOnMap {
                    CenterPinConfirmationCard(
                        isOrigin: viewModel.isPickingOriginOnMap,
                        onConfirm: {
                            confirmPinPlacement()
                        },
                        onCancel: {
                            KTMHaptics.light()
                            withAnimation(.spring(response: 0.35, dampingFraction: 0.75)) {
                                viewModel.isPickingOriginOnMap = false
                                viewModel.isPickingDestinationOnMap = false
                            }
                        }
                    )
                }
                
                // A) Route Preview Bottom Card (Uber-style 2-Cut)
                if viewModel.navState == .idle, let destTitle = viewModel.selectedDestinationTitle, !viewModel.isPickingDestinationOnMap && !viewModel.isPickingOriginOnMap {
                    RoutePreviewBottomCard(
                        viewModel: viewModel,
                        destTitle: destTitle,
                        onStart: {
                            KTMHaptics.medium()
                            dismissKeyboard()
                            viewModel.startSelectedDestinationNavigation()
                            if squadManager.isInSquad, let coord = viewModel.selectedDestination {
                                squadManager.syncDestination(latitude: coord.latitude, longitude: coord.longitude, name: destTitle)
                            }
                        },
                        onClear: {
                            KTMHaptics.light()
                            viewModel.stopNavigation()
                        }
                    )
                }
                
                // B) Active Navigation Bottom Metrics Card (2-Cut Corner)
                if viewModel.navState != .idle, let update = viewModel.currentUpdate {
                    let speedKmh = max(0, Int((DeviceSensorProvider.shared.location?.speed ?? 0) * 3.6))
                    ActiveNavigationMetricsCard(update: update, speedKmh: speedKmh)
                }
            }
        }
        .sheet(isPresented: $showSquadSheet) {
            SquadBottomSheet(
                viewModel: squadViewModel,
                onDismiss: {
                    showSquadSheet = false
                },
                onNavigateToMember: { member in
                    focusedMemberCoordinate = member.coordinate
                    focusMemberTrigger += 1
                }
            )
        }
        .onReceive(NotificationCenter.default.publisher(for: Notification.Name("SquadDestinationUpdatedNotification")).receive(on: RunLoop.main)) { notif in
            if let info = notif.userInfo,
               let lat = info["latitude"] as? Double,
               let lng = info["longitude"] as? Double,
               let name = info["name"] as? String {
                viewModel.selectMapCoordinate(CLLocationCoordinate2D(latitude: lat, longitude: lng), title: name)
                viewModel.startSelectedDestinationNavigation()
            }
        }
        .onAppear {
            DeviceSensorProvider.shared.requestPermissions()
            DeviceSensorProvider.shared.refreshTrackingState()
            if let loc = DeviceSensorProvider.shared.location {
                mapCenterCoordinate = loc.coordinate
            }
            recenterTrigger += 1
        }
    }
    
    private func confirmPinPlacement() {
        KTMHaptics.medium()
        var coord = mapCenterCoordinate
        if (coord.latitude == 0 && coord.longitude == 0) || (coord.latitude == 18.5204 && coord.longitude == 73.8567) {
            if let userLoc = DeviceSensorProvider.shared.location?.coordinate {
                coord = userLoc
            }
        }
        let isOrigin = viewModel.isPickingOriginOnMap
        let target = viewModel.activeSearchTarget
        withAnimation(.spring(response: 0.35, dampingFraction: 0.75)) {
            if isOrigin {
                viewModel.isPickingOriginOnMap = false
                viewModel.selectOriginCoordinate(coord, title: KTMString("nav_pinned_start"))
            } else if case .waypoint(let id) = target {
                viewModel.isPickingDestinationOnMap = false
                viewModel.updateWaypoint(id: id, coordinate: coord, title: "Stop")
            } else {
                viewModel.isPickingDestinationOnMap = false
                viewModel.selectDestinationCoordinate(coord, title: KTMString("nav_pinned_dest"))
            }
        }
        Task {
            let geocoder = CLGeocoder()
            let loc = CLLocation(latitude: coord.latitude, longitude: coord.longitude)
            if let placemarks = try? await geocoder.reverseGeocodeLocation(loc),
               let pm = placemarks.first {
                let name = pm.name ?? pm.thoroughfare ?? pm.locality ?? (isOrigin ? KTMString("nav_pinned_start") : KTMString("nav_pinned_dest"))
                await MainActor.run {
                    if isOrigin {
                        if self.viewModel.selectedOrigin != nil {
                            self.viewModel.selectedOriginTitle = name
                            self.viewModel.originSearchText = name
                        }
                    } else if case .waypoint(let id) = target {
                        if let idx = self.viewModel.waypoints.firstIndex(where: { $0.id == id }) {
                            self.viewModel.waypoints[idx].title = name
                        }
                    } else {
                        if self.viewModel.selectedDestination != nil {
                            self.viewModel.selectedDestinationTitle = name
                            self.viewModel.destSearchText = name
                        }
                    }
                }
            }
        }
    }
    
    private func dismissKeyboard() {
        isOriginFocused = false
        isDestFocused = false
        focusedWaypointId = nil
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }
}

// ─── Android-Style Center Fixed Pin Crosshair HUD ────────────────────

struct CenterFixedPinCrosshairView: View {
    let isOrigin: Bool
    var onConfirm: (() -> Void)? = nil
    
    private var pinColor: Color {
        isOrigin ? Color(red: 0.0, green: 0.82, blue: 0.95) : KTMColors.orange
    }
    
    var body: some View {
        ZStack(alignment: .center) {
            Color.clear
            
            ZStack {
                // Subtle ground shadow right where the needle meets the ground
                Ellipse()
                    .fill(Color.black.opacity(0.35))
                    .frame(width: 14, height: 6)
                    .offset(y: 1)
                
                // Classic Basic Pin
                VStack(spacing: 0) {
                    ZStack {
                        Image(systemName: isOrigin ? "location.north.circle.fill" : "mappin")
                            .font(.system(size: 40, weight: .bold))
                            .foregroundColor(pinColor)
                        
                        if !isOrigin {
                            // Solid eye inside the pin head
                            Circle()
                                .fill(Color.white)
                                .frame(width: 8, height: 8)
                                .offset(y: -8)
                        }
                    }
                    .shadow(color: Color.black.opacity(0.35), radius: 4, x: 0, y: 2)
                }
                .offset(y: -20)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
        .allowsHitTesting(false)
    }
}

// ─── Android-Style Center Pin Confirmation Card ──────────────────────

struct CenterPinConfirmationCard: View {
    let isOrigin: Bool
    let onConfirm: () -> Void
    let onCancel: () -> Void
    
    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 10) {
                ZStack {
                    KTMCutCornerShape(cutSize: 6, topLeading: false, topTrailing: true, bottomLeading: true, bottomTrailing: false)
                        .fill((isOrigin ? Color(red: 0.0, green: 0.82, blue: 0.95) : KTMColors.orange).opacity(0.18))
                        .frame(width: 38, height: 38)
                    Image(systemName: isOrigin ? "location.north.circle.fill" : "mappin.circle.fill")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundColor(isOrigin ? Color(red: 0.0, green: 0.82, blue: 0.95) : KTMColors.orange)
                }
                
                VStack(alignment: .leading, spacing: 2) {
                    Text(isOrigin ? KTMString("nav_set_start_pin") : KTMString("nav_set_dest_pin"))
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(.white)
                        .tracking(0.6)
                    Text(KTMString("nav_pin_instruction"))
                        .font(.system(size: 11, weight: .regular))
                        .foregroundColor(Color.white.opacity(0.6))
                        .lineLimit(1)
                }
                
                Spacer()
                
                Button(action: onCancel) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 22))
                        .foregroundColor(Color.white.opacity(0.4))
                }
            }
            
            // Confirm Button (2-Cut Chamfer)
            Button(action: onConfirm) {
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 15, weight: .bold))
                    Text(isOrigin ? KTMString("nav_confirm_start") : KTMString("nav_confirm_dest"))
                        .font(.system(size: 13, weight: .bold))
                        .tracking(0.6)
                }
                .foregroundColor(.black)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 13)
                .background(
                    LinearGradient(
                        colors: isOrigin ? [Color(red: 0.0, green: 0.82, blue: 0.95), Color(red: 0.0, green: 0.65, blue: 0.85)] : [KTMColors.orange, Color(red: 1.0, green: 0.35, blue: 0.0)],
                        startPoint: .leading, endPoint: .trailing
                    )
                )
                .clipShape(KTMCutCornerShape(cutSize: 8))
                .shadow(color: (isOrigin ? Color(red: 0.0, green: 0.82, blue: 0.95) : KTMColors.orange).opacity(0.4), radius: 8, x: 0, y: 4)
            }
        }
        .padding(16)
        .background(
            KTMCutCornerShape(cutSize: 14)
                .fill(Color(red: 0.08, green: 0.09, blue: 0.11).opacity(0.96))
        )
        .overlay(
            KTMCutCornerShape(cutSize: 14)
                .stroke(Color.white.opacity(0.12), lineWidth: 1)
        )
        .padding(.horizontal, 16)
        .padding(.bottom, 114)
        .shadow(color: Color.black.opacity(0.5), radius: 16, x: 0, y: 8)
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }
}

// ─── Uber-Style Dual Origin-Destination Header ───────────────────────

struct DualRoutePlannerHeader: View {
    @ObservedObject var viewModel: NavigationViewModel
    @FocusState.Binding var isOriginFocused: Bool
    @FocusState.Binding var isDestFocused: Bool
    @FocusState.Binding var focusedWaypointId: UUID?
    let onPaste: () -> Void
    let onPickStartOnMap: () -> Void
    let onPickDestOnMap: () -> Void
    
    var body: some View {
        VStack(spacing: 8) {
            if viewModel.isRoutePlannerExpanded || viewModel.selectedOrigin != nil {
                // ─── Expanded Dual Input Box (Uber Style) ───
                VStack(spacing: 8) {
                    // Header Row with Title & Exit / Collapse Button
                    HStack {
                        HStack(spacing: 6) {
                            Image(systemName: "arrow.triangle.swap")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundColor(KTMColors.orange)
                            Text(KTMString("nav_route_planner"))
                                .font(.system(size: 10, weight: .bold))
                                .foregroundColor(KTMColors.orange)
                                .tracking(0.8)
                        }
                        
                        Spacer()
                        
                        // Close / Exit Button
                        Button(action: {
                            KTMHaptics.light()
                            withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) {
                                viewModel.isRoutePlannerExpanded = false
                                UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                            }
                        }) {
                            HStack(spacing: 4) {
                                Text(KTMString("nav_close_planner"))
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundColor(Color.white.opacity(0.8))
                                Image(systemName: "chevron.up.circle.fill")
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundColor(KTMColors.orange)
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Color.white.opacity(0.08))
                            .clipShape(KTMCutCornerShape(cutSize: 4))
                        }
                    }
                    .padding(.bottom, 2)
                    
                    // 1. Origin (Start Point) Row — Editable Input
                    HStack(spacing: 10) {
                        Image(systemName: "location.north.circle.fill")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundColor(Color(red: 0.0, green: 0.82, blue: 0.95))
                        
                        TextField(KTMString("nav_current_location"), text: Binding(
                            get: { viewModel.selectedOrigin == nil ? (isOriginFocused ? viewModel.originSearchText : KTMString("nav_current_location")) : viewModel.selectedOriginTitle },
                            set: { viewModel.updateOriginSearchQuery($0) }
                        ))
                        .foregroundColor(viewModel.selectedOrigin == nil && !isOriginFocused ? Color.white.opacity(0.8) : Color(red: 0.0, green: 0.82, blue: 0.95))
                        .font(.system(size: 13, weight: .semibold))
                        .autocapitalization(.none)
                        .disableAutocorrection(true)
                        .focused($isOriginFocused)
                        .onSubmit {
                            viewModel.handleSearchSubmit()
                        }
                        
                        Spacer()
                        
                        if viewModel.selectedOrigin != nil {
                            Button(action: {
                                KTMHaptics.light()
                                viewModel.resetOriginToCurrentLocation()
                            }) {
                                Text(KTMString("nav_reset_gps"))
                                    .font(.system(size: 9, weight: .bold))
                                    .foregroundColor(Color(red: 0.0, green: 0.82, blue: 0.95))
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 3)
                                    .background(Color(red: 0.0, green: 0.82, blue: 0.95).opacity(0.18))
                                    .clipShape(KTMCutCornerShape(cutSize: 4))
                            }
                        } else {
                            Button(action: onPickStartOnMap) {
                                Image(systemName: "mappin.and.ellipse")
                                    .font(.system(size: 14, weight: .bold))
                                    .foregroundColor(Color(red: 0.0, green: 0.82, blue: 0.95))
                                    .padding(4)
                            }
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(Color.white.opacity(0.06))
                    .clipShape(KTMCutCornerShape(cutSize: 6))
                    .overlay(
                        KTMCutCornerShape(cutSize: 6)
                            .stroke(isOriginFocused ? Color(red: 0.0, green: 0.82, blue: 0.95).opacity(0.6) : Color.clear, lineWidth: 1)
                    )
                    
                    // 2. Connector, Add Stop & Swap Buttons
                    HStack {
                        VStack(spacing: 2) {
                            Circle().fill(Color.white.opacity(0.3)).frame(width: 3, height: 3)
                            Circle().fill(Color.white.opacity(0.3)).frame(width: 3, height: 3)
                        }
                        .padding(.leading, 20)
                        
                        Spacer()
                        
                        // Add Stop Button (+)
                        if viewModel.waypoints.count < 5 {
                            Button(action: {
                                KTMHaptics.medium()
                                withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) {
                                    if let newId = viewModel.addWaypoint() {
                                        isOriginFocused = false
                                        isDestFocused = false
                                        focusedWaypointId = newId
                                    }
                                }
                            }) {
                                HStack(spacing: 4) {
                                    Image(systemName: "plus.circle.fill")
                                        .font(.system(size: 11, weight: .bold))
                                    Text("+ ADD STOP")
                                        .font(.system(size: 10, weight: .bold))
                                }
                                .foregroundColor(Color(red: 0.0, green: 0.82, blue: 0.95))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(Color(red: 0.0, green: 0.82, blue: 0.95).opacity(0.16))
                                .clipShape(KTMCutCornerShape(cutSize: 4))
                            }
                        }
                        
                        // Swap Button (⇅)
                        Button(action: {
                            KTMHaptics.medium()
                            withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                                viewModel.swapOriginAndDestination()
                            }
                        }) {
                            HStack(spacing: 4) {
                                Image(systemName: "arrow.up.arrow.down")
                                    .font(.system(size: 11, weight: .bold))
                                Text(KTMString("nav_swap"))
                                    .font(.system(size: 10, weight: .bold))
                            }
                            .foregroundColor(KTMColors.orange)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(KTMColors.orange.opacity(0.16))
                            .clipShape(KTMCutCornerShape(cutSize: 4))
                        }
                    }
                    
                    // Waypoints List (Intermediate Stops)
                    ForEach(Array(viewModel.waypoints.enumerated()), id: \.element.id) { index, waypoint in
                        HStack(spacing: 10) {
                            ZStack {
                                Circle()
                                    .fill(KTMColors.orange)
                                    .frame(width: 20, height: 20)
                                Text("\(index + 1)")
                                    .font(KTMFonts.labelSmall(size: 10))
                                    .foregroundColor(KTMColors.black)
                                    .bold()
                            }
                            
                            TextField("Search Stop \(index + 1)...", text: Binding(
                                get: { waypoint.title },
                                set: { viewModel.updateWaypointSearchQuery(id: waypoint.id, query: $0) }
                            ))
                            .foregroundColor(.white)
                            .font(.system(size: 13, weight: .regular))
                            .autocapitalization(.none)
                            .disableAutocorrection(true)
                            .focused($focusedWaypointId, equals: waypoint.id)
                            .onSubmit {
                                viewModel.handleSearchSubmit()
                            }
                            
                            if !waypoint.title.isEmpty || waypoint.coordinate != nil {
                                Button(action: {
                                    KTMHaptics.light()
                                    viewModel.clearWaypointCoordinate(id: waypoint.id)
                                }) {
                                    Image(systemName: "xmark.circle.fill")
                                        .foregroundColor(Color.white.opacity(0.4))
                                        .font(.system(size: 15))
                                }
                            }
                            
                            // Remove Stop button
                            Button(action: {
                                KTMHaptics.light()
                                withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) {
                                    viewModel.removeWaypoint(id: waypoint.id)
                                }
                            }) {
                                Image(systemName: "trash")
                                    .foregroundColor(Color.red.opacity(0.7))
                                    .font(.system(size: 14))
                            }
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .background(Color.white.opacity(0.06))
                        .clipShape(KTMCutCornerShape(cutSize: 6))
                        .overlay(
                            KTMCutCornerShape(cutSize: 6)
                                .stroke(focusedWaypointId == waypoint.id ? KTMColors.orange.opacity(0.6) : Color.clear, lineWidth: 1)
                        )
                    }
                    
                    // 3. Destination Row — Editable Input
                    HStack(spacing: 10) {
                        Image(systemName: "flag.fill")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundColor(KTMColors.orange)
                        
                        TextField(KTMString("nav_search_placeholder"), text: Binding(
                            get: { viewModel.destSearchText.isEmpty ? (viewModel.selectedDestinationTitle ?? "") : viewModel.destSearchText },
                            set: { viewModel.updateDestSearchQuery($0) }
                        ))
                        .foregroundColor(.white)
                        .font(.system(size: 13, weight: .regular))
                        .autocapitalization(.none)
                        .disableAutocorrection(true)
                        .focused($isDestFocused)
                        .onSubmit {
                            viewModel.handleSearchSubmit()
                        }
                        
                        if !viewModel.destSearchText.isEmpty || viewModel.selectedDestination != nil {
                            Button(action: {
                                KTMHaptics.light()
                                viewModel.destSearchText = ""
                                viewModel.selectedDestination = nil
                                viewModel.selectedDestinationTitle = nil
                                viewModel.recalculateRoutePreview()
                            }) {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundColor(Color.white.opacity(0.4))
                                    .font(.system(size: 15))
                            }
                        }
                        
                        Button(action: onPickDestOnMap) {
                            Image(systemName: "mappin.and.ellipse")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundColor(KTMColors.orange)
                                .padding(4)
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(Color.white.opacity(0.06))
                    .clipShape(KTMCutCornerShape(cutSize: 6))
                    .overlay(
                        KTMCutCornerShape(cutSize: 6)
                            .stroke(isDestFocused ? KTMColors.orange.opacity(0.6) : Color.clear, lineWidth: 1)
                    )
                }
                .padding(12)
                .background(
                    KTMCutCornerShape(cutSize: 12)
                        .fill(Color(red: 0.08, green: 0.09, blue: 0.11).opacity(0.96))
                )
                .overlay(
                    KTMCutCornerShape(cutSize: 12)
                        .stroke(Color.white.opacity(0.15), lineWidth: 1)
                )
                .padding(.horizontal, 16)
                .shadow(color: Color.black.opacity(0.4), radius: 12, x: 0, y: 6)
            } else {
                // ─── Compact Search Capsule (Corner Cut) ───
                HStack(spacing: 12) {
                    Image(systemName: "magnifyingglass")
                        .foregroundColor(KTMColors.orange)
                        .font(.system(size: 16, weight: .semibold))
                    
                    TextField(KTMString("nav_search_placeholder"), text: Binding(
                        get: { viewModel.destSearchText.isEmpty ? (viewModel.selectedDestinationTitle ?? "") : viewModel.destSearchText },
                        set: { viewModel.updateDestSearchQuery($0) }
                    ))
                    .foregroundColor(.white)
                    .font(.system(size: 14, weight: .regular))
                    .autocapitalization(.none)
                    .disableAutocorrection(true)
                    .focused($isDestFocused)
                    .onSubmit {
                        viewModel.handleSearchSubmit()
                    }
                    
                    if !viewModel.destSearchText.isEmpty || viewModel.selectedDestination != nil {
                        Button(action: {
                            KTMHaptics.light()
                            viewModel.destSearchText = ""
                            viewModel.selectedDestination = nil
                            viewModel.selectedDestinationTitle = nil
                            viewModel.recalculateRoutePreview()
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
                    Button(action: onPaste) {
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
                .padding(.horizontal, 16)
                .ftueTarget(.searchBar, shape: .cutCorner)
                .onChange(of: isDestFocused) { focused in
                    if focused {
                        FtueManager.shared.onTargetInteracted(key: .searchBar)
                    }
                }
            }
        }
    }
}

// ─── Uber-Style Route Preview Bottom Card ────────────────────────────

struct RoutePreviewBottomCard: View {
    @ObservedObject var viewModel: NavigationViewModel
    let destTitle: String
    let onStart: () -> Void
    let onClear: () -> Void
    
    var body: some View {
        VStack(spacing: 14) {
            // Origin & Destination Badges
            VStack(spacing: 6) {
                // Origin
                HStack(spacing: 8) {
                    Image(systemName: "location.north.circle.fill")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(Color(red: 0.0, green: 0.82, blue: 0.95))
                    Text(viewModel.selectedOriginTitle)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(.white)
                        .lineLimit(1)
                    Spacer()
                }
                
                // Destination
                HStack(spacing: 8) {
                    Image(systemName: "flag.fill")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(KTMColors.orange)
                    Text(destTitle)
                        .font(.system(size: 15, weight: .bold))
                        .foregroundColor(.white)
                        .lineLimit(1)
                    Spacer()
                    
                    Button(action: onClear) {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 20))
                            .foregroundColor(Color.white.opacity(0.35))
                    }
                }
            }
            
            // Alternate Routes Selector (when multiple routes available)
            if viewModel.availableRoutes.count > 1 {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        Image(systemName: "arrow.triangle.branch")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(KTMColors.orange)
                        Text(KTMString("nav_alternate_routes"))
                            .font(.system(size: 10, weight: .bold))
                            .foregroundColor(KTMColors.orange)
                            .tracking(0.8)
                    }
                    
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(Array(viewModel.availableRoutes.enumerated()), id: \.offset) { idx, route in
                                let isSelected = (viewModel.selectedRouteIndex == idx)
                                Button(action: {
                                    KTMHaptics.medium()
                                    viewModel.selectRoute(at: idx)
                                }) {
                                    HStack(spacing: 8) {
                                        // Route Number Pill / Badge
                                        Text("#\(idx + 1)")
                                            .font(.system(size: 10, weight: .black))
                                            .foregroundColor(isSelected ? .black : KTMColors.orange)
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 3)
                                            .background(isSelected ? KTMColors.orange : KTMColors.orange.opacity(0.18))
                                            .clipShape(KTMCutCornerShape(cutSize: 4))
                                        
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(routeBadgeTitle(route: route, index: idx))
                                                .font(.system(size: 11, weight: .bold))
                                                .foregroundColor(isSelected ? .white : Color.white.opacity(0.8))
                                                .lineLimit(1)
                                            
                                            HStack(spacing: 6) {
                                                Text(UnitFormatter.formatDuration(seconds: Int(route.expectedTravelTime)))
                                                    .font(.system(size: 10, weight: .semibold))
                                                    .foregroundColor(isSelected ? KTMColors.orange : Color.white.opacity(0.6))
                                                Text("•")
                                                    .font(.system(size: 8))
                                                    .foregroundColor(Color.white.opacity(0.3))
                                                Text(UnitFormatter.formatDistance(meters: Int(route.distance)))
                                                    .font(.system(size: 10, weight: .regular))
                                                    .foregroundColor(Color.white.opacity(0.5))
                                            }
                                        }
                                    }
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 8)
                                    .background(
                                        KTMCutCornerShape(cutSize: 6)
                                            .fill(isSelected ? KTMColors.orange.opacity(0.16) : Color.white.opacity(0.05))
                                    )
                                    .overlay(
                                        KTMCutCornerShape(cutSize: 6)
                                            .stroke(isSelected ? KTMColors.orange : Color.white.opacity(0.12), lineWidth: isSelected ? 1.5 : 1)
                                    )
                                }
                            }
                        }
                        .padding(.vertical, 2)
                    }
                }
            } else if viewModel.routePreviewDistanceMeters > 0 {
                // Distance & ETA Stat Pills (2-Cut Styling)
                HStack(spacing: 12) {
                    HStack(spacing: 6) {
                        Image(systemName: "arrow.triangle.swap")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(KTMColors.orange)
                        Text(UnitFormatter.formatDistance(meters: viewModel.routePreviewDistanceMeters))
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(.white)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Color.white.opacity(0.06))
                    .clipShape(KTMCutCornerShape(cutSize: 6))
                    
                    HStack(spacing: 6) {
                        Image(systemName: "clock.fill")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(KTMColors.orange)
                        Text(UnitFormatter.formatDuration(seconds: viewModel.routePreviewDurationSeconds))
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(.white)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Color.white.opacity(0.06))
                    .clipShape(KTMCutCornerShape(cutSize: 6))
                    
                    Spacer()
                }
            }
            
            // Start Navigation Button (2-Cut Corner)
            Button(action: onStart) {
                HStack(spacing: 8) {
                    Image(systemName: "location.fill")
                        .font(.system(size: 15, weight: .bold))
                    Text(viewModel.selectedOrigin == nil ? KTMString("nav_start_navigation") : KTMString("nav_navigate_dest"))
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
            KTMCutCornerShape(cutSize: 16)
                .fill(Color(red: 0.08, green: 0.09, blue: 0.11).opacity(0.96))
        )
        .overlay(
            KTMCutCornerShape(cutSize: 16)
                .stroke(Color.white.opacity(0.12), lineWidth: 1)
        )
        .padding(.horizontal, 16)
        .padding(.bottom, 114)
        .shadow(color: Color.black.opacity(0.5), radius: 16, x: 0, y: 8)
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }
    
    private func routeBadgeTitle(route: NavRoute, index: Int) -> String {
        if !route.name.isEmpty && !route.name.contains("Apple Maps") && !route.name.contains("Fastest Route") {
            return route.name
        }
        return index == 0 ? "KTM Motorcycle Route" : "Motorcycle Alt \(index + 1)"
    }
}

// ─── Active Navigation Turn HUD Banner ───────────────────────────────

struct ActiveNavigationHudBanner: View {
    let update: NavigationUpdate
    let onStop: () -> Void
    
    var body: some View {
        HStack(spacing: 14) {
            ZStack {
                KTMCutCornerShape(cutSize: 8, topLeading: false, topTrailing: true, bottomLeading: true, bottomTrailing: false)
                    .fill(KTMColors.orange.opacity(0.18))
                    .frame(width: 48, height: 48)
                
                Image(systemName: update.turnIcon.sfSymbolName)
                    .font(.system(size: 24, weight: .bold))
                    .foregroundColor(KTMColors.orange)
            }
            
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(UnitFormatter.formatDistance(meters: update.distanceToTurnMeters))
                        .font(.system(size: 19, weight: .bold))
                        .foregroundColor(KTMColors.orange)
                    
                    Text("•")
                        .foregroundColor(Color.white.opacity(0.3))
                    
                    Text(cleanInstruction(update.turnInstruction).uppercased())
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(.white)
                        .lineLimit(1)
                }
                
                HStack(spacing: 6) {
                    HStack(spacing: 3) {
                        Image(systemName: "motorcycle")
                            .font(.system(size: 9, weight: .bold))
                        Text("KTM MOTORCYCLE ROUTE")
                            .font(.system(size: 9, weight: .black))
                            .tracking(0.5)
                    }
                    .foregroundColor(KTMColors.orange)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(KTMColors.orange.opacity(0.18))
                    .clipShape(KTMCutCornerShape(cutSize: 3))
                    
                    if !update.turnExtraInfo.isEmpty && update.turnExtraInfo != "KTM Motorcycle Route" && update.turnExtraInfo != "KTM Navigation" {
                        Text("•")
                            .foregroundColor(Color.white.opacity(0.3))
                            .font(.system(size: 9))
                        
                        Text(update.turnExtraInfo)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundColor(Color.white.opacity(0.7))
                            .lineLimit(1)
                    }
                }
            }
            
            Spacer()
            
            Button(action: onStop) {
                ZStack {
                    KTMCutCornerShape(cutSize: 6, topLeading: false, topTrailing: true, bottomLeading: true, bottomTrailing: false)
                        .fill(Color(red: 0.15, green: 0.16, blue: 0.18))
                        .frame(width: 36, height: 36)
                    
                    Image(systemName: "xmark")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(Color.white.opacity(0.7))
                }
            }
        }
        .padding(14)
        .background(
            KTMCutCornerShape(cutSize: 12)
                .fill(Color(red: 0.08, green: 0.09, blue: 0.11).opacity(0.96))
        )
        .overlay(
            KTMCutCornerShape(cutSize: 12)
                .stroke(KTMColors.orange.opacity(0.35), lineWidth: 1.2)
        )
        .shadow(color: Color.black.opacity(0.5), radius: 12, x: 0, y: 6)
    }
    
    private func cleanInstruction(_ text: String) -> String {
        var result = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let pattern = #"^(?:(?:\b(?:in\s+)?\d+(?:[.,]\d+)?\s*(?:m|km|mi|ft|miles|feet)\b)\s*[\s•·\-\–\—\|:]\s*)+"#
        if let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) {
            let range = NSRange(result.startIndex..., in: result)
            result = regex.stringByReplacingMatches(in: result, options: [], range: range, withTemplate: "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }
        result = result.trimmingCharacters(in: CharacterSet(charactersIn: " •·-–—|:"))
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return result.isEmpty ? text : result
    }
}

// ─── Active Navigation Metrics Card ──────────────────────────────────

struct ActiveNavigationMetricsCard: View {
    let update: NavigationUpdate
    let speedKmh: Int
    @ObservedObject private var sensorProvider = DeviceSensorProvider.shared
    
    var body: some View {
        VStack(spacing: 12) {
            HStack(alignment: .center) {
                StatBox(
                    label: KTMString("nav_remaining"),
                    value: UnitFormatter.formatDistance(meters: update.remainingDistanceMeters),
                    icon: "arrow.triangle.swap"
                )
                
                Divider()
                    .background(Color.white.opacity(0.15))
                    .frame(height: 32)
                
                StatBox(
                    label: KTMString("nav_eta"),
                    value: UnitFormatter.formatEta(minutes: update.etaMinutes),
                    icon: "clock.fill"
                )
                
                Divider()
                    .background(Color.white.opacity(0.15))
                    .frame(height: 32)
                
                StatBox(
                    label: KTMString("nav_speed"),
                    value: "\(speedKmh) \(KTMString("nav_speed_unit"))",
                    icon: "gauge.with.needle.fill"
                )
            }
            .padding(.horizontal, 6)
        }
        .padding(16)
        .background(
            KTMCutCornerShape(cutSize: 14)
                .fill(Color(red: 0.08, green: 0.09, blue: 0.11).opacity(0.96))
        )
        .overlay(
            KTMCutCornerShape(cutSize: 14)
                .stroke(Color.white.opacity(0.12), lineWidth: 1)
        )
        .padding(.horizontal, 16)
        .padding(.bottom, 114)
        .shadow(color: Color.black.opacity(0.5), radius: 16, x: 0, y: 8)
        .transition(.move(edge: .bottom).combined(with: .opacity))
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

// ─── Search History Item Row ─────────────────────────────────────────

struct SearchHistoryItemRow: View {
    let item: SearchHistoryItem
    let onSelect: () -> Void
    let onRemove: () -> Void
    
    var body: some View {
        HStack(spacing: 12) {
            Button(action: onSelect) {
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
            .buttonStyle(KTMTactileButtonStyle())
            
            Button(action: onRemove) {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 16))
                    .foregroundColor(Color.white.opacity(0.35))
                    .padding(6)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }
}

// ─── Search Result Item Row ──────────────────────────────────────────

struct SearchResultItemRow: View {
    let result: MKLocalSearchCompletion
    let isOrigin: Bool
    let onSelect: () -> Void
    
    var body: some View {
        Button(action: onSelect) {
            HStack(spacing: 12) {
                Image(systemName: isOrigin ? "location.north.circle.fill" : "mappin.circle.fill")
                    .foregroundColor(isOrigin ? Color(red: 0.0, green: 0.82, blue: 0.95) : KTMColors.orange)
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
        .buttonStyle(KTMTactileButtonStyle())
    }
}
