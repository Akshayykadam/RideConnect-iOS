import SwiftUI

struct TelemetryTabView: View {
    @StateObject private var viewModel = TelemetryViewModel()
    
    var body: some View {
        ZStack {
            KTMColors.black.edgesIgnoringSafeArea(.all)
            
            ScrollView {
                VStack(spacing: 24) {
                    
                    // ─── Header Block ────────────────────────────────────────────
                    VStack(alignment: .leading, spacing: 4) {
                        Text("TELEMETRY CENTRE")
                            .font(KTMFonts.titleLarge(size: 24))
                            .foregroundColor(KTMColors.textPrimary)
                        Text(viewModel.isStreaming ? "Live PRPC stream connected" : "Telemetry disconnected — waiting for GATT ready")
                            .font(KTMFonts.bodyRegular(size: 14))
                            .foregroundColor(viewModel.isStreaming ? KTMColors.success : KTMColors.textSecondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal)
                    .padding(.top, 16)
                    
                    if viewModel.isStreaming {
                        // ─── Big RPM Gauge Dial ──────────────────────────────────────
                        KTMRpmGauge(value: viewModel.rpm)
                            .padding(.top, 12)
                        
                        // ─── Telemetry Gauges Grid ───────────────────────────────────
                        VStack(spacing: 16) {
                            HStack(spacing: 16) {
                                // Gear Position Card
                                TelemetryCard(
                                    title: "GEAR POSITION",
                                    value: viewModel.gear == 0 ? "N" : (viewModel.gear > 0 ? "\(viewModel.gear)" : "-"),
                                    icon: "gearshape.fill",
                                    unit: ""
                                )
                                
                                // Speed Card
                                TelemetryCard(
                                    title: "CURRENT SPEED",
                                    value: String(format: "%.0f", viewModel.speed),
                                    icon: "speedometer",
                                    unit: "km/h"
                                )
                            }
                            
                            HStack(spacing: 16) {
                                // Battery Voltage Card
                                TelemetryCard(
                                    title: "BATTERY VOLT",
                                    value: String(format: "%.1f", viewModel.voltage),
                                    icon: "bolt.fill",
                                    unit: "V"
                                )
                                
                                // Coolant Temp Card
                                TelemetryCard(
                                    title: "COOLANT TEMP",
                                    value: String(format: "%.0f", viewModel.coolantTemp),
                                    icon: "thermometer.medium",
                                    unit: "°C"
                                )
                            }
                            
                            // Odometer (Full Width)
                            KTMCard {
                                HStack(spacing: 16) {
                                    Image(systemName: "road.lanes")
                                        .font(.title2)
                                        .foregroundColor(KTMColors.orange)
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text("ODOMETER")
                                            .font(KTMFonts.labelSmall(size: 10))
                                            .foregroundColor(KTMColors.textTertiary)
                                        Text(String(format: "%.1f km", viewModel.odometer))
                                            .font(KTMFonts.titleLarge(size: 24))
                                            .foregroundColor(KTMColors.textPrimary)
                                    }
                                    Spacer()
                                }
                            }
                        }
                        .padding(.horizontal)
                        
                    } else {
                        // ─── Disconnected Splash ──────────────────────────────────────
                        VStack(spacing: 24) {
                            Image(systemName: "gauge.with.needle.fill")
                                .font(.system(size: 64))
                                .foregroundColor(KTMColors.surfaceHighlight)
                            Text("Waiting for Live Telemetry...")
                                .font(KTMFonts.bodyBold(size: 16))
                                .foregroundColor(KTMColors.textSecondary)
                        }
                        .padding(.top, 96)
                    }
                }
            }
        }
    }
}

// Telemetry grid item
struct TelemetryCard: View {
    let title: String
    let value: String
    let icon: String
    let unit: String
    
    var body: some View {
        KTMCard {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Image(systemName: icon)
                        .foregroundColor(KTMColors.orange)
                    Spacer()
                }
                
                HStack(alignment: .lastTextBaseline, spacing: 2) {
                    Text(value)
                        .font(KTMFonts.titleLarge(size: 28))
                        .foregroundColor(KTMColors.textPrimary)
                    if !unit.isEmpty {
                        Text(unit)
                            .font(KTMFonts.labelSmall(size: 11))
                            .foregroundColor(KTMColors.textSecondary)
                    }
                }
                
                Text(title)
                    .font(KTMFonts.labelSmall(size: 10))
                    .foregroundColor(KTMColors.textTertiary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
