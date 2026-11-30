import SwiftUI
import MapKit

struct NavigationTabView: View {
    @StateObject private var viewModel = NavigationViewModel()
    @ObservedObject private var squadManager = SquadManager.shared
    @ObservedObject private var langManager = LanguageManager.shared
    @StateObject private var squadViewModel = SquadViewModel()
    
    @AppStorage("use_metric") private var useMetric = true
    @AppStorage("preferred_nav_provider") private var preferredProvider = "AUTO_DETECT"
    @AppStorage("map_appearance_dark") private var isMapDark = true
    
    @ObservedObject private var parkedManager = ParkedLocationManager.shared
    
    @AppStorage("nav_shows_traffic") private var showsTraffic = false
    
    @State private var recenterTrigger = 0
    @State private var focusParkedTrigger = 0
    @State private var showSquadSheet = false
    @State private var focusMemberTrigger = 0
    @State private var focusedMemberCoordinate: CLLocationCoordinate2D? = nil
    @State private var fitAllSquadTrigger = 0
    @State private var showOfflineMapsSheet = false
    @State private var dismissedDestination: String? = nil
    @State private var mapCenterCoordinate = CLLocationCoordinate2D(latitude: 18.5204, longitude: 73.8567) // Default Pune
    
    @FocusState private var isOriginFocused: Bool
    @FocusState private var isDestFocused: Bool
    @FocusState private var focusedWaypointId: UUID?
    
    var body: some View {
        ZStack(alignment: .top) {
            // ─── 1. Fullscreen Map Layer (MapLibre + OpenFreeMap) ─────────
            RideConnectMapView(
                originCoordinate: viewModel.selectedOrigin,
                originTitle: viewModel.selectedOriginTitle,
                waypoints: viewModel.waypoints,
                destinationCoordinate: viewModel.selectedDestination ?? viewModel.selectedPlaceInfo?.coordinate,
                destinationTitle: viewModel.selectedDestinationTitle ?? viewModel.selectedPlaceInfo?.name,
                routePolylineCoordinates: viewModel.remainingRouteCoordinates,
                allRoutes: viewModel.navState == .idle ? viewModel.availableRoutes : [],
                selectedRouteIndex: viewModel.selectedRouteIndex,
                upcomingTurnCoordinate: viewModel.upcomingTurnCoordinate,
                poiMarkers: viewModel.poiMarkers,
                onSelectRoute: { idx in
                    viewModel.selectRoute(at: idx)
                },
                onSelectCoordinate: { coord in
                    let isSearching = isOriginFocused || isDestFocused || focusedWaypointId != nil || !viewModel.searchResults.isEmpty || !viewModel.searchQuery.isEmpty
                    dismissKeyboard()
                    if isSearching {
                        viewModel.cancelSearch()
                        return
                    }
                    viewModel.inspectTappedMapCoordinate(coord)
                },
                onSelectPOI: { poi in
                    let isSearching = isOriginFocused || isDestFocused || focusedWaypointId != nil || !viewModel.searchResults.isEmpty || !viewModel.searchQuery.isEmpty
                    dismissKeyboard()
                    if isSearching {
                        viewModel.cancelSearch()
                        return
                    }
                    viewModel.selectPhotonPlace(poi)
                },
                currentHeading: 0,
                isPickingDestination: viewModel.isPickingDestinationOnMap,
                isPickingOrigin: viewModel.isPickingOriginOnMap,
                isSatellite: false,
                showsTraffic: showsTraffic,
                isNavigating: viewModel.navState != .idle,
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
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(Color(red: 0.16, green: 0.08, blue: 0.08).opacity(0.96))
                    )
                    .padding(.horizontal, 16)
                    .padding(.top, 4)
                    .transition(.move(edge: .top).combined(with: .opacity))
                }
                
                if viewModel.navState != .idle {
                    if let update = viewModel.currentUpdate {
                        // Active Navigation Turn HUD
                        ActiveNavigationHudBanner(update: update) {
                            KTMHaptics.medium()
                            viewModel.cancelActiveNavigation()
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
                                viewModel.cancelActiveNavigation()
                            }) {
                                Image(systemName: "xmark.circle.fill")
                                    .font(.system(size: 20))
                                    .foregroundColor(Color.white.opacity(0.4))
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(Color(red: 0.08, green: 0.09, blue: 0.11).opacity(0.94))
                        )
                        .padding(.horizontal, 16)
                        .padding(.top, 8)
                    }
                } else {
                    Group {
                        // ─── Dual Origin-Destination Route Planner ──
                        DualRoutePlannerHeader(
                            viewModel: viewModel,
                            isOriginFocused: $isOriginFocused,
                            isDestFocused: $isDestFocused,
                            focusedWaypointId: $focusedWaypointId,
                            onPaste: {
                                KTMHaptics.light()
                                dismissKeyboard()
                                if !viewModel.searchResults.isEmpty || !viewModel.searchQuery.isEmpty || !viewModel.destSearchText.isEmpty || !viewModel.originSearchText.isEmpty {
                                    viewModel.cancelSearch()
                                }
                            },
                            onPickStartOnMap: {
                                KTMHaptics.medium()
                                dismissKeyboard()
                                withAnimation(.spring(response: 0.38, dampingFraction: 0.82)) {
                                    viewModel.activeSearchTarget = .origin
                                    viewModel.isPickingDestinationOnMap = false
                                    viewModel.isPickingOriginOnMap.toggle()
                                }
                            },
                            onPickDestOnMap: {
                                KTMHaptics.medium()
                                dismissKeyboard()
                                withAnimation(.spring(response: 0.38, dampingFraction: 0.82)) {
                                    viewModel.activeSearchTarget = .destination
                                    viewModel.isPickingOriginOnMap = false
                                    viewModel.isPickingDestinationOnMap.toggle()
                                }
                            },
                            onPickWaypointOnMap: { waypointId in
                                KTMHaptics.medium()
                                dismissKeyboard()
                                withAnimation(.spring(response: 0.38, dampingFraction: 0.82)) {
                                    viewModel.activeSearchTarget = .waypoint(waypointId)
                                    viewModel.isPickingOriginOnMap = false
                                    viewModel.isPickingDestinationOnMap = true
                                }
                            }
                        )
                        .padding(.top, 8)
                        .transition(.asymmetric(
                            insertion: .opacity.combined(with: .offset(y: -12)),
                            removal: .opacity.combined(with: .offset(y: -12))
                        ))
                    
                    // Search Suggestions Dropdown
                    if !viewModel.searchResults.isEmpty {
                        let resultsStack = VStack(spacing: 0) {
                            ForEach(Array(viewModel.searchResults.enumerated()), id: \.element.id) { idx, result in
                                SearchResultItemRow(
                                    result: result,
                                    isOrigin: viewModel.activeSearchTarget == .origin,
                                    onSelect: {
                                        KTMHaptics.medium()
                                        dismissKeyboard()
                                        viewModel.selectSearchResult(result)
                                    }
                                )
                                if idx < viewModel.searchResults.count - 1 {
                                    Divider().background(Color.white.opacity(0.08))
                                }
                            }
                        }
                        Group {
                            if viewModel.searchResults.count <= 3 {
                                resultsStack
                            } else {
                                ScrollView {
                                    resultsStack
                                }
                                .frame(maxHeight: 260)
                            }
                        }
                        .background(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(Color(red: 0.09, green: 0.10, blue: 0.12).opacity(0.96))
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
                                            viewModel.selectPhotonPlace(
                                                PhotonSearchResult(
                                                    id: item.id,
                                                    title: item.title,
                                                    subtitle: item.subtitle,
                                                    coordinate: item.coordinate,
                                                    osmValue: nil,
                                                    osmKey: nil
                                                )
                                            )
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
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(Color(red: 0.09, green: 0.10, blue: 0.12).opacity(0.96))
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
                                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            }
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(Color(red: 0.10, green: 0.11, blue: 0.13).opacity(0.95))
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
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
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
                                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                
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
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 2)
                    .shadow(color: Color.black.opacity(0.4), radius: 6, x: 0, y: 3)
                }
            }
            
