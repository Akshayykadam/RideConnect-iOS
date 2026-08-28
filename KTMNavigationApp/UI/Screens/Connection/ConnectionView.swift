import SwiftUI

struct ConnectionView: View {
    @StateObject private var viewModel = ConnectionViewModel()
    @ObservedObject private var langManager = LanguageManager.shared
    @State private var showSetupGuide = false
    @State private var showHandlebarPopup = false
    @State private var pendingDevice: BLEScanner.ScanResultData? = nil
    @Environment(\.presentationMode) var presentationMode
    
    private func isNewDevice(_ device: BLEScanner.ScanResultData) -> Bool {
        let lastUuid = UserDefaults.standard.string(forKey: "last_connected_ble_uuid")
        let pairedIds = UserDefaults.standard.stringArray(forKey: "paired_ble_device_ids") ?? []
        return device.id != lastUuid && !pairedIds.contains(device.id)
    }
    
    private func markDeviceAsPaired(_ device: BLEScanner.ScanResultData) {
        var pairedIds = UserDefaults.standard.stringArray(forKey: "paired_ble_device_ids") ?? []
        if !pairedIds.contains(device.id) {
            pairedIds.append(device.id)
            UserDefaults.standard.set(pairedIds, forKey: "paired_ble_device_ids")
        }
    }
    
