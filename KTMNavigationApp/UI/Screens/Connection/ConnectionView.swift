import SwiftUI

struct ConnectionView: View {
    @StateObject private var viewModel = ConnectionViewModel()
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
                            Text("BLE CONNECTIVITY")
                                .font(KTMFonts.titleLarge(size: 24))
                                .foregroundColor(KTMColors.textPrimary)
                            
                            Text("Connect your iPhone with the KTM TFT dashboard.")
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
                                    Text("BLUETOOTH IS TURNED OFF")
                                        .font(KTMFonts.bodyBold(size: 14))
                                        .foregroundColor(KTMColors.error)
                                    
                                    Text("Please turn on Bluetooth in iOS Control Center or Settings to discover and connect your KTM motorcycle screen.")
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
                                Text("Active Connection State: \(viewModel.connectionState.displayName)")
                                    .font(KTMFonts.bodyBold(size: 15))
                                    .foregroundColor(KTMColors.success)
                                
                                KTMTactileButton(action: {
                                    viewModel.disconnect()
                                }) {
                                    Text("DISCONNECT FROM DASHBOARD")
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
                                Text(viewModel.isScanning ? "STOP SCANNING" : "START SCANNING FOR DEVICE")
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
                        Text("DISCOVERED DEVICES")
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
                                            title: "Bluetooth Turned Off",
                                            description: "Your iPhone's Bluetooth is turned off. Please turn on Bluetooth in iOS Control Center or Settings."
                                        )
                                        .padding(.top, 20)
                                    } else {
                                        KTMEmptyStateView(
                                            iconName: "dot.radiowaves.left.and.right",
                                            title: viewModel.isScanning ? "Scanning for KTM screens..." : "No scan active",
                                            description: viewModel.isScanning ? "Bring your iPhone close to your KTM TFT dashboard with Bluetooth turned on." : "Tap the start scanning button above to search for nearby motorcycle screens.",
                                            actionTitle: viewModel.isScanning ? nil : "START SCANNING",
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
                                                    Text("CONNECT")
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
            .navigationBarItems(trailing: Button("Close") {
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
                            Text("TFT DASHBOARD PAIRING")
                                .font(KTMFonts.labelSmall(size: 10))
                                .foregroundColor(KTMColors.orange)
                                .tracking(1.5)
                            
                            Text("Accept Handlebar Popup")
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
                        Text("Navigate to Bluetooth. When prompted \"Do you want to register a new KTM app?\", press the RIGHT arrow button to confirm.")
                            .font(KTMFonts.bodyRegular(size: 14))
                            .foregroundColor(KTMColors.textPrimary)
                            .lineSpacing(3)
                        
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundColor(KTMColors.warning)
                                .padding(.top, 2)
                            
                            Text("If you don't press the RIGHT arrow button on your handlebar switchcube, the bike will reject the connection.")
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
                            Text("CANCEL")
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
                            Text("CONNECT TO BIKE")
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