            // ─── 4. Right Map Quick-Action Controls (All Essential Buttons) ──
            let isSearchOrPlaceActive = isOriginFocused || isDestFocused || focusedWaypointId != nil || !viewModel.searchResults.isEmpty || viewModel.selectedPlaceInfo != nil || !viewModel.searchQuery.isEmpty
            if viewModel.navState == .idle && !viewModel.isRoutePlannerExpanded && viewModel.selectedDestination == nil && !isSearchOrPlaceActive {
                HStack {
                    Spacer()
                    VStack(spacing: 10) {
                        // 1. Squad Beacon Quick-Access Button (Hidden for now per user request)
                        /*
                        PremiumMapButton(
                            icon: "person.3.fill",
                            isActive: squadManager.isInSquad
                        ) {
                            KTMHaptics.medium()
                            showSquadSheet = true
                        }
                        */
                        
                        // 2. Parked Bike Location Button
                        PremiumMapButton(
                            icon: "parkingsign.circle",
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

                        // 5b. Offline Maps Download Sheet
                        PremiumMapButton(
                            icon: "arrow.down.circle.fill",
                            isActive: showOfflineMapsSheet
                        ) {
                            KTMHaptics.light()
                            showOfflineMapsSheet = true
                        }
                        .sheet(isPresented: $showOfflineMapsSheet) {
                            OfflineMapsSheet(currentMapCenter: mapCenterCoordinate)
                        }
                        
                        // 6. Toggle Route Planner Expansion / Camera Mode
                        PremiumMapButton(
                            icon: "arrow.triangle.swap",
                            isActive: viewModel.isRoutePlannerExpanded
                        ) {
                            KTMHaptics.medium()
                            withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) {
                                viewModel.isRoutePlannerExpanded.toggle()
                            }
                        }
                        
                        // 7. Recenter to Current Location
                        PremiumMapButton(icon: "location.fill", isActive: false) {
                            KTMHaptics.light()
                            DeviceSensorProvider.shared.refreshTrackingState()
                            recenterTrigger += 1
                        }
                    }
                    .padding(.trailing, 16)
                    .padding(.top, (viewModel.routingErrorMessage != nil ? 64 : 0) + (viewModel.isPickingDestinationOnMap || viewModel.isPickingOriginOnMap ? 76 : (viewModel.isRoutePlannerExpanded ? (squadManager.isInSquad ? 220 : 170) : (squadManager.isInSquad ? 130 : 76))))
                    .animation(.spring(response: 0.38, dampingFraction: 0.8), value: viewModel.isRoutePlannerExpanded)
                    .animation(.spring(response: 0.38, dampingFraction: 0.8), value: viewModel.selectedDestinationTitle)
                    .animation(.spring(response: 0.38, dampingFraction: 0.8), value: viewModel.navState)
                    .animation(.spring(response: 0.38, dampingFraction: 0.8), value: squadManager.isInSquad)
                    .opacity((isOriginFocused || isDestFocused || focusedWaypointId != nil || !viewModel.searchResults.isEmpty) ? 0 : 1)
                }
                .transition(.asymmetric(
                    insertion: .scale(scale: 0.9).combined(with: .opacity),
                    removal: .scale(scale: 0.9).combined(with: .opacity)
                ))
            }
            
