import SwiftUI
import CoreImage.CIFilterBuiltins
import AVFoundation

public struct SquadBottomSheet: View {
    @ObservedObject var viewModel: SquadViewModel
    @ObservedObject private var langManager = LanguageManager.shared
    let onDismiss: () -> Void
    var onNavigateToMember: ((SquadMember) -> Void)? = nil
    
    @State private var selectedTab: Int = 0
    @State private var squadNameInput: String = "KTM Squad Ride"
    @State private var joinCodeInput: String = ""
    @State private var displayNameInput: String = ""
    @State private var selectedBikeModel: String = ""
    @State private var selectedColorHex: String = "#FF6600"
    @State private var isShowingShareSheet: Bool = false
    @State private var shareText: String = ""
    @State private var isCopiedAlert: Bool = false
    @State private var isShowingQrModal: Bool = false
    @State private var isShowingScannerSheet: Bool = false
    @State private var selectedMemberForAction: SquadMember? = nil
    
    private var isNameValid: Bool {
        !displayNameInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
    
    public init(
        viewModel: SquadViewModel,
        onDismiss: @escaping () -> Void,
        onNavigateToMember: ((SquadMember) -> Void)? = nil
    ) {
        self.viewModel = viewModel
        self.onDismiss = onDismiss
        self.onNavigateToMember = onNavigateToMember
    }
    
    public var body: some View {
        ZStack {
            KTMColors.black.edgesIgnoringSafeArea(.all)
            
            VStack(spacing: 0) {
                // Drag handle
                Capsule()
                    .fill(KTMColors.surfaceHighlight)
                    .frame(width: 36, height: 4)
                    .padding(.top, 10)
                    .padding(.bottom, 12)
                
                // Header Bar (2-Cut styling)
                HStack(spacing: 12) {
                    ZStack {
                        KTMCutCornerShape(cutSize: 8, topLeading: false, topTrailing: true, bottomLeading: true, bottomTrailing: false)
                            .fill(KTMColors.orange.opacity(0.18))
                            .frame(width: 40, height: 40)
                        
                        Image(systemName: "person.3.fill")
                            .font(.system(size: 18, weight: .bold))
                            .foregroundColor(KTMColors.orange)
                    }
                    
                    VStack(alignment: .leading, spacing: 2) {
                        Text(viewModel.isInSquad ? (viewModel.currentSquad?.name.uppercased() ?? KTMString("squad_ride_title")) : KTMString("squad_title"))
                            .font(KTMFonts.titleLarge(size: 17))
                            .foregroundColor(.white)
                            .tracking(0.8)
                        
                        HStack(spacing: 5) {
                            if viewModel.isInSquad {
                                PulsingBadge(color: KTMColors.success)
                                Text("\(viewModel.squadMembers.count) \(viewModel.squadMembers.count == 1 ? KTMString("squad_rider_connected_single") : KTMString("squad_riders_connected"))")
                                    .font(KTMFonts.labelSmall(size: 10))
                                    .foregroundColor(KTMColors.success)
                            } else {
                                Text(KTMString("squad_sub_header"))
                                    .font(KTMFonts.labelSmall(size: 10))
                                    .foregroundColor(KTMColors.textSecondary)
                            }
                        }
                    }
                    
                    Spacer()
                    
                    HStack(spacing: 8) {
                        Button(action: {
                            KTMHaptics.light()
                            viewModel.toggleSquadSound()
                        }) {
                            Image(systemName: viewModel.isSoundEnabled ? "speaker.wave.2.fill" : "speaker.slash.fill")
                                .font(.system(size: 16, weight: .bold))
                                .foregroundColor(viewModel.isSoundEnabled ? KTMColors.orange : KTMColors.textSecondary)
                                .frame(width: 34, height: 34)
                                .background(viewModel.isSoundEnabled ? KTMColors.orange.opacity(0.15) : KTMColors.surfaceElevated)
                                .clipShape(Circle())
                        }
                        .accessibilityLabel(viewModel.isSoundEnabled ? "Squad audio active" : "Squad audio muted")
                        .accessibilityHint("Double tap to toggle independent squad audio")
                        
                        Button(action: {
                            KTMHaptics.light()
                            onDismiss()
                        }) {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 22))
                                .foregroundColor(Color.white.opacity(0.4))
                        }
                        .accessibilityLabel("Close squad sheet")
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 14)
                
                Divider().background(KTMColors.surfaceHighlight)
                
                ScrollView {
                    VStack(spacing: 16) {
                        // Error Banner (2-Cut styling)
                        if let error = viewModel.errorMessage {
                            HStack {
                                Image(systemName: "exclamationmark.triangle.fill")
                                    .foregroundColor(KTMColors.error)
                                Text(error)
                                    .font(KTMFonts.bodyRegular(size: 11))
                                    .foregroundColor(Color(red: 1.0, green: 0.6, blue: 0.6))
                                Spacer()
                                Button(KTMString("btn_dismiss")) {
                                    viewModel.clearError()
                                }
                                .font(KTMFonts.labelSmall(size: 10))
                                .foregroundColor(.white)
                            }
                            .padding(12)
                            .background(KTMColors.error.opacity(0.15))
                            .clipShape(KTMCutCornerShape(cutSize: 8))
                            .overlay(
                                KTMCutCornerShape(cutSize: 8)
                                    .stroke(KTMColors.error.opacity(0.6), lineWidth: 1)
                            )
                        }
                        
                        if !viewModel.isInSquad {
                            // ─── LOBBY VIEW: Profile + Create/Join Tabs ─────────────────
                            RiderProfileCard
                            
                            LobbyTabs
                            
                            if selectedTab == 0 {
                                CreateSquadSection
                            } else {
                                JoinSquadSection
                            }
                            
                            SquadAudioSettingsCard
                        } else if let squad = viewModel.currentSquad {
                            // ─── ACTIVE SQUAD VIEW: Code Card + Radar + Actions ─────────
                            ActiveSquadView(squad: squad)
                        }
                    }
                    .padding(20)
                }
            }
        }
        .onAppear {
            displayNameInput = viewModel.getDisplayName()
            selectedBikeModel = viewModel.getBikeModel()
            selectedColorHex = viewModel.getRiderColor()
        }
        .sheet(isPresented: $isShowingQrModal) {
            if let squad = viewModel.currentSquad {
                SquadQrCodeSheet(code: squad.code, squadName: squad.name)
            }
        }
        .sheet(isPresented: $isShowingScannerSheet) {
            SquadQrScannerSheet { scannedCode in
                isShowingScannerSheet = false
                joinCodeInput = scannedCode
                viewModel.joinSquad(
                    code: scannedCode,
                    customName: displayNameInput,
                    customBike: selectedBikeModel
                )
            }
        }
        .confirmationDialog(
            "\(KTMString("squad_manage_rider_title")): \(selectedMemberForAction?.name ?? "")",
            isPresented: Binding(
                get: { selectedMemberForAction != nil },
                set: { if !$0 { selectedMemberForAction = nil } }
            ),
            titleVisibility: .visible
        ) {
            if let member = selectedMemberForAction {
                Button(KTMString("squad_make_leader")) {
                    viewModel.transferLeadership(newLeaderId: member.id)
                    selectedMemberForAction = nil
                }
                
                let isSweeper = viewModel.currentSquad?.sweeperId == member.id
                Button(isSweeper ? KTMString("squad_remove_sweeper") : KTMString("squad_assign_sweeper")) {
                    viewModel.toggleSweeper(memberId: member.id)
                    selectedMemberForAction = nil
                }
                
                Button(KTMString("squad_focus_map")) {
                    onNavigateToMember?(member)
                    selectedMemberForAction = nil
                    onDismiss()
                }
                
                Button(KTMString("squad_remove_member"), role: .destructive) {
                    viewModel.removeMember(memberId: member.id)
                    selectedMemberForAction = nil
                }
                
                Button(KTMString("btn_cancel"), role: .cancel) {
                    selectedMemberForAction = nil
                }
            }
        }
    }
    
