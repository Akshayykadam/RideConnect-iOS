import SwiftUI

public struct SquadBottomSheet: View {
    @ObservedObject var viewModel: SquadViewModel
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
                        Text(viewModel.isInSquad ? (viewModel.currentSquad?.name.uppercased() ?? "SQUAD RIDE") : "LIVE SQUAD")
                            .font(KTMFonts.titleLarge(size: 17))
                            .foregroundColor(.white)
                            .tracking(0.8)
                        
                        HStack(spacing: 5) {
                            if viewModel.isInSquad {
                                PulsingBadge(color: KTMColors.success)
                                Text("\(viewModel.squadMembers.count) \(viewModel.squadMembers.count == 1 ? "RIDER" : "RIDERS") CONNECTED")
                                    .font(KTMFonts.labelSmall(size: 10))
                                    .foregroundColor(KTMColors.success)
                            } else {
                                Text("Group Ride Beacon & Live Radar")
                                    .font(KTMFonts.labelSmall(size: 10))
                                    .foregroundColor(KTMColors.textSecondary)
                            }
                        }
                    }
                    
                    Spacer()
                    
                    Button(action: {
                        KTMHaptics.light()
                        onDismiss()
                    }) {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 22))
                            .foregroundColor(Color.white.opacity(0.4))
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
                                Button("DISMISS") {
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
    }
    
    // MARK: - Subviews
    
    private var RiderProfileCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                HStack(spacing: 6) {
                    Image(systemName: "person.crop.circle.badge.checkmark")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(KTMColors.orange)
                    Text("YOUR RIDER PROFILE")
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
                        Text("NAME COMPULSORY")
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
                    Text("Display Name *")
                        .font(KTMFonts.labelSmall(size: 10))
                        .foregroundColor(isNameValid ? KTMColors.textSecondary : KTMColors.orange)
                    
                    TextField("Your Name", text: $displayNameInput)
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
                    Text("Bike Model")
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
                            Text(selectedBikeModel.isEmpty ? "Select Bike" : selectedBikeModel)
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
                Text("Radar Marker Color")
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
            TabHeaderButton(title: "CREATE SQUAD", icon: "plus.circle.fill", isSelected: selectedTab == 0) {
                KTMHaptics.light()
                withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) {
                    selectedTab = 0
                }
            }
            TabHeaderButton(title: "JOIN SQUAD", icon: "link", isSelected: selectedTab == 1) {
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
                Text("Squad Ride Name")
                    .font(KTMFonts.labelSmall(size: 10))
                    .foregroundColor(KTMColors.textSecondary)
                
                TextField("e.g. Lonavala Breakfast Ride", text: $squadNameInput)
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
                        Text("START SQUAD BEACON")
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
                Text("ENTER YOUR RIDER NAME ABOVE TO START RIDE")
                    .font(KTMFonts.labelSmall(size: 10))
                    .foregroundColor(KTMColors.orange)
            }
        }
    }
    
    private var JoinSquadSection: some View {
        VStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Squad Code (e.g. KTM-4829 or ADV-726)")
                    .font(KTMFonts.labelSmall(size: 10))
                    .foregroundColor(KTMColors.textSecondary)
                
                HStack {
                    TextField("Enter Code", text: $joinCodeInput)
                        .font(.system(size: 15, weight: .bold))
                        .foregroundColor(KTMColors.orange)
                        .autocapitalization(.allCharacters)
                        .disableAutocorrection(true)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 12)
                    
                    if let clipString = UIPasteboard.general.string, !clipString.isEmpty {
                        Button(action: {
                            KTMHaptics.light()
                            joinCodeInput = SquadCodeGenerator.normalize(clipString)
                        }) {
                            Text("PASTE")
                                .font(KTMFonts.labelSmall(size: 10))
                                .foregroundColor(KTMColors.orange)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(KTMColors.orange.opacity(0.15))
                                .clipShape(KTMCutCornerShape(cutSize: 4))
                                .padding(.trailing, 10)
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
                        Text("CONNECT TO SQUAD")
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
                Text("ENTER YOUR RIDER NAME ABOVE TO JOIN SQUAD")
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
                    Text("SQUAD CODE")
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
                                Text("COPIED")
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
                        let message = "Join my KTM Squad ride on RideConnect!\nSquad Code: \(squad.code)\n\nEnter this code in the app to join our live group radar."
                        ShareHelper.share(text: message)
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
            
            // Radar Header
            HStack {
                Text("SQUAD RADAR (\(viewModel.squadMembers.count))")
                    .font(KTMFonts.labelSmall(size: 11))
                    .foregroundColor(KTMColors.textSecondary)
                    .tracking(0.8)
                
                Spacer()
                
                HStack(spacing: 6) {
                    PulsingBadge(color: KTMColors.success)
                    Text("LIVE")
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
                            onNavigateToMember?(member)
                            onDismiss()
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
                        Text("REGROUP")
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
                        Text("SOS")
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
                    Text(isLeader ? "END SQUAD RIDE" : "LEAVE SQUAD")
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
                                Text("LEADER")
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
                                Text("SWEEPER")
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
                            Text("Locating...")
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
        case .riding: return ("MOVING", KTMColors.success)
        case .stopped: return ("STOPPED", KTMColors.warning)
        case .sos: return ("SOS", KTMColors.error)
        case .offline: return ("OFFLINE", KTMColors.textTertiary)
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

// MARK: - Native Share Helper

public enum ShareHelper {
    /// Universally presents the native iOS UIActivityViewController on the topmost view controller.
    @MainActor
    public static func share(text: String, subject: String? = "Join KTM Squad Ride", from sourceView: UIView? = nil) {
        guard let windowScene = UIApplication.shared.connectedScenes
            .compactMap({ $0 as? UIWindowScene })
            .first(where: { $0.activationState == .foregroundActive }) ?? UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first,
              let keyWindow = windowScene.windows.first(where: { $0.isKeyWindow }) ?? windowScene.windows.first,
              let rootVC = keyWindow.rootViewController else {
            return
        }
        
        var topVC = rootVC
        while let presented = topVC.presentedViewController {
            topVC = presented
        }
        
        let activityVC = UIActivityViewController(activityItems: [text], applicationActivities: nil)
        if let sub = subject {
            activityVC.setValue(sub, forKey: "subject")
        }
        
        if let popover = activityVC.popoverPresentationController {
            if let source = sourceView {
                popover.sourceView = source
                popover.sourceRect = source.bounds
            } else {
                popover.sourceView = topVC.view
                popover.sourceRect = CGRect(x: topVC.view.bounds.midX, y: topVC.view.bounds.midY, width: 0, height: 0)
                popover.permittedArrowDirections = []
            }
        }
        
        topVC.present(activityVC, animated: true, completion: nil)
    }
}