            // ─── 5. Bottom Floating Action Sheets ─────────────────────────
            VStack {
                Spacer()
                
                // Android-Style Pin Confirmation Card
                if viewModel.isPickingOriginOnMap || viewModel.isPickingDestinationOnMap {
                    let pinTargetTitle: String = {
                        if viewModel.isPickingOriginOnMap {
                            return KTMString("nav_set_start_pin")
                        } else if case .waypoint(_) = viewModel.activeSearchTarget {
                            return "SET STOP LOCATION"
                        } else {
                            return KTMString("nav_set_dest_pin")
                        }
                    }()
                    CenterPinConfirmationCard(
                        isOrigin: viewModel.isPickingOriginOnMap,
                        targetTitle: pinTargetTitle,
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
                
                // A) Place Details Bottom Card (Features 1, 3, 6)
                if let place = viewModel.selectedPlaceInfo, !viewModel.isPickingDestinationOnMap && !viewModel.isPickingOriginOnMap {
                    PlaceDetailsCardView(
                        place: place,
                        isNavigating: viewModel.navState != .idle,
                        onDirections: {
                            KTMHaptics.medium()
                            viewModel.previewDirectionsToPlace(place)
                        },
                        onStartNavigation: {
                            KTMHaptics.medium()
                            dismissKeyboard()
                            viewModel.startNavigationToPlace(place)
                            if squadManager.isInSquad {
                                squadManager.syncDestination(latitude: place.coordinate.latitude, longitude: place.coordinate.longitude, name: place.name)
                            }
                        },
                        onAddStop: {
                            KTMHaptics.medium()
                            viewModel.addPlaceAsWaypoint(place)
                        },
                        onClose: {
                            KTMHaptics.light()
                            viewModel.dismissPlaceInfo()
                        }
                    )
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }
                // B) Route Preview Bottom Card (Uber-style 2-Cut)
                else if viewModel.navState == .idle, let destTitle = viewModel.selectedDestinationTitle, !viewModel.isPickingDestinationOnMap && !viewModel.isPickingOriginOnMap {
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

// ─── Custom Vector Map Pin Shape ─────────────────────────────────────

struct ModernMapPinShape: Shape {
    func path(in rect: CGRect) -> Path {
        let path = CGMutablePath()
        let width = rect.width
        let radius = width / 2.0
        let center = CGPoint(x: rect.midX, y: rect.minY + radius)
        let tip = CGPoint(x: rect.midX, y: rect.maxY)
        let d = tip.y - center.y
        
        guard d > radius else {
            path.addEllipse(in: rect)
            return Path(path)
        }
        
        let sinTheta = radius / d
        let theta = asin(sinTheta)
        let rightAngle = CGFloat(Double.pi / 2 - theta)
        let leftAngle = CGFloat(Double.pi / 2 + theta)
        
        path.addArc(center: center, radius: radius, startAngle: rightAngle, endAngle: leftAngle, clockwise: true)
        path.addLine(to: tip)
        path.closeSubpath()
        return Path(path)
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
                // Ground shadow right where the needle meets the ground
                Ellipse()
                    .fill(Color.black.opacity(0.38))
                    .frame(width: 14, height: 6)
                
                // Sleek, perfectly concentric Vector Map Pin
                ZStack(alignment: .top) {
                    ModernMapPinShape()
                        .fill(
                            LinearGradient(
                                colors: [pinColor.opacity(0.95), pinColor],
                                startPoint: .top, endPoint: .bottom
                            )
                        )
                        .frame(width: 30, height: 42)
                        .shadow(color: Color.black.opacity(0.35), radius: 5, x: 0, y: 3)
                    
                    // Concentric white inner center dot
                    Circle()
                        .fill(Color.white)
                        .frame(width: 10, height: 10)
                        .padding(.top, 10)
                        .shadow(color: Color.black.opacity(0.2), radius: 1, x: 0, y: 1)
                }
                .frame(width: 30, height: 42)
                .offset(y: -21)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
        .allowsHitTesting(false)
    }
}

// ─── Android-Style Center Pin Confirmation Card ──────────────────────

struct CenterPinConfirmationCard: View {
    let isOrigin: Bool
    var targetTitle: String = ""
    let onConfirm: () -> Void
    let onCancel: () -> Void
    
    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill((isOrigin ? Color(red: 0.0, green: 0.82, blue: 0.95) : KTMColors.orange).opacity(0.18))
                        .frame(width: 38, height: 38)
                    Image(systemName: isOrigin ? "location.north.circle.fill" : "mappin.circle.fill")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundColor(isOrigin ? Color(red: 0.0, green: 0.82, blue: 0.95) : KTMColors.orange)
                }
                
                VStack(alignment: .leading, spacing: 2) {
                    Text(targetTitle.isEmpty ? (isOrigin ? KTMString("nav_set_start_pin") : KTMString("nav_set_dest_pin")) : targetTitle)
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
            
            // Confirm Button
            Button(action: onConfirm) {
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 15, weight: .bold))
                    Text(isOrigin ? KTMString("nav_confirm_start") : (targetTitle.contains("STOP") ? "CONFIRM STOP" : KTMString("nav_confirm_dest")))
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
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .shadow(color: (isOrigin ? Color(red: 0.0, green: 0.82, blue: 0.95) : KTMColors.orange).opacity(0.4), radius: 8, x: 0, y: 4)
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color(red: 0.08, green: 0.09, blue: 0.11).opacity(0.96))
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
    let onPickWaypointOnMap: (UUID) -> Void
    
    var body: some View {
        VStack(spacing: 8) {
            if viewModel.isRoutePlannerExpanded {
                // ─── Minimal, Ultra-Clean Route Planner Card ───
                VStack(spacing: 8) {
                    // Minimal Top Action Bar
                    HStack(alignment: .center) {
                        Text(KTMString("nav_route_planner"))
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(KTMColors.orange)
                            .tracking(0.8)
                        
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
                                HStack(spacing: 3) {
                                    Image(systemName: "plus.circle.fill")
                                        .font(.system(size: 10, weight: .bold))
                                    Text("STOP")
                                        .font(.system(size: 10, weight: .bold))
                                }
                                .foregroundColor(Color(red: 0.0, green: 0.82, blue: 0.95))
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(Color(red: 0.0, green: 0.82, blue: 0.95).opacity(0.14))
                                .clipShape(Capsule())
                            }
                        }
                        
                        // Swap Button (⇅)
                        Button(action: {
                            KTMHaptics.medium()
                            withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                                viewModel.swapOriginAndDestination()
                            }
                        }) {
                            Image(systemName: "arrow.up.arrow.down")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundColor(KTMColors.orange)
                                .padding(5)
                                .background(KTMColors.orange.opacity(0.14))
                                .clipShape(Circle())
                        }
                        
                        // Close / Minimize Button (✕)
                        Button(action: {
                            KTMHaptics.light()
                            withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) {
                                viewModel.isRoutePlannerExpanded = false
                                UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                            }
                        }) {
                            Image(systemName: "xmark")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundColor(Color.white.opacity(0.6))
                                .padding(5)
                                .background(Color.white.opacity(0.08))
                                .clipShape(Circle())
                        }
                    }
                    .padding(.bottom, 2)
                    
                    // 1. Origin (Start Point) Row — Minimal Capsule
                    HStack(spacing: 8) {
                        Circle()
                            .fill(Color(red: 0.0, green: 0.82, blue: 0.95))
                            .frame(width: 8, height: 8)
                        
                        TextField(KTMString("nav_current_location"), text: Binding(
                            get: { viewModel.selectedOrigin == nil ? (isOriginFocused ? viewModel.originSearchText : KTMString("nav_current_location")) : viewModel.selectedOriginTitle },
                            set: { viewModel.updateOriginSearchQuery($0) }
                        ))
                        .foregroundColor(viewModel.selectedOrigin == nil && !isOriginFocused ? Color.white.opacity(0.8) : Color(red: 0.0, green: 0.82, blue: 0.95))
                        .font(.system(size: 13, weight: .medium))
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
                                Image(systemName: "location.fill")
                                    .font(.system(size: 11))
                                    .foregroundColor(Color(red: 0.0, green: 0.82, blue: 0.95))
                                    .padding(4)
                            }
                        } else {
                            Button(action: onPickStartOnMap) {
                                Image(systemName: "mappin.and.ellipse")
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundColor(Color(red: 0.0, green: 0.82, blue: 0.95))
                                    .padding(4)
                            }
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(Color.white.opacity(0.05))
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    
                    // Waypoints List (Intermediate Stops)
                    ForEach(Array(viewModel.waypoints.enumerated()), id: \.element.id) { index, waypoint in
                        HStack(spacing: 8) {
                            Text("\(index + 1)")
                                .font(.system(size: 9, weight: .black))
                                .foregroundColor(.black)
                                .frame(width: 14, height: 14)
                                .background(Color(red: 0.0, green: 0.82, blue: 0.95))
                                .clipShape(Circle())
                            
                            TextField("Stop \(index + 1)...", text: Binding(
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
                            
                            // Pick waypoint on map button
                            Button(action: {
                                onPickWaypointOnMap(waypoint.id)
                            }) {
                                Image(systemName: "mappin.and.ellipse")
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundColor(Color(red: 0.0, green: 0.82, blue: 0.95))
                                    .padding(4)
                            }
                            
                            // Remove Stop button
                            Button(action: {
                                KTMHaptics.light()
                                withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) {
                                    viewModel.removeWaypoint(id: waypoint.id)
                                }
                            }) {
                                Image(systemName: "xmark")
                                    .foregroundColor(Color.white.opacity(0.4))
                                    .font(.system(size: 11, weight: .bold))
                                    .padding(4)
                            }
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(Color.white.opacity(0.05))
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    
                    // 3. Destination Row — Minimal Capsule
                    HStack(spacing: 8) {
                        Circle()
                            .fill(KTMColors.orange)
                            .frame(width: 8, height: 8)
                        
                        TextField(KTMString("nav_search_placeholder"), text: Binding(
                            get: { viewModel.destSearchText.isEmpty ? (viewModel.selectedDestinationTitle ?? "") : viewModel.destSearchText },
                            set: { viewModel.updateDestSearchQuery($0) }
                        ))
                        .foregroundColor(.white)
                        .font(.system(size: 13, weight: .medium))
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
                                    .foregroundColor(Color.white.opacity(0.35))
                                    .font(.system(size: 14))
                            }
                        }
                        
                        Button(action: onPickDestOnMap) {
                            Image(systemName: "mappin.and.ellipse")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundColor(KTMColors.orange)
                                .padding(4)
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(Color.white.opacity(0.05))
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .padding(12)
                .background(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(Color(red: 0.08, green: 0.09, blue: 0.12).opacity(0.96))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(Color.white.opacity(0.08), lineWidth: 1)
                )
                .padding(.horizontal, 16)
                .shadow(color: Color.black.opacity(0.4), radius: 10, x: 0, y: 5)
                .padding(.horizontal, 16)
                .shadow(color: Color.black.opacity(0.45), radius: 12, x: 0, y: 6)
            } else {
                // ─── Compact Search Capsule ───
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
                    
                    // Dismiss Keyboard Button
                    Button(action: onPaste) {
                        ZStack {
                            Circle()
                                .fill(Color.white.opacity(0.1))
                                .frame(width: 32, height: 32)
                            
                            Image(systemName: "keyboard.chevron.compact.down")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundColor(.white.opacity(0.85))
                        }
                    }
                    
                    // Route Planner Expand Button (when destination is set or stops exist)
                    if viewModel.selectedDestination != nil || !viewModel.waypoints.isEmpty {
                        Button(action: {
                            KTMHaptics.light()
                            withAnimation(.spring(response: 0.35, dampingFraction: 0.75)) {
                                viewModel.isRoutePlannerExpanded = true
                            }
                        }) {
                            ZStack {
                                Circle()
                                    .fill(Color.white.opacity(0.1))
                                    .frame(width: 32, height: 32)
                                
                                Image(systemName: "arrow.triangle.swap")
                                    .font(.system(size: 13, weight: .bold))
                                    .foregroundColor(KTMColors.orange)
                            }
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(
                    Capsule()
                        .fill(Color(red: 0.08, green: 0.09, blue: 0.12).opacity(0.94))
                )
                .overlay(
                    Capsule()
                        .stroke(Color.white.opacity(0.08), lineWidth: 1)
                )
                .shadow(color: Color.black.opacity(0.4), radius: 12, x: 0, y: 6)
                .padding(.horizontal, 16)
            }
        }
    }
}

// MARK: - Rich Place & POI Information Card (Features 1, 3, 6)

struct PlaceDetailsCardView: View {
    let place: PlaceInfo
    let isNavigating: Bool
    var onDirections: (() -> Void)? = nil
    let onStartNavigation: () -> Void
    let onAddStop: () -> Void
    let onClose: () -> Void
    
    @State private var showAllHours = false
    @State private var showAllReviews = false
    @State private var measuredHeight: CGFloat = 0
    
    private let cardBg = Color(red: 0.08, green: 0.09, blue: 0.11)
    private let maxCardHeight = UIScreen.main.bounds.height * 0.56
    
    var body: some View {
        Group {
            if measuredHeight > maxCardHeight {
                ScrollView(.vertical, showsIndicators: false) {
                    cardContent
                }
                .frame(height: maxCardHeight)
            } else {
                cardContent
                    .background(
                        GeometryReader { geo in
                            Color.clear
                                .onAppear { measuredHeight = geo.size.height }
                                .onChange(of: geo.size.height) { _, h in measuredHeight = h }
                        }
                    )
            }
        }
        .onChange(of: place.id) { _, _ in measuredHeight = 0 }
        .onChange(of: showAllHours) { _, expanded in if !expanded { measuredHeight = 0 } }
        .onChange(of: showAllReviews) { _, expanded in if !expanded { measuredHeight = 0 } }
        .background(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(cardBg.opacity(0.97))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(Color.white.opacity(0.10), lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(0.5), radius: 20, x: 0, y: 10)
        .padding(.horizontal, 16)
        .padding(.bottom, 114)
    }

    @ViewBuilder
    private var cardContent: some View {
        VStack(spacing: 12) {
                    // Drag Handle
                    Capsule()
                        .fill(Color.white.opacity(0.22))
                        .frame(width: 36, height: 4)

                    // ── Loading Spinner for enrichment ────────────────
                    if place.isLoadingDetails {
                        HStack(spacing: 8) {
                            ProgressView()
                                .progressViewStyle(CircularProgressViewStyle(tint: KTMColors.orange))
                                .scaleEffect(0.65)
                            Text("Fetching place details…")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundColor(Color.white.opacity(0.5))
                            Spacer()
                        }
                    }

                    // 1. Header: Place Name, Category, Stars & Dismiss
                    HStack(alignment: .top, spacing: 10) {
                        VStack(alignment: .leading, spacing: 5) {
                            Text(place.name)
                                .font(.system(size: 20, weight: .bold))
                                .foregroundColor(.white)
                                .lineLimit(2)

                            HStack(spacing: 6) {
                                // Category pill
                                HStack(spacing: 4) {
                                    Image(systemName: place.categoryIcon)
                                        .font(.system(size: 9, weight: .bold))
                                        .foregroundColor(KTMColors.orange)
                                    Text(place.categoryName)
                                        .font(.system(size: 10, weight: .semibold))
                                        .foregroundColor(Color.white.opacity(0.85))
                                }
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(Color.white.opacity(0.08))
                                .clipShape(Capsule())

                                // Rating pill
                                if let rating = place.rating {
                                    HStack(spacing: 3) {
                                        // Filled stars
                                        ForEach(0..<5) { i in
                                            Image(systemName: Double(i) + 0.5 < rating ? "star.fill" : (Double(i) < rating ? "star.leadinghalf.filled" : "star"))
                                                .font(.system(size: 8))
                                                .foregroundColor(.yellow)
                                        }
                                        Text(String(format: "%.1f", rating))
                                            .font(.system(size: 10, weight: .bold))
                                            .foregroundColor(.white)
                                        if let count = place.reviewCount {
                                            Text("(\(count))")
                                                .font(.system(size: 9))
                                                .foregroundColor(Color.white.opacity(0.55))
                                        }
                                    }
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .background(Color.yellow.opacity(0.12))
                                    .clipShape(Capsule())
                                }

                                // Price pill
                                if let price = place.priceText, !price.isEmpty {
                                    Text(price)
                                        .font(.system(size: 10, weight: .semibold))
                                        .foregroundColor(Color.white.opacity(0.7))
                                        .padding(.horizontal, 7)
                                        .padding(.vertical, 4)
                                        .background(Color.white.opacity(0.07))
                                        .clipShape(Capsule())
                                }
                            }
                        }
                        
                        Spacer()
                        
                        Button(action: onClose) {
                            Image(systemName: "xmark")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundColor(Color.white.opacity(0.7))
                                .frame(width: 30, height: 30)
                                .background(Color.white.opacity(0.10))
                                .clipShape(Circle())
                        }
                    }

                    // ── Editorial Summary ─────────────────────────────
                    if let summary = place.editorialSummary, !summary.isEmpty {
                        Text(summary)
                            .font(.system(size: 12, weight: .regular))
                            .foregroundColor(Color.white.opacity(0.7))
                            .lineLimit(3)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }

                    // ── Live Open / Closed Status ─────────────────────
                    if let status = place.statusDetail ?? place.openingHours, !status.isEmpty {
                        let isOpen = place.isOpenNow ?? true
                        Button(action: {
                            guard !place.weeklyHours.isEmpty else { return }
                            withAnimation(.easeInOut(duration: 0.2)) { showAllHours.toggle() }
                        }) {
                            HStack(spacing: 6) {
                                Circle()
                                    .fill(isOpen ? Color(red: 0.2, green: 0.85, blue: 0.4) : Color(red: 0.95, green: 0.3, blue: 0.3))
                                    .frame(width: 7, height: 7)
                                Text(status)
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundColor(isOpen ? Color(red: 0.2, green: 0.85, blue: 0.4) : Color(red: 0.95, green: 0.3, blue: 0.3))
                                    .lineLimit(1)
                                Spacer()
                                if !place.weeklyHours.isEmpty {
                                    Image(systemName: showAllHours ? "chevron.up" : "chevron.down")
                                        .font(.system(size: 10, weight: .bold))
                                        .foregroundColor(Color.white.opacity(0.5))
                                        .padding(4)
                                }
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }

                    // ── Weekly Hours (expandable) ─────────────────────
                    if showAllHours && !place.weeklyHours.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            ForEach(place.weeklyHours, id: \.self) { dayLine in
                                let parts = dayLine.split(separator: ":", maxSplits: 1)
                                HStack {
                                    Text(parts.first.map(String.init) ?? dayLine)
                                        .font(.system(size: 11, weight: .semibold))
                                        .foregroundColor(Color.white.opacity(0.85))
                                    Spacer()
                                    Text(parts.count > 1 ? String(parts[1]).trimmingCharacters(in: .whitespaces) : "")
                                        .font(.system(size: 11, weight: .medium))
                                        .foregroundColor(Color.white.opacity(0.6))
                                }
                            }
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.white.opacity(0.05))
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    
                    // ── ETA & Distance Row ────────────────────────────
                    if place.isLoadingETA {
                        HStack(spacing: 6) {
                            ProgressView()
                                .progressViewStyle(CircularProgressViewStyle(tint: KTMColors.orange))
                                .scaleEffect(0.7)
                            Text("Calculating route…")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundColor(Color.white.opacity(0.6))
                            Spacer()
                        }
                    } else if let dist = place.formattedDistance, let time = place.formattedTravelTime {
                        HStack(spacing: 8) {
                            HStack(spacing: 5) {
                                Image(systemName: "location.fill")
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundColor(KTMColors.orange)
                                Text(dist)
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundColor(.white)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(Color.white.opacity(0.08))
                            .clipShape(Capsule())
                            
                            HStack(spacing: 5) {
                                Image(systemName: "clock.fill")
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundColor(KTMColors.orange)
                                Text(time)
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundColor(.white)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(Color.white.opacity(0.08))
                            .clipShape(Capsule())
                            
                            Spacer()
                        }
                    }
                    
                    // ── Full Address ──────────────────────────────────
                    if !place.address.isEmpty {
                        HStack(alignment: .top, spacing: 6) {
                            Image(systemName: "mappin.and.ellipse")
                                .font(.system(size: 11))
                                .foregroundColor(Color.white.opacity(0.5))
                                .padding(.top, 2)
                            Text(place.address)
                                .font(.system(size: 12, weight: .regular))
                                .foregroundColor(Color.white.opacity(0.72))
                                .lineLimit(2)
                            Spacer()
                        }
                    }
                    
                    // ── Quick Info Pills (Call, Website) ───────────────
                    if place.phoneCallUrl != nil || place.url != nil {
                        HStack(spacing: 8) {
                            if let phoneUrl = place.phoneCallUrl {
                                Button(action: {
                                    KTMHaptics.medium()
                                    UIApplication.shared.open(phoneUrl)
                                }) {
                                    HStack(spacing: 5) {
                                        Image(systemName: "phone.fill")
                                            .font(.system(size: 11, weight: .bold))
                                        Text("Call")
                                            .font(.system(size: 12, weight: .semibold))
                                    }
                                    .foregroundColor(KTMColors.orange)
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 7)
                                    .background(KTMColors.orange.opacity(0.15))
                                    .overlay(
                                        Capsule().stroke(KTMColors.orange.opacity(0.35), lineWidth: 1)
                                    )
                                    .clipShape(Capsule())
                                }
                            }

                            if let webUrl = place.url {
                                Button(action: {
                                    KTMHaptics.light()
                                    UIApplication.shared.open(webUrl)
                                }) {
                                    HStack(spacing: 5) {
                                        Image(systemName: "safari")
                                            .font(.system(size: 11, weight: .bold))
                                        Text("Website")
                                            .font(.system(size: 12, weight: .semibold))
                                    }
                                    .foregroundColor(.white.opacity(0.9))
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 7)
                                    .background(Color.white.opacity(0.10))
                                    .clipShape(Capsule())
                                }
                            }

                            Spacer()
                        }
                    }

                    // ── Customer Reviews Section ──────────────────────
                    if !place.reviews.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Image(systemName: "text.quote")
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundColor(KTMColors.orange)
                                Text("Reviews")
                                    .font(.system(size: 13, weight: .bold))
                                    .foregroundColor(.white)
                                Spacer()
                                if place.reviews.count > 2 {
                                    Button(action: { withAnimation(.easeInOut(duration: 0.2)) { showAllReviews.toggle() } }) {
                                        Text(showAllReviews ? "Show less" : "See all \(place.reviews.count)")
                                            .font(.system(size: 11, weight: .semibold))
                                            .foregroundColor(KTMColors.orange)
                                    }
                                }
                            }

                            let visibleReviews = showAllReviews ? Array(place.reviews.prefix(10)) : Array(place.reviews.prefix(2))
                            ForEach(visibleReviews) { review in
                                VStack(alignment: .leading, spacing: 4) {
                                    HStack(spacing: 6) {
                                        // Author initial avatar
                                        Text(String(review.author.prefix(1)).uppercased())
                                            .font(.system(size: 10, weight: .bold))
                                            .foregroundColor(.black)
                                            .frame(width: 22, height: 22)
                                            .background(KTMColors.orange.opacity(0.85))
                                            .clipShape(Circle())
                                        
                                        VStack(alignment: .leading, spacing: 1) {
                                            Text(review.author)
                                                .font(.system(size: 11, weight: .semibold))
                                                .foregroundColor(.white)
                                                .lineLimit(1)
                                            HStack(spacing: 2) {
                                                ForEach(0..<5) { i in
                                                    Image(systemName: i < review.rating ? "star.fill" : "star")
                                                        .font(.system(size: 7))
                                                        .foregroundColor(.yellow)
                                                }
                                                if let time = review.relativeTime {
                                                    Text("· \(time)")
                                                        .font(.system(size: 9))
                                                        .foregroundColor(Color.white.opacity(0.4))
                                                }
                                            }
                                        }
                                    }
                                    if let text = review.text, !text.isEmpty {
                                        Text(text)
                                            .font(.system(size: 11, weight: .regular))
                                            .foregroundColor(Color.white.opacity(0.65))
                                            .lineLimit(3)
                                    }
                                }
                                .padding(10)
                                .background(Color.white.opacity(0.04))
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            }
                        }
                    }
                    
                    Divider()
                        .background(Color.white.opacity(0.1))
                    
                    // ── Primary Bottom Action Buttons ─────────────────
                    HStack(spacing: 8) {
                        if let onDirections = onDirections, !isNavigating {
                            Button(action: onDirections) {
                                HStack(spacing: 5) {
                                    Image(systemName: "arrow.triangle.turn.up.right.diamond.fill")
                                        .font(.system(size: 12, weight: .bold))
                                    Text("Directions")
                                        .font(.system(size: 12, weight: .bold))
                                        .lineLimit(1)
                                }
                                .foregroundColor(.white)
                                .padding(.horizontal, 14)
                                .frame(height: 44)
                                .background(Color.white.opacity(0.14))
                                .clipShape(Capsule())
                            }
                            .fixedSize(horizontal: true, vertical: false)
                        }

                        Button(action: onAddStop) {
                            HStack(spacing: 5) {
                                Image(systemName: "plus.circle.fill")
                                    .font(.system(size: 12, weight: .bold))
                                Text("Stop")
                                    .font(.system(size: 12, weight: .bold))
                                    .lineLimit(1)
                            }
                            .foregroundColor(.white)
                            .padding(.horizontal, 14)
                            .frame(height: 44)
                            .background(Color.white.opacity(0.12))
                            .clipShape(Capsule())
                        }
                        .fixedSize(horizontal: true, vertical: false)
                        
                        Button(action: onStartNavigation) {
                            HStack(spacing: 6) {
                                Image(systemName: "location.north.fill")
                                    .font(.system(size: 13, weight: .bold))
                                Text(isNavigating ? "Reroute" : "Ride Here")
                                    .font(.system(size: 14, weight: .bold))
                                    .lineLimit(1)
                            }
                            .foregroundColor(KTMColors.black)
                            .frame(maxWidth: .infinity)
                            .frame(height: 44)
                            .background(KTMColors.orange)
                            .clipShape(Capsule())
                            .shadow(color: KTMColors.orange.opacity(0.35), radius: 8, x: 0, y: 3)
                        }
                    }
                }
                .padding(18)
    }
}

// ─── Minimal, Balanced Route Preview Bottom Card ────────────────────────────

struct RoutePreviewBottomCard: View {
    @ObservedObject var viewModel: NavigationViewModel
    let destTitle: String
    let onStart: () -> Void
    let onClear: () -> Void
    
    var body: some View {
        VStack(spacing: 12) {
            // Origin & Destination in a unified, balanced route leg
            VStack(spacing: 8) {
                // Origin Row
                HStack(spacing: 8) {
                    Circle()
                        .fill(Color(red: 0.0, green: 0.82, blue: 0.95))
                        .frame(width: 8, height: 8)
                    Text(viewModel.selectedOriginTitle)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(Color.white.opacity(0.85))
                        .lineLimit(1)
                    Spacer()
                }
                
                // Intermediate Waypoints
                if !viewModel.waypoints.isEmpty {
                    VStack(spacing: 6) {
                        ForEach(Array(viewModel.waypoints.enumerated()), id: \.element.id) { idx, stop in
                            HStack(spacing: 8) {
                                Text("\(idx + 1)")
                                    .font(.system(size: 8, weight: .black))
                                    .foregroundColor(.black)
                                    .frame(width: 14, height: 14)
                                    .background(Color(red: 0.0, green: 0.82, blue: 0.95))
                                    .clipShape(Circle())
                                
                                Text(stop.title.isEmpty ? "Stop \(idx + 1)" : stop.title)
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundColor(Color.white.opacity(0.85))
                                    .lineLimit(1)
                                Spacer()
                            }
                        }
                    }
                }
                
                // Destination Row
                HStack(spacing: 8) {
                    Circle()
                        .fill(KTMColors.orange)
                        .frame(width: 8, height: 8)
                    Text(destTitle)
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(.white)
                        .lineLimit(1)
                    Spacer()
                    
                    Button(action: onClear) {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 18))
                            .foregroundColor(Color.white.opacity(0.35))
                    }
                }
            }
            .padding(.horizontal, 4)
            
            // Alternate Routes Selector (when multiple routes available)
            if viewModel.availableRoutes.count > 1 {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(Array(viewModel.availableRoutes.enumerated()), id: \.offset) { idx, route in
                            let isSelected = (viewModel.selectedRouteIndex == idx)
                            Button(action: {
                                KTMHaptics.medium()
                                viewModel.selectRoute(at: idx)
                            }) {
                                HStack(spacing: 6) {
                                    Text("#\(idx + 1)")
                                        .font(.system(size: 9, weight: .black))
                                        .foregroundColor(isSelected ? .black : KTMColors.orange)
                                        .padding(.horizontal, 5)
                                        .padding(.vertical, 2)
                                        .background(isSelected ? KTMColors.orange : KTMColors.orange.opacity(0.18))
                                        .clipShape(Capsule())
                                    
                                    Text(UnitFormatter.formatDuration(seconds: Int(route.expectedTravelTime)))
                                        .font(.system(size: 11, weight: .bold))
                                        .foregroundColor(isSelected ? .white : Color.white.opacity(0.75))
                                    
                                    Text("•")
                                        .font(.system(size: 8))
                                        .foregroundColor(Color.white.opacity(0.3))
                                    
                                    Text(UnitFormatter.formatDistance(meters: Int(route.distance)))
                                        .font(.system(size: 11, weight: .medium))
                                        .foregroundColor(Color.white.opacity(0.55))
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .fill(isSelected ? KTMColors.orange.opacity(0.16) : Color.white.opacity(0.05))
                                )
                            }
                        }
                    }
                    .padding(.vertical, 2)
                }
            } else if viewModel.routePreviewDistanceMeters > 0 {
                // Compact Distance & Duration Badges
                HStack(spacing: 8) {
                    HStack(spacing: 5) {
                        Image(systemName: "arrow.triangle.swap")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundColor(KTMColors.orange)
                        Text(UnitFormatter.formatDistance(meters: viewModel.routePreviewDistanceMeters))
                            .font(.system(size: 12, weight: .bold))
                            .foregroundColor(.white)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(Color.white.opacity(0.06))
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    
                    HStack(spacing: 5) {
                        Image(systemName: "clock.fill")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundColor(KTMColors.orange)
                        Text(UnitFormatter.formatDuration(seconds: viewModel.routePreviewDurationSeconds))
                            .font(.system(size: 12, weight: .bold))
                            .foregroundColor(.white)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(Color.white.opacity(0.06))
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    
                    Spacer()
                }
            }
            
            // Start Navigation Button
            Button(action: onStart) {
                HStack(spacing: 6) {
                    Image(systemName: "location.fill")
                        .font(.system(size: 14, weight: .bold))
                    Text(viewModel.selectedOrigin == nil ? KTMString("nav_start_navigation") : KTMString("nav_navigate_dest"))
                        .font(.system(size: 13, weight: .bold))
                        .tracking(0.5)
                }
                .foregroundColor(.black)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(
                    LinearGradient(
                        colors: [KTMColors.orange, Color(red: 1.0, green: 0.35, blue: 0.0)],
                        startPoint: .leading, endPoint: .trailing
                    )
                )
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .shadow(color: KTMColors.orange.opacity(0.35), radius: 6, x: 0, y: 3)
            }
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color(red: 0.08, green: 0.09, blue: 0.12).opacity(0.96))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(Color.white.opacity(0.08), lineWidth: 1)
        )
        .padding(.horizontal, 16)
        .padding(.bottom, 114)
        .shadow(color: Color.black.opacity(0.45), radius: 14, x: 0, y: 7)
        .transition(.asymmetric(
            insertion: .opacity.combined(with: .offset(y: 20)).combined(with: .scale(scale: 0.97)),
            removal: .opacity.combined(with: .offset(y: 20)).combined(with: .scale(scale: 0.97))
        ))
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
        HStack(spacing: 12) {
            // High-contrast 2024 TFT White Turn Arrow
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color(red: 0.12, green: 0.13, blue: 0.16))
                    .frame(width: 48, height: 48)
                
                Image(systemName: update.turnIcon.sfSymbolName)
                    .font(.system(size: 26, weight: .black))
                    .foregroundColor(.white)
            }
            
            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(UnitFormatter.formatDistance(meters: update.distanceToTurnMeters))
                        .font(KTMFonts.titleLarge(size: 19))
                        .foregroundColor(KTMColors.orange)
                    
                    Text(cleanInstruction(update.turnInstruction).uppercased())
                        .font(KTMFonts.blender(.bold, size: 13))
                        .foregroundColor(.white)
                        .lineLimit(1)
                }
                