    // MARK: - Subviews
    
    private var RiderProfileCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                HStack(spacing: 6) {
                    Image(systemName: "person.crop.circle.badge.checkmark")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(KTMColors.orange)
                    Text(KTMString("squad_profile_section"))
                        .font(KTMFonts.labelSmall(size: 10))
                        .foregroundColor(KTMColors.orange)
                        .tracking(0.8)
                }
                
                Spacer()
                
                if !isNameValid {
                    HStack(spacing: 4) {
                        Image(systemName: "exclamationmark.circle.fill")
                            .font(.system(size: 10))
                            .foregroundColor(KTMColors.error)
                        Text(KTMString("squad_name_compulsory"))
                            .font(KTMFonts.labelSmall(size: 9))
                            .foregroundColor(KTMColors.error)
                    }
                    .padding(.horizontal, 6)
                    .padding(.vertical, 3)
                    .background(KTMColors.error.opacity(0.15))
                    .clipShape(KTMCutCornerShape(cutSize: 4))
                }
            }
            
            HStack(spacing: 12) {
                // Name Input (2-Cut styling)
                VStack(alignment: .leading, spacing: 4) {
                    Text(KTMString("squad_display_name_label"))
                        .font(KTMFonts.labelSmall(size: 10))
                        .foregroundColor(isNameValid ? KTMColors.textSecondary : KTMColors.orange)
                    
                    TextField(KTMString("squad_your_name_placeholder"), text: $displayNameInput)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                        .background(KTMColors.surface)
                        .clipShape(KTMCutCornerShape(cutSize: 8))
                        .overlay(
                            KTMCutCornerShape(cutSize: 8)
                                .stroke(isNameValid ? KTMColors.surfaceHighlight : KTMColors.orange, lineWidth: 1)
                        )
                        .onChange(of: displayNameInput) { _, newValue in
                            viewModel.setDisplayName(newValue)
                        }
                }
                
                // Bike Model Dropdown (2-Cut styling)
                VStack(alignment: .leading, spacing: 4) {
                    Text(KTMString("squad_bike_model_label"))
                        .font(KTMFonts.labelSmall(size: 10))
                        .foregroundColor(KTMColors.textSecondary)
                    
                    Menu {
                        ForEach(KtmSquadBikeModels, id: \.self) { model in
                            Button(action: {
                                selectedBikeModel = model
                                viewModel.setBikeModel(model)
                                KTMHaptics.light()
                            }) {
                                HStack {
                                    Text(model)
                                    if model == selectedBikeModel {
                                        Image(systemName: "checkmark")
                                    }
                                }
                            }
                        }
                    } label: {
                        HStack {
                            Text(selectedBikeModel.isEmpty ? KTMString("squad_select_bike_menu") : selectedBikeModel)
                                .font(.system(size: 12, weight: .medium))
                                .foregroundColor(.white)
                                .lineLimit(1)
                            Spacer()
                            Image(systemName: "chevron.up.chevron.down")
                                .font(.system(size: 11))
                                .foregroundColor(KTMColors.orange)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                        .background(KTMColors.surface)
                        .clipShape(KTMCutCornerShape(cutSize: 8))
                        .overlay(
                            KTMCutCornerShape(cutSize: 8)
                                .stroke(KTMColors.surfaceHighlight, lineWidth: 1)
                        )
                    }
                }
            }
            
            // Color Swatches (2-Cut styling)
            VStack(alignment: .leading, spacing: 6) {
                Text(KTMString("squad_marker_color_label"))
                    .font(KTMFonts.labelSmall(size: 10))
                    .foregroundColor(KTMColors.textSecondary)
                
                HStack(spacing: 10) {
                    ForEach(SquadColorsList, id: \.self) { hex in
                        let color = Color(hex: hex)
                        let isSelected = selectedColorHex.caseInsensitiveCompare(hex) == .orderedSame
                        
                        Button(action: {
                            selectedColorHex = hex
                            viewModel.setRiderColor(hex)
                            KTMHaptics.light()
                        }) {
                            ZStack {
                                KTMCutCornerShape(cutSize: 6, topLeading: false, topTrailing: true, bottomLeading: true, bottomTrailing: false)
                                    .fill(color)
                                    .frame(width: 32, height: 32)
                                
                                if isSelected {
                                    KTMCutCornerShape(cutSize: 6, topLeading: false, topTrailing: true, bottomLeading: true, bottomTrailing: false)
                                        .stroke(Color.white, lineWidth: 2.5)
                                        .frame(width: 32, height: 32)
                                }
                            }
                        }
                    }
                }
            }
        }
        .padding(14)
        .background(KTMColors.darkGray)
        .clipShape(KTMCutCornerShape(cutSize: 12))
        .overlay(
            KTMCutCornerShape(cutSize: 12)
                .stroke(KTMColors.surfaceHighlight, lineWidth: 1)
        )
    }
    
    private var LobbyTabs: some View {
        HStack(spacing: 10) {
            TabHeaderButton(title: KTMString("squad_tab_create"), icon: "plus.circle.fill", isSelected: selectedTab == 0) {
                KTMHaptics.light()
                withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) {
                    selectedTab = 0
                }
            }
            TabHeaderButton(title: KTMString("squad_tab_join"), icon: "link", isSelected: selectedTab == 1) {
                KTMHaptics.light()
                withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) {
                    selectedTab = 1
                }
            }
        }
    }
    
    @ViewBuilder
    private func TabHeaderButton(title: String, icon: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 12, weight: .bold))
                Text(title)
                    .font(KTMFonts.bodyBold(size: 12))
                    .tracking(0.8)
            }
            .foregroundColor(isSelected ? .black : KTMColors.textSecondary)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background(
                isSelected ?
                LinearGradient(colors: [KTMColors.orange, Color(red: 1.0, green: 0.45, blue: 0.0)], startPoint: .leading, endPoint: .trailing) :
                LinearGradient(colors: [KTMColors.surface, KTMColors.surface], startPoint: .leading, endPoint: .trailing)
            )
            .clipShape(KTMCutCornerShape(cutSize: 8))
            .overlay(
                KTMCutCornerShape(cutSize: 8)
                    .stroke(isSelected ? KTMColors.orange : KTMColors.surfaceHighlight, lineWidth: 1)
            )
        }
    }
    
    private var CreateSquadSection: some View {
        VStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text(KTMString("squad_ride_name_label"))
                    .font(KTMFonts.labelSmall(size: 10))
                    .foregroundColor(KTMColors.textSecondary)
                
                TextField(KTMString("squad_ride_name_placeholder"), text: $squadNameInput)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 12)
                    .background(KTMColors.surface)
                    .clipShape(KTMCutCornerShape(cutSize: 10))
                    .overlay(
                        KTMCutCornerShape(cutSize: 10)
                            .stroke(KTMColors.surfaceHighlight, lineWidth: 1)
                    )
            }
            
            Button(action: {
                KTMHaptics.medium()
                viewModel.createSquad(squadName: squadNameInput)
            }) {
                HStack(spacing: 8) {
                    if viewModel.isBusy {
                        ProgressView()
                            .progressViewStyle(CircularProgressViewStyle(tint: .black))
                    } else {
                        Image(systemName: "antenna.radiowaves.left.and.right")
                            .font(.system(size: 15, weight: .bold))
                        Text(KTMString("squad_start_beacon_btn"))
                            .font(KTMFonts.bodyBold(size: 14))
                            .tracking(1.0)
                    }
                }
                .foregroundColor(isNameValid ? .black : KTMColors.textSecondary)
                .frame(maxWidth: .infinity)
                .frame(height: 50)
                .background(
                    isNameValid ?
                    LinearGradient(colors: [KTMColors.orange, Color(red: 1.0, green: 0.45, blue: 0.0)], startPoint: .leading, endPoint: .trailing) :
                    LinearGradient(colors: [KTMColors.surfaceHighlight, KTMColors.surfaceHighlight], startPoint: .leading, endPoint: .trailing)
                )
                .clipShape(KTMCutCornerShape(cutSize: 12))
                .shadow(color: isNameValid ? KTMColors.orange.opacity(0.35) : Color.clear, radius: 8, x: 0, y: 4)
            }
            .disabled(viewModel.isBusy || !isNameValid)
            
            if !isNameValid {
                Text(KTMString("squad_name_warning_start"))
                    .font(KTMFonts.labelSmall(size: 10))
                    .foregroundColor(KTMColors.orange)
            }
        }
    }
    
    private var JoinSquadSection: some View {
        VStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text(KTMString("squad_enter_code_label"))
                    .font(KTMFonts.labelSmall(size: 10))
                    .foregroundColor(KTMColors.textSecondary)
                
                HStack {
                    TextField(KTMString("squad_enter_code_label"), text: $joinCodeInput)
                        .font(.system(size: 15, weight: .bold))
                        .foregroundColor(KTMColors.orange)
                        .autocapitalization(.allCharacters)
                        .disableAutocorrection(true)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 12)
                    
                    Button(action: {
                        KTMHaptics.light()
                        isShowingScannerSheet = true
                    }) {
                        HStack(spacing: 3) {
                            Image(systemName: "qrcode.viewfinder")
                            Text(KTMString("btn_scan"))
                        }
                        .font(KTMFonts.labelSmall(size: 10))
                        .foregroundColor(.white)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 6)
                        .background(KTMColors.surfaceHighlight)
                        .clipShape(KTMCutCornerShape(cutSize: 4))
                    }
                    
                    if let clipString = UIPasteboard.general.string, !clipString.isEmpty {
                        Button(action: {
                            KTMHaptics.light()
                            joinCodeInput = SquadCodeGenerator.normalize(clipString)
                        }) {
                            Text(KTMString("btn_paste"))
                                .font(KTMFonts.labelSmall(size: 10))
                                .foregroundColor(KTMColors.orange)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 6)
                                .background(KTMColors.orange.opacity(0.15))
                                .clipShape(KTMCutCornerShape(cutSize: 4))
                                .padding(.trailing, 8)
                        }
                    }
                }
                .background(KTMColors.surface)
                .clipShape(KTMCutCornerShape(cutSize: 10))
                .overlay(
                    KTMCutCornerShape(cutSize: 10)
                        .stroke(KTMColors.surfaceHighlight, lineWidth: 1)
                )
            }
            
            Button(action: {
                KTMHaptics.medium()
                viewModel.joinSquad(
                    code: joinCodeInput,
                    customName: displayNameInput,
                    customBike: selectedBikeModel
                )
            }) {
                HStack(spacing: 8) {
                    if viewModel.isBusy {
                        ProgressView()
                            .progressViewStyle(CircularProgressViewStyle(tint: .black))
                    } else {
                        Image(systemName: "link")
                            .font(.system(size: 15, weight: .bold))
                        Text(KTMString("squad_connect_btn"))
                            .font(KTMFonts.bodyBold(size: 14))
                            .tracking(1.0)
                    }
                }
                .foregroundColor((isNameValid && SquadCodeGenerator.isValid(joinCodeInput)) ? .black : KTMColors.textSecondary)
                .frame(maxWidth: .infinity)
                .frame(height: 50)
                .background(
                    (isNameValid && SquadCodeGenerator.isValid(joinCodeInput)) ?
                    LinearGradient(colors: [KTMColors.orange, Color(red: 1.0, green: 0.45, blue: 0.0)], startPoint: .leading, endPoint: .trailing) :
                    LinearGradient(colors: [KTMColors.surfaceHighlight, KTMColors.surfaceHighlight], startPoint: .leading, endPoint: .trailing)
                )
                .clipShape(KTMCutCornerShape(cutSize: 12))
                .shadow(color: (isNameValid && SquadCodeGenerator.isValid(joinCodeInput)) ? KTMColors.orange.opacity(0.35) : Color.clear, radius: 8, x: 0, y: 4)
            }
            .disabled(viewModel.isBusy || !isNameValid || !SquadCodeGenerator.isValid(joinCodeInput))
            
            if !isNameValid {
                Text(KTMString("squad_name_warning_join"))
                    .font(KTMFonts.labelSmall(size: 10))
                    .foregroundColor(KTMColors.orange)
            }
        }
    }
    
    @ViewBuilder
    private func ActiveSquadView(squad: SquadInfo) -> some View {
        let isLeader = squad.isLeader(viewModel.myUserId)
        
        VStack(spacing: 16) {
            // Share Code Card (2-Cut styling)
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(KTMString("squad_code_card_title"))
                        .font(KTMFonts.labelSmall(size: 9))
                        .foregroundColor(KTMColors.textTertiary)
                        .tracking(0.8)
                    
                    Text(squad.code)
                        .font(KTMFonts.titleLarge(size: 22))
                        .foregroundColor(KTMColors.orange)
                        .tracking(2.0)
                }
                
                Spacer()
                
                HStack(spacing: 8) {
                    // QR Code Button
                    Button(action: {
                        KTMHaptics.light()
                        isShowingQrModal = true
                    }) {
                        Image(systemName: "qrcode")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundColor(KTMColors.orange)
                            .frame(width: 38, height: 38)
                            .background(KTMColors.surface)
                            .clipShape(KTMCutCornerShape(cutSize: 6))
                            .overlay(
                                KTMCutCornerShape(cutSize: 6)
                                    .stroke(KTMColors.orange.opacity(0.4), lineWidth: 1)
                            )
                    }

                    // Copy Button (2-Cut styling)
                    Button(action: {
                        UIPasteboard.general.string = squad.code
                        UIPasteboard.general.setValue(squad.code, forPasteboardType: "public.utf8-plain-text")
                        KTMHaptics.success()
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                            isCopiedAlert = true
                        }
                        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                            withAnimation(.easeOut) {
                                isCopiedAlert = false
                            }
                        }
                    }) {
                        HStack(spacing: 4) {
                            Image(systemName: isCopiedAlert ? "checkmark.circle.fill" : "doc.on.doc")
                                .font(.system(size: 13, weight: .bold))
                            if isCopiedAlert {
                                Text(KTMString("btn_copied"))
                                    .font(KTMFonts.labelSmall(size: 10))
                                    .fontWeight(.bold)
                            }
                        }
                        .foregroundColor(isCopiedAlert ? KTMColors.success : .white)
                        .padding(.horizontal, isCopiedAlert ? 10 : 0)
                        .frame(height: 38)
                        .frame(minWidth: 38)
                        .background(isCopiedAlert ? KTMColors.success.opacity(0.18) : KTMColors.surface)
                        .clipShape(KTMCutCornerShape(cutSize: 6))
                        .overlay(
                            KTMCutCornerShape(cutSize: 6)
                                .stroke(isCopiedAlert ? KTMColors.success : KTMColors.surfaceHighlight, lineWidth: 1)
                        )
                    }
                    
                    // Share Button (2-Cut styling with Native ShareHelper)
                    Button(action: {
                        KTMHaptics.medium()
                        ShareHelper.shareSquad(code: squad.code, squadName: squad.name)
                    }) {
                        Image(systemName: "square.and.arrow.up")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundColor(KTMColors.orange)
                            .frame(width: 38, height: 38)
                            .background(KTMColors.surface)
                            .clipShape(KTMCutCornerShape(cutSize: 6))
                            .overlay(
                                KTMCutCornerShape(cutSize: 6)
                                    .stroke(KTMColors.orange.opacity(0.4), lineWidth: 1)
                            )
                    }
                }
            }
            .padding(14)
            .background(KTMColors.darkGray)
            .clipShape(KTMCutCornerShape(cutSize: 12))
            .overlay(
                KTMCutCornerShape(cutSize: 12)
                    .stroke(KTMColors.surfaceHighlight, lineWidth: 1)
            )
            
            // Straggler Alert Warning Chip
            if let alertMsg = viewModel.stragglerAlert {
                HStack {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundColor(Color(red: 1.0, green: 0.7, blue: 0.0))
                    Text(alertMsg)
                        .font(KTMFonts.labelSmall(size: 11))
                        .foregroundColor(Color(red: 1.0, green: 0.88, blue: 0.5))
                    Spacer()
                    Button(KTMString("btn_dismiss")) {
                        viewModel.dismissStragglerAlert()
                    }
                    .font(KTMFonts.labelSmall(size: 10))
                    .foregroundColor(.white)
                }
                .padding(10)
                .background(Color(red: 0.2, green: 0.15, blue: 0.0))
                .clipShape(KTMCutCornerShape(cutSize: 8))
                .overlay(
                    KTMCutCornerShape(cutSize: 8)
                        .stroke(Color(red: 1.0, green: 0.7, blue: 0.0), lineWidth: 1)
                )
            }
            
            // Radar Header
            HStack {
                Text("\(KTMString("squad_radar_header")) (\(viewModel.squadMembers.count))")
                    .font(KTMFonts.labelSmall(size: 11))
                    .foregroundColor(KTMColors.textSecondary)
                    .tracking(0.8)
                
                Spacer()
                
                HStack(spacing: 6) {
                    PulsingBadge(color: KTMColors.success)
                    Text(KTMString("squad_live_badge"))
                        .font(KTMFonts.labelSmall(size: 10))
                        .foregroundColor(KTMColors.success)
                        .tracking(0.8)
                }
            }
            
            // Members List (2-Cut cards)
            VStack(spacing: 8) {
                ForEach(viewModel.squadMembers) { member in
                    SquadMemberRowCard(member: member, isMe: member.id == viewModel.myUserId) {
                        if member.id != viewModel.myUserId {
                            KTMHaptics.medium()
                            if isLeader {
                                selectedMemberForAction = member
                            } else {
                                onNavigateToMember?(member)
                                onDismiss()
                            }
                        }
                    }
                }
            }
            
            // Action Buttons (Regroup, SOS with 2-Cut styling)
            HStack(spacing: 10) {
                // Regroup
                Button(action: {
                    KTMHaptics.medium()
                    viewModel.sendRegroupAlert()
                }) {
                    HStack(spacing: 6) {
                        Image(systemName: "bell.badge.fill")
                            .foregroundColor(KTMColors.orange)
                        Text(KTMString("squad_regroup_btn"))
                            .font(KTMFonts.bodyBold(size: 12))
                            .foregroundColor(.white)
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 46)
                    .background(KTMColors.surface)
                    .clipShape(KTMCutCornerShape(cutSize: 8))
                    .overlay(
                        KTMCutCornerShape(cutSize: 8)
                            .stroke(KTMColors.orange.opacity(0.4), lineWidth: 1)
                    )
                }
                
                // SOS
                Button(action: {
                    KTMHaptics.error()
                    viewModel.triggerSOS()
                }) {
                    HStack(spacing: 6) {
                        Image(systemName: "exclamationmark.octagon.fill")
                            .foregroundColor(KTMColors.error)
                        Text(KTMString("squad_sos_btn"))
                            .font(KTMFonts.bodyBold(size: 12))
                            .foregroundColor(KTMColors.error)
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 46)
                    .background(KTMColors.error.opacity(0.18))
                    .clipShape(KTMCutCornerShape(cutSize: 8))
                    .overlay(
                        KTMCutCornerShape(cutSize: 8)
                            .stroke(KTMColors.error.opacity(0.8), lineWidth: 1.2)
                    )
                }
            }
            
            // Squad Audio & Intercom Preferences Card
            SquadAudioSettingsCard
            
            // Leave or End Squad Button (2-Cut styling)
            Button(action: {
                KTMHaptics.medium()
                if isLeader {
                    viewModel.endSquad { onDismiss() }
                } else {
                    viewModel.leaveSquad { onDismiss() }
                }
            }) {
                HStack(spacing: 8) {
                    Image(systemName: isLeader ? "flag.checkered" : "arrow.right.square")
                        .foregroundColor(isLeader ? KTMColors.error : KTMColors.textSecondary)
                    Text(isLeader ? KTMString("squad_end_ride_btn") : KTMString("squad_leave_btn"))
                        .font(KTMFonts.bodyBold(size: 12))
                        .foregroundColor(isLeader ? KTMColors.error : KTMColors.textSecondary)
                        .tracking(0.8)
                }
                .frame(maxWidth: .infinity)
                .frame(height: 46)
                .background(isLeader ? KTMColors.error.opacity(0.12) : KTMColors.darkGray)
                .clipShape(KTMCutCornerShape(cutSize: 10))
                .overlay(
                    KTMCutCornerShape(cutSize: 10)
                        .stroke(isLeader ? KTMColors.error.opacity(0.4) : KTMColors.surfaceHighlight, lineWidth: 1)
                )
            }
        }
    }
    
    @ViewBuilder
    private var SquadAudioSettingsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                ZStack {
                    KTMCutCornerShape(cutSize: 6)
                        .fill(viewModel.isSoundEnabled ? KTMColors.orange.opacity(0.15) : KTMColors.surfaceElevated)
                        .frame(width: 34, height: 34)
                        .overlay(
                            KTMCutCornerShape(cutSize: 6)
                                .stroke(viewModel.isSoundEnabled ? KTMColors.orange.opacity(0.4) : KTMColors.surfaceHighlight, lineWidth: 1)
                        )
                    
                    Image(systemName: viewModel.isSoundEnabled ? "speaker.wave.2.fill" : "speaker.slash.fill")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(viewModel.isSoundEnabled ? KTMColors.orange : KTMColors.textSecondary)
                }
                
                VStack(alignment: .leading, spacing: 2) {
                    Text(KTMString("squad_audio_title"))
                        .font(KTMFonts.labelSmall(size: 11))
                        .foregroundColor(.white)
                        .tracking(0.6)
                    
                    Text(viewModel.isSoundEnabled ? KTMString("squad_audio_active_sub") : KTMString("squad_audio_muted_sub"))
                        .font(KTMFonts.labelSmall(size: 10))
                        .foregroundColor(viewModel.isSoundEnabled ? KTMColors.success : KTMColors.textSecondary)
                }
                
                Spacer()
                
                Button(action: {
                    KTMHaptics.light()
                    SquadSoundManager.shared.play(.connected, announcement: "Squad audio active")
                }) {
                    Text(KTMString("btn_test"))
                        .font(KTMFonts.labelSmall(size: 10))
                        .foregroundColor(viewModel.isSoundEnabled ? KTMColors.orange : KTMColors.textSecondary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(viewModel.isSoundEnabled ? KTMColors.orange.opacity(0.12) : KTMColors.surfaceElevated)
                        .clipShape(KTMCutCornerShape(cutSize: 6))
                        .overlay(
                            KTMCutCornerShape(cutSize: 6)
                                .stroke(viewModel.isSoundEnabled ? KTMColors.orange.opacity(0.6) : KTMColors.surfaceHighlight, lineWidth: 1)
                        )
                }
                .accessibilityLabel("Test squad audio chime")
            }
            
            Divider().background(KTMColors.surfaceHighlight.opacity(0.6))
            
            // Sound Chimes Toggle
            Toggle(isOn: Binding(
                get: { viewModel.isSoundEffectsEnabled && viewModel.isSoundEnabled },
                set: { viewModel.setSoundEffectsEnabled($0) }
            )) {
                Text(KTMString("squad_audio_chimes"))
                    .font(KTMFonts.bodyRegular(size: 12))
                    .foregroundColor(KTMColors.textPrimary)
            }
            .tint(KTMColors.orange)
            .disabled(!viewModel.isSoundEnabled)
            
            // Voice Prompts Toggle
            Toggle(isOn: Binding(
                get: { viewModel.isVoicePromptsEnabled && viewModel.isSoundEnabled },
                set: { viewModel.setVoicePromptsEnabled($0) }
            )) {
                Text(KTMString("squad_audio_voice"))
                    .font(KTMFonts.bodyRegular(size: 12))
                    .foregroundColor(KTMColors.textPrimary)
            }
            .tint(KTMColors.orange)
            .disabled(!viewModel.isSoundEnabled)
        }
        .padding(14)
        .background(KTMColors.surfaceElevated)
        .clipShape(KTMCutCornerShape(cutSize: 12))
        .overlay(
            KTMCutCornerShape(cutSize: 12)
                .stroke(KTMColors.surfaceHighlight, lineWidth: 1)
        )
    }
    
    @ViewBuilder
    private func SquadMemberRowCard(member: SquadMember, isMe: Bool, action: @escaping () -> Void) -> some View {
        let status = member.getRiderStatus()
        let role = member.getRiderRole()
        let distanceM = viewModel.distanceToMemberMeters(member)
        let memberColor = Color(hex: member.color)
        
        Button(action: action) {
            HStack(spacing: 12) {
                // Initials with 2-Cut shape
                ZStack {
                    KTMCutCornerShape(cutSize: 6, topLeading: false, topTrailing: true, bottomLeading: true, bottomTrailing: false)
                        .fill(memberColor.opacity(0.2))
                        .frame(width: 40, height: 40)
                    
                    KTMCutCornerShape(cutSize: 6, topLeading: false, topTrailing: true, bottomLeading: true, bottomTrailing: false)
                        .stroke(memberColor, lineWidth: 1.5)
                        .frame(width: 40, height: 40)
                    
                    Text(String(member.name.prefix(2)).uppercased())
                        .font(KTMFonts.bodyBold(size: 13))
                        .foregroundColor(memberColor)
                }
                
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(isMe ? "\(member.name) (You)" : member.name)
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(.white)
                            .lineLimit(1)
                        
                        if role == .leader {
                            HStack(spacing: 2) {
                                Image(systemName: "star.fill")
                                    .font(.system(size: 8))
                                    .foregroundColor(KTMColors.orange)
                                Text(KTMString("squad_role_leader"))
                                    .font(KTMFonts.labelSmall(size: 8))
                                    .foregroundColor(KTMColors.orange)
                            }
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2)
                            .background(KTMColors.orange.opacity(0.18))
                            .clipShape(KTMCutCornerShape(cutSize: 4))
                        } else if role == .sweeper {
                            HStack(spacing: 2) {
                                Image(systemName: "shield.fill")
                                    .font(.system(size: 8))
                                    .foregroundColor(Color(red: 0.2, green: 0.5, blue: 1.0))
                                Text(KTMString("squad_role_sweeper"))
                                    .font(KTMFonts.labelSmall(size: 8))
                                    .foregroundColor(Color(red: 0.2, green: 0.5, blue: 1.0))
                            }
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2)
                            .background(Color(red: 0.2, green: 0.5, blue: 1.0).opacity(0.18))
                            .clipShape(KTMCutCornerShape(cutSize: 4))
                        }
                    }
                    
                    Text("\(member.bikeModel) · \(Int(member.speed)) km/h")
                        .font(KTMFonts.labelSmall(size: 10))
                        .foregroundColor(KTMColors.textTertiary)
                }
                
                Spacer()
                
                VStack(alignment: .trailing, spacing: 3) {
                    if !isMe {
                        if let dist = distanceM {
                            let formattedDist: String = {
                                if dist < 10 {
                                    return "< 10 m"
                                } else if dist < 1000 {
                                    return "\(Int(dist)) m"
                                } else {
                                    return String(format: "%.1f km", dist / 1000.0)
                                }
                            }()
                            Text(formattedDist)
                                .font(.system(size: 12, weight: .bold))
                                .foregroundColor(KTMColors.orange)
                        } else {
                            Text(KTMString("squad_locating"))
                                .font(KTMFonts.labelSmall(size: 9))
                                .foregroundColor(KTMColors.textTertiary)
                        }
                    }
                    
                    let (statusLabel, statusColor) = resolveStatusUI(status)
                    Text(statusLabel)
                        .font(KTMFonts.labelSmall(size: 8))
                        .foregroundColor(statusColor)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(statusColor.opacity(0.15))
                        .clipShape(KTMCutCornerShape(cutSize: 4))
                }
            }
            .padding(10)
            .background(KTMColors.surface)
            .clipShape(KTMCutCornerShape(cutSize: 10))
            .overlay(
                KTMCutCornerShape(cutSize: 10)
                    .stroke(status == .sos ? KTMColors.error : KTMColors.surfaceHighlight, lineWidth: 1)
            )
        }
    }
    
    private func resolveStatusUI(_ status: RiderStatus) -> (String, Color) {
        switch status {
        case .riding: return (KTMString("squad_status_moving"), KTMColors.success)
        case .stopped: return (KTMString("squad_status_stopped"), KTMColors.warning)
        case .sos: return (KTMString("squad_status_sos"), KTMColors.error)
        case .offline: return (KTMString("squad_status_offline"), KTMColors.textTertiary)
        }
    }
}

