import SwiftUI
import WidgetKit
import ActivityKit

/// Turn-by-Turn Navigation Live Activity & Dynamic Island for KTM Motorcycle Riders.
struct KTMNavigationLiveActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: KTMNavigationActivityAttributes.self) { context in
            // Lock Screen / Notification Center Banner
            LockScreenLiveActivityView(context: context)
        } dynamicIsland: { context in
            DynamicIsland {
                // Expanded Leading: Big Turn Arrow Badge
                DynamicIslandExpandedRegion(.leading) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(Color(red: 1.0, green: 0.4, blue: 0.0))
                            .frame(width: 44, height: 44)
                        Image(systemName: context.state.turnIconName)
                            .font(.system(size: 22, weight: .black))
                            .foregroundColor(.black)
                    }
                    .padding(.leading, 2)
                }
                
                // Expanded Trailing: ETA & Remaining Distance
                DynamicIslandExpandedRegion(.trailing) {
                    VStack(alignment: .trailing, spacing: 3) {
                        HStack(spacing: 4) {
                            Image(systemName: "clock.fill")
                                .font(.system(size: 11))
                                .foregroundColor(Color(red: 1.0, green: 0.4, blue: 0.0))
                            Text(context.state.etaFormatted)
                                .font(.system(size: 15, weight: .heavy))
                                .foregroundColor(.white)
                        }
                        Text(context.state.remainingDistance)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(.white.opacity(0.7))
                    }
                    .padding(.trailing, 2)
                }
                
                // Expanded Bottom: Distance + Instruction text + Telemetry badges
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading, spacing: 5) {
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text(context.state.distanceToTurn.uppercased().replacingOccurrences(of: " ", with: "\u{00A0}"))
                                .font(.system(size: 20, weight: .heavy))
                                .foregroundColor(Color(red: 1.0, green: 0.4, blue: 0.0))
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                            
                            Text(context.state.isRerouting ? "Rerouting..." : context.state.turnInstruction)
                                .font(.system(size: 14, weight: .bold))
                                .foregroundColor(.white)
                                .lineLimit(2)
                        }
                        
                        if context.state.speedKmh > 0 || !context.state.leanAngleText.isEmpty {
                            HStack(spacing: 6) {
                                if context.state.speedKmh > 0 {
                                    HStack(spacing: 3) {
                                        Image(systemName: "gauge.with.needle.fill")
                                            .font(.system(size: 9))
                                        Text("\(context.state.speedKmh) KM/H")
                                            .font(.system(size: 10, weight: .heavy))
                                    }
                                    .foregroundColor(Color(red: 1.0, green: 0.4, blue: 0.0))
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(Color(red: 1.0, green: 0.4, blue: 0.0).opacity(0.18))
                                    .clipShape(Capsule())
                                }
                                
                                if !context.state.leanAngleText.isEmpty {
                                    HStack(spacing: 3) {
                                        Image(systemName: "angle")
                                            .font(.system(size: 9))
                                        Text(context.state.leanAngleText)
                                            .font(.system(size: 10, weight: .heavy))
                                    }
                                    .foregroundColor(Color(red: 0.0, green: 0.82, blue: 0.95))
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(Color(red: 0.0, green: 0.82, blue: 0.95).opacity(0.18))
                                    .clipShape(Capsule())
                                }
                                
                                Spacer()
                            }
                        }
                    }
                    .padding(.horizontal, 4)
                    .padding(.top, 4)
                }
            } compactLeading: {
                Image(systemName: context.state.turnIconName)
                    .font(.system(size: 13, weight: .black))
                    .foregroundColor(Color(red: 1.0, green: 0.4, blue: 0.0))
                    .padding(.leading, 3)
            } compactTrailing: {
                Text(context.state.distanceToTurn.uppercased().replacingOccurrences(of: " ", with: "\u{00A0}"))
                    .font(.system(size: 13, weight: .heavy))
                    .monospacedDigit()
                    .foregroundColor(.white)
                    .lineLimit(1)
                    .padding(.trailing, 3)
            } minimal: {
                Image(systemName: context.state.turnIconName)
                    .font(.system(size: 12, weight: .black))
                    .foregroundColor(Color(red: 1.0, green: 0.4, blue: 0.0))
            }
        }
    }
}

// ─── Lock Screen Live Activity Banner View ───────────────────────────

struct LockScreenLiveActivityView: View {
    let context: ActivityViewContext<KTMNavigationActivityAttributes>
    
    var body: some View {
        HStack(spacing: 14) {
            // Turn Icon Badge
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color(red: 1.0, green: 0.4, blue: 0.0))
                    .frame(width: 48, height: 48)
                Image(systemName: context.state.turnIconName)
                    .font(.system(size: 24, weight: .black))
                    .foregroundColor(.black)
            }
            
            // Instruction & Distance
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) {
                    Text(context.state.distanceToTurn.uppercased().replacingOccurrences(of: " ", with: "\u{00A0}"))
                        .font(.system(size: 20, weight: .heavy))
                        .foregroundColor(Color(red: 1.0, green: 0.4, blue: 0.0))
                        .lineLimit(1)
                    
                    if context.state.isRerouting {
                        Text("REROUTING")
                            .font(.system(size: 9, weight: .heavy))
                            .foregroundColor(.black)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color(red: 1.0, green: 0.4, blue: 0.0))
                            .clipShape(Capsule())
                    }
                }
                
                Text(context.state.turnInstruction)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(.white)
                    .lineLimit(2)
            }
            
            Spacer()
            
            // Remaining Metrics & Telemetry
            VStack(alignment: .trailing, spacing: 3) {
                HStack(spacing: 4) {
                    Image(systemName: "clock.fill")
                        .font(.system(size: 11))
                        .foregroundColor(Color(red: 1.0, green: 0.4, blue: 0.0))
                    Text(context.state.etaFormatted)
                        .font(.system(size: 14, weight: .heavy))
                        .foregroundColor(.white)
                }
                
                Text(context.state.remainingDistance)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(.white.opacity(0.6))
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .background(
            Color(red: 0.08, green: 0.09, blue: 0.12)
        )
    }
}