                let extra = update.turnExtraInfo
                let instruction = cleanInstruction(update.turnInstruction)
                if !extra.isEmpty &&
                   extra != "KTM Motorcycle Route" &&
                   extra != "KTM Navigation" &&
                   !instruction.localizedCaseInsensitiveContains(extra) {
                    Text(extra)
                        .font(KTMFonts.blender(.book, size: 11.5))
                        .foregroundColor(Color.white.opacity(0.75))
                        .lineLimit(1)
                }
            }
            
            Spacer()
            
            Button(action: onStop) {
                ZStack {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color(red: 0.15, green: 0.16, blue: 0.18))
                        .frame(width: 36, height: 36)
                    
                    Image(systemName: "xmark")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(Color.white.opacity(0.75))
                }
            }
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color(red: 0.08, green: 0.09, blue: 0.12))
        )
        .shadow(color: Color.black.opacity(0.55), radius: 12, x: 0, y: 6)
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
        HStack(alignment: .center, spacing: 0) {
            NavStatCell(
                label: KTMString("nav_remaining"),
                value: UnitFormatter.formatDistance(meters: update.remainingDistanceMeters),
                icon: "arrow.triangle.swap",
                accentValue: true
            )
            
            // Thin vertical rule
            Rectangle()
                .fill(Color.white.opacity(0.12))
                .frame(width: 0.5, height: 36)
            
            NavStatCell(
                label: KTMString("nav_eta"),
                value: UnitFormatter.formatEta(minutes: update.etaMinutes),
                icon: "clock.fill",
                accentValue: false
            )
            
            Rectangle()
                .fill(Color.white.opacity(0.12))
                .frame(width: 0.5, height: 36)
            
            NavStatCell(
                label: KTMString("nav_speed"),
                value: "\(speedKmh)",
                unit: KTMString("nav_speed_unit"),
                icon: "gauge.with.needle.fill",
                accentValue: false
            )
        }
        .padding(.vertical, 12)
        .background(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(Color(red: 0.08, green: 0.09, blue: 0.12))
        )
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .shadow(color: Color.black.opacity(0.5), radius: 18, x: 0, y: 8)
        .padding(.horizontal, 16)
        .padding(.bottom, 114)
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }
}