// MARK: - Color Hex Helper

extension Color {
    init(hex: String) {
        let cleanHex = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: cleanHex).scanHexInt64(&int)
        let a, r, g, b: UInt64
        switch cleanHex.count {
        case 3: // RGB (12-bit)
            (a, r, g, b) = (255, (int >> 8) * 17, (int >> 4 & 0xF) * 17, (int & 0xF) * 17)
        case 6: // RGB (24-bit)
            (a, r, g, b) = (255, int >> 16, int >> 8 & 0xFF, int & 0xFF)
        case 8: // ARGB (32-bit)
            (a, r, g, b) = (int >> 24, int >> 16 & 0xFF, int >> 8 & 0xFF, int & 0xFF)
        default:
            (a, r, g, b) = (255, 255, 102, 0)
        }
        self.init(
            .sRGB,
            red: Double(r) / 255,
            green: Double(g) / 255,
            blue:  Double(b) / 255,
            opacity: Double(a) / 255
        )
    }
}


// MARK: - Squad QR Code Modal View

public struct SquadQrCodeSheet: View {
    let code: String
    let squadName: String
    @ObservedObject private var langManager = LanguageManager.shared
    @Environment(\.dismiss) private var dismiss
    
    private var qrImage: UIImage? {
        let data = Data(code.utf8)
        let filter = CIFilter.qrCodeGenerator()
        filter.setValue(data, forKey: "inputMessage")
        filter.setValue("Q", forKey: "inputCorrectionLevel")
        
        guard let outputImage = filter.outputImage else { return nil }
        let transform = CGAffineTransform(scaleX: 10, y: 10)
        let scaledImage = outputImage.transformed(by: transform)
        
        let context = CIContext()
        guard let cgImage = context.createCGImage(scaledImage, from: scaledImage.extent) else { return nil }
        return UIImage(cgImage: cgImage)
    }
    