    var body: some View {
        NavigationView {
            ZStack {
                KTMColors.black.edgesIgnoringSafeArea(.all)
                
                VStack(spacing: 20) {
                    
                    // ─── Header & Diagnostics Info ───────────────────────────────
                    HStack {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(KTMString("ble_title"))
                                .font(KTMFonts.titleLarge(size: 24))
                                .foregroundColor(KTMColors.textPrimary)
                            
                            Text(KTMString("ble_sub"))
                                .font(KTMFonts.bodyRegular(size: 14))
                                .foregroundColor(KTMColors.textSecondary)
                        }
                        
                        Spacer()
                        
                        KTMTactileButton(action: {
                            withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) {
                                showSetupGuide = true
                            }
                        }) {
                            ZStack {
                                KTMCutCornerShape(cutSize: 8, topLeading: false, topTrailing: true, bottomLeading: true, bottomTrailing: false)
                                    .stroke(KTMColors.orange.opacity(0.4), lineWidth: 1)
                                    .background(KTMCutCornerShape(cutSize: 8, topLeading: false, topTrailing: true, bottomLeading: true, bottomTrailing: false).fill(KTMColors.surfaceGradient))
                                    .frame(width: 40, height: 40)
                                
                                Image(systemName: "info.circle")
                                    .foregroundColor(KTMColors.orange)
                                    .font(.system(size: 18, weight: .bold))
                            }
                        }
                    }
                    .padding(.horizontal)
                    .padding(.top, 16)
                    
                    if viewModel.connectionState.isConnected {
                        HStack(spacing: 16) {
                            Text("Tx: \(viewModel.totalBytesWritten) bytes")
                                .font(KTMFonts.labelSmall(size: 10))
                                .foregroundColor(KTMColors.textTertiary)
                            Text("Rx: \(viewModel.totalBytesRead) bytes")
                                .font(KTMFonts.labelSmall(size: 10))
                                .foregroundColor(KTMColors.textTertiary)
                        }
                        .padding(.horizontal)
                    }
                    
                    // ─── Bluetooth Off Warning Card ──────────────────────────────
                    if !viewModel.isBluetoothOn || viewModel.connectionState == .bluetoothOff {
                        KTMCard {
                            HStack(spacing: 14) {
                                ZStack {
                                    Circle()
                                        .fill(KTMColors.error.opacity(0.18))
                                        .frame(width: 48, height: 48)
                                    
                                    Image(systemName: "bluetooth.slash")
                                        .font(.system(size: 22, weight: .bold))
                                        .foregroundColor(KTMColors.error)
                                }
                                
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(KTMString("ble_turned_off_title"))
                                        .font(KTMFonts.bodyBold(size: 14))
                                        .foregroundColor(KTMColors.error)
                                    
                                    Text(KTMString("ble_turned_off_desc"))
                                        .font(KTMFonts.bodyRegular(size: 12))
                                        .foregroundColor(KTMColors.textSecondary)
                                }
                            }
                        }
                        .padding(.horizontal)
                    }
                    
                    // ─── Connection Control Button ───────────────────────────────
                    if viewModel.connectionState.isConnected {
                        KTMCard {
                            VStack(spacing: 12) {
                                Text("\(KTMString("ble_active_state")): \(viewModel.connectionState.displayName)")
                                    .font(KTMFonts.bodyBold(size: 15))
                                    .foregroundColor(KTMColors.success)
                                
                                KTMTactileButton(action: {
                                    viewModel.disconnect()
                                }) {
                                    Text(KTMString("ble_disconnect_btn"))
                                        .font(KTMFonts.bodyBold(size: 13))
                                        .foregroundColor(KTMColors.textPrimary)
                                        .padding(.vertical, 12)
                                        .frame(maxWidth: .infinity)
                                        .background(KTMColors.error.opacity(0.15))
                                        .clipShape(KTMCutCornerShape(cutSize: 6))
                                        .overlay(
                                            KTMCutCornerShape(cutSize: 6)
                                                .stroke(KTMColors.error, lineWidth: 1)
                                        )
                                }
                            }
                        }
                        .padding(.horizontal)
                    } else {
                        // Scan Toggle
                        KTMTactileButton(action: {
                            if viewModel.isScanning {
                                viewModel.stopScanning()
                            } else {
                                viewModel.startScanning()
                            }
                        }) {
                            HStack {
                                Image(systemName: viewModel.isScanning ? "stop.fill" : "play.fill")
                                Text(viewModel.isScanning ? KTMString("ble_stop_scan_btn") : KTMString("ble_start_scan_btn"))
                            }
                            .font(KTMFonts.bodyBold(size: 13))
                            .foregroundColor(KTMColors.black)
                            .padding(.vertical, 14)
                            .frame(maxWidth: .infinity)
                            .background(KTMColors.orange)
                            .clipShape(KTMCutCornerShape(cutSize: 6))
                        }
                        .padding(.horizontal)
                    }
                    
                    // ─── Discovered Devices List ──────────────────────────────────
                    if !viewModel.connectionState.isConnected {
                        Text(KTMString("ble_discovered_devices"))
                            .font(KTMFonts.labelSmall(size: 11))
                            .foregroundColor(KTMColors.textTertiary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal)
                        
                        ScrollView {
                            LazyVStack(spacing: 12) {
                                if viewModel.discoveredDevices.isEmpty {
                                    if !viewModel.isBluetoothOn || viewModel.connectionState == .bluetoothOff {
                                        KTMEmptyStateView(
                                            iconName: "bluetooth.slash",
                                            title: KTMString("ble_turned_off_title"),
                                            description: KTMString("ble_turned_off_desc")
                                        )
                                        .padding(.top, 20)
                                    } else {
                                        KTMEmptyStateView(
                                            iconName: "dot.radiowaves.left.and.right",
                                            title: viewModel.isScanning ? KTMString("ble_scanning_title") : KTMString("ble_no_scan_title"),
                                            description: viewModel.isScanning ? KTMString("ble_scanning_desc") : KTMString("ble_no_scan_desc"),
                                            actionTitle: viewModel.isScanning ? nil : KTMString("ble_start_scan_btn"),
                                            action: viewModel.isScanning ? nil : {
                                                viewModel.startScanning()
                                            }
                                        )
                                        .padding(.top, 20)
                                    }
                                } else {
                                    ForEach(viewModel.discoveredDevices) { device in
                                        KTMCard {
                                            HStack {
                                                VStack(alignment: .leading, spacing: 4) {
                                                    Text(device.name)
                                                        .font(KTMFonts.bodyBold(size: 16))
                                                        .foregroundColor(KTMColors.textPrimary)
                                                    Text(device.id)
                                                        .font(KTMFonts.bodyRegular(size: 12))
                                                        .foregroundColor(KTMColors.textTertiary)
                                                }
                                                Spacer()
                                                
                                                // RSSI Signal Indicators
                                                HStack(spacing: 2) {
                                                    Image(systemName: "cellularbars")
                                                        .foregroundColor(KTMColors.textSecondary)
                                                    Text("\(device.rssi) dBm")
                                                        .font(KTMFonts.labelSmall(size: 10))
                                                        .foregroundColor(KTMColors.textSecondary)
                                                }
                                                .padding(.trailing, 8)
                                                
                                                KTMTactileButton(action: {
                                                    if isNewDevice(device) {
                                                        pendingDevice = device
                                                        withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                                                            showHandlebarPopup = true
                                                        }
                                                    } else {
                                                        viewModel.connect(to: device)
                                                    }
                                                }) {
                                                    Text(KTMString("ble_connect_btn"))
                                                        .font(KTMFonts.bodyBold(size: 12))
                                                        .foregroundColor(KTMColors.black)
                                                        .padding(.horizontal, 16)
                                                        .padding(.vertical, 8)
                                                        .background(KTMColors.orange)
                                                        .clipShape(KTMCutCornerShape(cutSize: 4))
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                            .padding(.horizontal)
                        }
                    } else {
                        Spacer()
                    }
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .navigationBarItems(trailing: Button(KTMString("ble_close_btn")) {
                viewModel.stopScanning()
                presentationMode.wrappedValue.dismiss()
            }.foregroundColor(KTMColors.orange))
            .overlay(
                Group {
                    if showSetupGuide {
                        SetupGuideDialog(initialSectionIndex: 1) {
                            withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) {
                                showSetupGuide = false
                            }
                        }
                    }
                    
                    if showHandlebarPopup, let device = pendingDevice {
                        HandlebarPairingGuidanceDialog(
                            deviceName: device.name,
                            onConfirm: {
                                markDeviceAsPaired(device)
                                withAnimation(.easeOut(duration: 0.2)) {
                                    showHandlebarPopup = false
                                }
                                viewModel.connect(to: device)
                                pendingDevice = nil
                            },
                            onDismiss: {
                                withAnimation(.easeOut(duration: 0.2)) {
                                    showHandlebarPopup = false
                                }
                                pendingDevice = nil
                            }
                        )
                    }
                }
            )
        }
    }
    
    private func openBluetoothSettings() {
        let candidateSchemes = [
            "App-Prefs:root=Bluetooth",
            "App-Prefs:root=BLUETOOTH",
            "prefs:root=Bluetooth",
            "App-Prefs:Bluetooth"
        ]
        
        for scheme in candidateSchemes {
            if let url = URL(string: scheme), UIApplication.shared.canOpenURL(url) {
                UIApplication.shared.open(url, options: [:], completionHandler: nil)
                return
            }
        }
        
        if let bluetoothURL = URL(string: "App-Prefs:root=Bluetooth") {
            UIApplication.shared.open(bluetoothURL, options: [:]) { success in
                if !success, let appSettings = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(appSettings)
                }
            }
        } else if let appSettings = URL(string: UIApplication.openSettingsURLString) {
            UIApplication.shared.open(appSettings)
        }
    }
}

// ═════════════════════════════════════════════════════════════════════════
//  Handlebar Pairing Guidance Dialog
// ═════════════════════════════════════════════════════════════════════════

struct HandlebarPairingGuidanceDialog: View {
    let deviceName: String
    let onConfirm: () -> Void
    let onDismiss: () -> Void
    @ObservedObject private var langManager = LanguageManager.shared
    
    var body: some View {
        ZStack {
            Color.black.opacity(0.85)
                .edgesIgnoringSafeArea(.all)
                .onTapGesture {
                    onDismiss()
                }
            
            VStack(spacing: 0) {
                // Orange Accent Top Bar
                Rectangle()
                    .fill(KTMColors.orangeGradient)
                    .frame(height: 4)
                
                VStack(spacing: 16) {
                    // Header
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(KTMString("handlebar_tag"))
                                .font(KTMFonts.labelSmall(size: 10))
                                .foregroundColor(KTMColors.orange)
                                .tracking(1.5)
                            
                            Text(KTMString("handlebar_title"))
                                .font(KTMFonts.titleLarge(size: 20))
                                .foregroundColor(KTMColors.textPrimary)
                        }
                        
                        Spacer()
                        
                        Button(action: {
                            KTMHaptics.light()
                            onDismiss()
                        }) {
                            Image(systemName: "xmark")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundColor(KTMColors.textSecondary)
                                .padding(8)
                                .background(KTMColors.surfaceHighlight)
                                .clipShape(Circle())
                        }
                    }
                    
                    // TFT Display Image
                    ZStack {
                        RoundedRectangle(cornerRadius: 12)
                            .fill(Color.black)
                        
                        KTMImage.guideImage(named: "img_guide_step_9")
                            .aspectRatio(contentMode: .fit)
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                    }
                    .frame(height: 180)
                    .overlay(
                        RoundedRectangle(cornerRadius: 12)
                            .stroke(KTMColors.surfaceHighlight, lineWidth: 1)
                    )
                    
                    // Description
                    VStack(alignment: .leading, spacing: 10) {
                        Text(KTMString("handlebar_desc"))
                            .font(KTMFonts.bodyRegular(size: 14))
                            .foregroundColor(KTMColors.textPrimary)
                            .lineSpacing(3)
                        
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundColor(KTMColors.warning)
                                .padding(.top, 2)
                            
                            Text(KTMString("handlebar_warning"))
                                .font(KTMFonts.bodyRegular(size: 12))
                                .foregroundColor(KTMColors.textSecondary)
                        }
                        .padding(10)
                        .background(KTMColors.warning.opacity(0.1))
                        .clipShape(KTMCutCornerShape(cutSize: 6))
                        .overlay(
                            KTMCutCornerShape(cutSize: 6)
                                .stroke(KTMColors.warning.opacity(0.3), lineWidth: 1)
                        )
                    }
                    
                    // Action Buttons
                    HStack(spacing: 12) {
                        KTMTactileButton(action: {
                            onDismiss()
                        }) {
                            Text(KTMString("btn_cancel"))
                                .font(KTMFonts.bodyBold(size: 13))
                                .foregroundColor(KTMColors.textSecondary)
                                .padding(.vertical, 14)
                                .frame(maxWidth: .infinity)
                                .background(KTMColors.surfaceHighlight)
                                .clipShape(KTMCutCornerShape(cutSize: 6))
                        }
                        
                        KTMTactileButton(action: {
                            onConfirm()
                        }) {
                            Text(KTMString("handlebar_connect_btn"))
                                .font(KTMFonts.bodyBold(size: 13))
                                .foregroundColor(KTMColors.black)
                                .padding(.vertical, 14)
                                .frame(maxWidth: .infinity)
                                .background(KTMColors.orange)
                                .clipShape(KTMCutCornerShape(cutSize: 6))
                        }
                    }
                    .padding(.top, 4)
                }
                .padding(20)
                .background(KTMColors.darkGray)
            }
            .clipShape(KTMCutCornerShape(cutSize: 16))
            .overlay(
                KTMCutCornerShape(cutSize: 16)
                    .stroke(KTMColors.orange.opacity(0.6), lineWidth: 1.5)
            )
            .padding(.horizontal, 20)
            .shadow(color: Color.black.opacity(0.7), radius: 20, x: 0, y: 10)
        }
        .transition(.opacity.combined(with: .scale(scale: 0.95)))
    }
}