// ─── Individual Navigation Stat Cell ─────────────────────────────────

private struct NavStatCell: View {
    let label: String
    let value: String
    var unit: String? = nil
    let icon: String
    var accentValue: Bool = false
    
    var body: some View {
        VStack(alignment: .center, spacing: 4) {
            // Label row: tiny icon + uppercase label
            HStack(spacing: 3) {
                Image(systemName: icon)
                    .font(.system(size: 8, weight: .bold))
                    .foregroundColor(KTMColors.orange)
                Text(label.uppercased())
                    .font(KTMFonts.blender(.bold, size: 9))
                    .foregroundColor(Color.white.opacity(0.45))
                    .tracking(0.9)
            }
            
            // Value row
            if let unit = unit {
                HStack(alignment: .lastTextBaseline, spacing: 3) {
                    Text(value)
                        .font(KTMFonts.blender(.heavy, size: 22))
                        .foregroundColor(accentValue ? KTMColors.orange : .white)
                        .minimumScaleFactor(0.75)
                        .lineLimit(1)
                    Text(unit)
                        .font(KTMFonts.blender(.book, size: 11))
                        .foregroundColor(Color.white.opacity(0.5))
                }
            } else {
                Text(value)
                    .font(KTMFonts.blender(.heavy, size: 22))
                    .foregroundColor(accentValue ? KTMColors.orange : .white)
                    .minimumScaleFactor(0.75)
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 4)
    }
}

// ─── Premium Map Action Button ───────────────────────────────────────

struct PremiumMapButton: View {
    let icon: String
    let isActive: Bool
    let action: () -> Void
    