    public var body: some View {
        ZStack {
            KTMColors.black.edgesIgnoringSafeArea(.all)
            
            VStack(spacing: 20) {
                Capsule()
                    .fill(KTMColors.surfaceHighlight)
                    .frame(width: 36, height: 4)
                    .padding(.top, 10)
                
                Text(KTMString("squad_qr_modal_title"))
                    .font(KTMFonts.titleLarge(size: 18))
                    .foregroundColor(KTMColors.orange)
                    .tracking(1.0)
                
                Text(squadName)
                    .font(KTMFonts.bodyRegular(size: 13))
                    .foregroundColor(KTMColors.textSecondary)
                
                ZStack {
                    KTMCutCornerShape(cutSize: 12)
                        .fill(Color.white)
                        .frame(width: 240, height: 240)
                    
                    if let image = qrImage {
                        Image(uiImage: image)
                            .interpolation(.none)
                            .resizable()
                            .scaledToFit()
                            .frame(width: 216, height: 216)
                    } else {
                        ProgressView()
                    }
                }
                .overlay(
                    KTMCutCornerShape(cutSize: 12)
                        .stroke(KTMColors.orange, lineWidth: 2)
                )
                
                Text("\(KTMString("squad_code_card_title")): \(code)")
                    .font(KTMFonts.titleLarge(size: 20))
                    .foregroundColor(.white)
                    .tracking(2.0)
                
                Text(KTMString("squad_qr_instruction"))
                    .font(KTMFonts.labelSmall(size: 11))
                    .foregroundColor(KTMColors.textTertiary)
                
                Spacer()
                
                VStack(spacing: 10) {
                    Button(action: {
                        KTMHaptics.medium()
                        ShareHelper.shareSquad(code: code, squadName: squadName)
                    }) {
                        HStack(spacing: 8) {
                            Image(systemName: "square.and.arrow.up")
                                .font(.system(size: 15, weight: .bold))
                            Text(KTMString("squad_share_qr_btn"))
                                .font(KTMFonts.bodyBold(size: 14))
                        }
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 48)
                        .background(KTMColors.orange)
                        .clipShape(KTMCutCornerShape(cutSize: 10))
                    }
                    
                    Button(KTMString("btn_close")) {
                        dismiss()
                    }
                    .font(KTMFonts.bodyBold(size: 14))
                    .foregroundColor(KTMColors.textSecondary)
                    .frame(maxWidth: .infinity)
                    .frame(height: 44)
                    .background(KTMColors.surface)
                    .clipShape(KTMCutCornerShape(cutSize: 10))
                    .overlay(
                        KTMCutCornerShape(cutSize: 10)
                            .stroke(KTMColors.surfaceHighlight, lineWidth: 1)
                    )
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 20)
            }
        }
    }
}

