import SwiftUI

struct ConnectionView: View {
    @StateObject private var viewModel = ConnectionViewModel()
    @Environment(\.presentationMode) var presentationMode
    
    var body: some View {
        NavigationView {
            ZStack {
                KTMColors.black.edgesIgnoringSafeArea(.all)
                
                VStack(spacing: 20) {
                    
                    // ─── Header & Diagnostics Info ───────────────────────────────
                    VStack(alignment: .leading, spacing: 6) {
                        Text("BLE CONNECTIVITY")
                            .font(KTMFonts.titleLarge(size: 24))
                            .foregroundColor(KTMColors.textPrimary)
                        
                        Text("Connect your iPhone with the KTM TFT dashboard.")
                            .font(KTMFonts.bodyRegular(size: 14))
                            .foregroundColor(KTMColors.textSecondary)
                        
                        if viewModel.connectionState.isConnected {
                            HStack(spacing: 16) {
                                Text("Tx: \(viewModel.totalBytesWritten) bytes")
                                    .font(KTMFonts.labelSmall(size: 10))
                                    .foregroundColor(KTMColors.textTertiary)
                                Text("Rx: \(viewModel.totalBytesRead) bytes")
                                    .font(KTMFonts.labelSmall(size: 10))
                                    .foregroundColor(KTMColors.textTertiary)
                            }
                            .padding(.top, 4)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal)
                    .padding(.top, 16)
                    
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
                                    VStack(spacing: 12) {
                                        Image(systemName: "dot.radiowaves.left.and.right")
                                            .font(.system(size: 40))
                                            .foregroundColor(KTMColors.surfaceHighlight)
                                        Text(viewModel.isScanning ? "Scanning for KTM screens..." : "No scan active")
                                            .font(KTMFonts.bodyRegular(size: 14))
                                            .foregroundColor(KTMColors.textSecondary)
                                    }
                                    .padding(.top, 48)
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
                                                    viewModel.connect(to: device)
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
        }
    }
}