    var body: some View {
        Button(action: {
            KTMHaptics.light()
            action()
        }) {
            ZStack {
                // Solid dark obsidian circle (identical across all buttons, prevents map bleed)
                Circle()
                    .fill(Color(red: 0.08, green: 0.09, blue: 0.12).opacity(0.94))
                    .frame(width: 44, height: 44)
                
                // Subtle active warm tint over the dark base
                if isActive {
                    Circle()
                        .fill(KTMColors.orange.opacity(0.16))
                        .frame(width: 44, height: 44)
                }

                Circle()
                    .stroke(isActive ? KTMColors.orange.opacity(0.45) : Color.white.opacity(0.1), lineWidth: 1)
                    .frame(width: 44, height: 44)
                
                Image(systemName: icon)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundColor(isActive ? KTMColors.orange : .white)
            }
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .shadow(color: Color.black.opacity(0.35), radius: 6, x: 0, y: 2)
        }
        .buttonStyle(KTMTactileButtonStyle())
    }
}

// ─── Clean Nav Stat Box ──────────────────────────────────────────────

struct StatBox: View {
    let label: String
    let value: String
    let icon: String
    
    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 8.5, weight: .bold))
                    .foregroundColor(KTMColors.orange)
                Text(label.uppercased())
                    .font(KTMFonts.tftHeader(size: 8.5))
                    .foregroundColor(Color.white.opacity(0.55))
            }
            
            Text(value)
                .font(.system(size: 14, weight: .bold, design: .monospaced))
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
    let result: PhotonSearchResult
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