// MARK: - Squad QR Scanner Sheet

public struct SquadQrScannerSheet: View {
    let onCodeScanned: (String) -> Void
    @ObservedObject private var langManager = LanguageManager.shared
    @Environment(\.dismiss) private var dismiss
    
    @State private var isTorchOn: Bool = false
    @State private var cameraPermission: AVAuthorizationStatus = AVCaptureDevice.authorizationStatus(for: .video)
    @State private var laserOffset: CGFloat = -110
    
    public var body: some View {
        ZStack {
            KTMColors.black.edgesIgnoringSafeArea(.all)
            
            if cameraPermission == .denied || cameraPermission == .restricted {
                // Permission Denied View
                VStack(spacing: 16) {
                    ZStack {
                        KTMCutCornerShape(cutSize: 10)
                            .fill(KTMColors.orange.opacity(0.18))
                            .frame(width: 60, height: 60)
                        Image(systemName: "camera.fill")
                            .font(.system(size: 28))
                            .foregroundColor(KTMColors.orange)
                    }
                    
                    Text(KTMString("squad_camera_perm_title"))
                        .font(KTMFonts.titleLarge(size: 17))
                        .foregroundColor(.white)
                        .tracking(0.8)
                    
                    Text(KTMString("squad_camera_perm_desc"))
                        .font(KTMFonts.bodyRegular(size: 13))
                        .foregroundColor(KTMColors.textSecondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 32)
                    
                    Button(KTMString("squad_open_settings")) {
                        if let settingsUrl = URL(string: UIApplication.openSettingsURLString) {
                            UIApplication.shared.open(settingsUrl)
                        }
                    }
                    .font(KTMFonts.bodyBold(size: 13))
                    .foregroundColor(.black)
                    .frame(maxWidth: .infinity)
                    .frame(height: 46)
                    .background(KTMColors.orange)
                    .clipShape(KTMCutCornerShape(cutSize: 8))
                    .padding(.horizontal, 40)
                    .padding(.top, 8)
                    
                    Button(KTMString("btn_cancel")) {
                        dismiss()
                    }
                    .font(KTMFonts.labelSmall(size: 11))
                    .foregroundColor(.white.opacity(0.7))
                }
            } else {
                VStack(spacing: 0) {
                    HStack {
                        Text(KTMString("squad_scan_qr_title"))
                            .font(KTMFonts.titleLarge(size: 16))
                            .foregroundColor(KTMColors.orange)
                            .tracking(0.8)
                        
                        Spacer()
                        
                        // Torch Button
                        Button(action: {
                            KTMHaptics.light()
                            isTorchOn.toggle()
                            toggleTorch(on: isTorchOn)
                        }) {
                            Image(systemName: isTorchOn ? "bolt.fill" : "bolt.slash.fill")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundColor(isTorchOn ? .black : .white)
                                .frame(width: 34, height: 34)
                                .background(isTorchOn ? KTMColors.orange : KTMColors.darkGray)
                                .clipShape(Circle())
                        }
                        .padding(.trailing, 8)
                        
                        Button(KTMString("btn_cancel")) {
                            dismiss()
                        }
                        .font(KTMFonts.labelSmall(size: 11))
                        .foregroundColor(.white)
                    }
                    .padding(16)
                    
                    ZStack {
                        QrCameraScannerView { scannedPayload in
                            let extracted = extractSquadCode(from: scannedPayload)
                            KTMHaptics.success()
                            onCodeScanned(extracted)
                            dismiss()
                        }
                        
                        // Scanning Reticle & Animated Laser
                        ZStack {
                            KTMCutCornerShape(cutSize: 16)
                                .stroke(KTMColors.orange, lineWidth: 2)
                                .frame(width: 240, height: 240)
                            
                            Rectangle()
                                .fill(LinearGradient(colors: [KTMColors.orange.opacity(0.0), KTMColors.orange, KTMColors.orange.opacity(0.0)], startPoint: .leading, endPoint: .trailing))
                                .frame(width: 236, height: 3)
                                .offset(y: laserOffset)
                        }
                    }
                    .edgesIgnoringSafeArea(.bottom)
                    .onAppear {
                        withAnimation(.easeInOut(duration: 1.5).repeatForever(autoreverses: true)) {
                            laserOffset = 110
                        }
                    }
                }
            }
        }
        .onAppear {
            if cameraPermission == .notDetermined {
                AVCaptureDevice.requestAccess(for: .video) { granted in
                    DispatchQueue.main.async {
                        self.cameraPermission = granted ? .authorized : .denied
                    }
                }
            }
        }
    }
    
