import SwiftUI
import MapKit

struct NavigationTabView: View {
    @StateObject private var viewModel = NavigationViewModel()
    @State private var searchQuery = ""
    @State private var isSearching = false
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
                .padding(.bottom, 16)
                
                // Divider line
                Rectangle()
                    .fill(
                        LinearGradient(
                            colors: [.clear, KTMColors.surfaceHighlight, .clear],
                            startPoint: .leading, endPoint: .trailing
                        )
                    )
                    .frame(height: 1)
                
                if viewModel.navState == .idle {
                    // ─── IDLE STATE (Search and Simulator) ─────────────────────
                    ScrollView {
                        VStack(spacing: 24) {
                            // Search bar
                            HStack {
                                Image(systemName: "magnifyingglass")
                                    .foregroundColor(KTMColors.textSecondary)
                                TextField("Search destination...", text: $searchQuery)
                                    .foregroundColor(KTMColors.textPrimary)
                                    .onChange(of: searchQuery) { newValue in
                                        isSearching = !newValue.isEmpty
                                        viewModel.updateSearchQuery(newValue)
                                    }
                            }
                            .padding()
                            .background(KTMColors.darkGray)
                            .clipShape(KTMCutCornerShape(cutSize: 6))
                            .overlay(
                                KTMCutCornerShape(cutSize: 6)
                                    .stroke(KTMColors.surfaceHighlight, lineWidth: 1)
                            )
                            
                            if isSearching {
                                // Search Results list
                                LazyVStack(alignment: .leading, spacing: 14) {
                                    ForEach(viewModel.searchResults, id: \.self) { result in
                                        Button(action: {
                                            searchQuery = result.title
                                            isSearching = false
                                            viewModel.selectSearchResult(result)
                                        }) {
                                            VStack(alignment: .leading, spacing: 4) {
                                                Text(result.title)
                                                    .font(KTMFonts.bodyBold(size: 15))
                                                    .foregroundColor(KTMColors.textPrimary)
                                                Text(result.subtitle)
                                                    .font(KTMFonts.bodyRegular(size: 12))
                                                    .foregroundColor(KTMColors.textSecondary)
                                            }
                                            .padding(.vertical, 4)
                                        }
                                        Divider()
                                            .background(KTMColors.surfaceHighlight)
                                    }
                                }
                                .padding(.all, 8)
                            } else {
                                // Empty state icon & buttons
                                Spacer().frame(height: 48)
                                
                                ZStack {
                                    KTMCutCornerShape(cutSize: 12, topLeading: false, topTrailing: true, bottomLeading: true, bottomTrailing: false)
                                        .stroke(KTMColors.orange.opacity(0.3), lineWidth: 2)
                                        .background(KTMCutCornerShape(cutSize: 12, topLeading: false, topTrailing: true, bottomLeading: true, bottomTrailing: false).fill(KTMColors.orange.opacity(0.1)))
                                        .frame(width: 90, height: 90)
                                    
                                    Image(systemName: "location.fill")
                                        .font(.system(size: 44))
                                        .foregroundColor(KTMColors.orange)
                                }
                                
                                Text("NO ACTIVE ROUTE")
                                    .font(KTMFonts.titleLarge(size: 18))
                                    .foregroundColor(KTMColors.textPrimary)
                                    .tracking(2.0)
                                
                                Text("Search destination above or start a simulated route to test TFT dashboard streaming.")
                                    .font(KTMFonts.bodyRegular(size: 14))
                                    .foregroundColor(KTMColors.textSecondary)
                                    .multilineTextAlignment(.center)
                                    .padding(.horizontal, 32)
                                    .lineSpacing(4)
                                
                                Spacer().frame(height: 16)
                                
                                KTMButton(text: "RUN TFT SIMULATOR", icon: "play.fill", outlined: true) {
                                    viewModel.startSimulation()
                                }
                            }
                        }
                        .padding(.all, 24)
                    }
                    
                } else {
                    // ─── ACTIVE NAVIGATION HUD ─────────────────────────────────
                    ZStack {
                        if let update = viewModel.currentUpdate {
                            VStack(spacing: 0) {
                                Spacer()
                                
                                // Turn Symbol Icon Box
                                ZStack {
                                    KTMCutCornerShape(cutSize: 16, topLeading: false, topTrailing: true, bottomLeading: true, bottomTrailing: false)
                                        .fill(KTMColors.orange)
                                        .frame(width: 130, height: 130)
                                    
                                    Image(systemName: update.turnIcon.sfSymbolName)
                                        .font(.system(size: 64, weight: .black))
                                        .foregroundColor(KTMColors.black)
                                }
                                .padding(.bottom, 24)
                                
                                // Distance Text
                                Text(formatDistance(meters: update.distanceToTurnMeters))
                                    .font(.system(size: 56, weight: .black))
                                    .foregroundColor(KTMColors.textPrimary)
                                    .tracking(-1)
                                
                                Spacer().frame(height: 12)
                                
                                // Instruction Text
                                Text(update.turnInstruction.uppercased())
                                    .font(KTMFonts.titleLarge(size: 20))
                                    .foregroundColor(KTMColors.orange)
                                    .multilineTextAlignment(.center)
                                    .lineLimit(3)
                                    .padding(.horizontal, 32)
                                
                                Spacer()
                                
                                // Technical divider line
                                Rectangle()
                                    .fill(KTMColors.orange)
                                    .frame(height: 2)
                                
                                // Trip Info bottom panel card
                                VStack(spacing: 16) {
                                    HStack(spacing: 12) {
                                        NavStatItem(iconName: "clock.fill", label: "ETA", value: "\(update.etaMinutes) MIN")
                                        
                                        Spacer()
                                        Divider().background(KTMColors.surfaceHighlight).frame(height: 36)
                                        Spacer()
                                        
                                        let remainingStr = formatDistance(meters: update.remainingDistanceMeters)
                                        NavStatItem(iconName: "arrow.triangle.turn.up.right.diamond.fill", label: "LEFT", value: remainingStr)
                                        
                                        Spacer()
                                        Divider().background(KTMColors.surfaceHighlight).frame(height: 36)
                                        Spacer()
                                        
                                        NavStatItem(iconName: "map.fill", label: "VIA", value: preferredNavName)
                                    }
                                    .padding(.horizontal, 16)
                                    .padding(.vertical, 16)
                                    .background(KTMColors.darkGray)
                                    .clipShape(KTMCutCornerShape(cutSize: 12, topLeading: false, topTrailing: true, bottomLeading: true, bottomTrailing: false))
                                    .overlay(
                                        KTMCutCornerShape(cutSize: 12, topLeading: false, topTrailing: true, bottomLeading: true, bottomTrailing: false)
                                            .stroke(KTMColors.surfaceHighlight, lineWidth: 1)
                                    )
                                    
                                    KTMButton(text: "STOP NAVIGATION", icon: "stop.fill") {
                                        viewModel.stopNavigation()
                                    }
                                }
                                .padding(.all, 24)
                                .background(KTMColors.darkGray)
                            }
                        } else {
                            VStack(spacing: 12) {
                                ProgressView()
                                    .tint(KTMColors.orange)
                                    .scaleEffect(1.5)
                                Text("Preparing route...")
                                    .font(KTMFonts.bodyRegular(size: 14))
                                    .foregroundColor(KTMColors.textSecondary)
                            }
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                        }
                    }
                }
            }
        }
    }
    
    // Sub-component for nav stats items
    @ViewBuilder
    private func NavStatItem(iconName: String, label: String, value: String) -> some View {
        VStack(spacing: 4) {
            Image(systemName: iconName)
                .foregroundColor(KTMColors.orange)
                .font(.system(size: 16))
            
            Text(value)
                .font(KTMFonts.titleLarge(size: 15))
                .foregroundColor(KTMColors.textPrimary)
            
            Text(label)
                .font(KTMFonts.labelSmall(size: 9))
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
        if viewModel.currentUpdate?.turnInstruction.contains("Simulated") == true || searchQuery.contains("Simulation") {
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