    private func toggleTorch(on: Bool) {
        guard let device = AVCaptureDevice.default(for: .video), device.hasTorch else { return }
        try? device.lockForConfiguration()
        device.torchMode = on ? .on : .off
        device.unlockForConfiguration()
    }
    
    private func extractSquadCode(from payload: String) -> String {
        let trimmed = payload.trimmingCharacters(in: .whitespacesAndNewlines)
        if let url = URL(string: trimmed), let components = URLComponents(url: url, resolvingAgainstBaseURL: false) {
            if let codeParam = components.queryItems?.first(where: { $0.name.lowercased() == "code" })?.value {
                return SquadCodeGenerator.normalize(codeParam)
            }
            if let lastSeg = url.pathComponents.last, !lastSeg.isEmpty, lastSeg != "/" {
                return SquadCodeGenerator.normalize(lastSeg)
            }
        }
        return SquadCodeGenerator.normalize(trimmed)
    }
}

public struct QrCameraScannerView: UIViewControllerRepresentable {
    let onCodeScanned: (String) -> Void
    
    public func makeUIViewController(context: Context) -> QrScannerViewController {
        let vc = QrScannerViewController()
        vc.onCodeScanned = onCodeScanned
        return vc
    }
    
    public func updateUIViewController(_ uiViewController: QrScannerViewController, context: Context) {}
}

public final class QrScannerViewController: UIViewController, AVCaptureMetadataOutputObjectsDelegate {
    var onCodeScanned: ((String) -> Void)?
    private var captureSession: AVCaptureSession?
    private var previewLayer: AVCaptureVideoPreviewLayer?
    private var hasDetected: Bool = false
    
    public override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        setupCamera()
    }
    
    private func setupCamera() {
        guard AVCaptureDevice.authorizationStatus(for: .video) == .authorized else { return }
        let session = AVCaptureSession()
        guard let device = AVCaptureDevice.default(for: .video),
              let input = try? AVCaptureDeviceInput(device: device) else {
            return
        }
        
        if session.canAddInput(input) {
            session.addInput(input)
        }
        
        let output = AVCaptureMetadataOutput()
        if session.canAddOutput(output) {
            session.addOutput(output)
            output.setMetadataObjectsDelegate(self, queue: DispatchQueue.main)
            output.metadataObjectTypes = [.qr]
        }
        
        let preview = AVCaptureVideoPreviewLayer(session: session)
        preview.videoGravity = .resizeAspectFill
        preview.frame = view.bounds
        view.layer.addSublayer(preview)
        
        self.previewLayer = preview
        self.captureSession = session
        
        DispatchQueue.global(qos: .userInitiated).async {
            session.startRunning()
        }
    }
    
    public override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        previewLayer?.frame = view.bounds
    }
    
    public func metadataOutput(_ output: AVCaptureMetadataOutput, didOutput metadataObjects: [AVMetadataObject], from connection: AVCaptureConnection) {
        guard !hasDetected,
              let metadataObj = metadataObjects.first as? AVMetadataMachineReadableCodeObject,
              let stringVal = metadataObj.stringValue else {
            return
        }
        hasDetected = true
        captureSession?.stopRunning()
        onCodeScanned?(stringVal)
    }
}
