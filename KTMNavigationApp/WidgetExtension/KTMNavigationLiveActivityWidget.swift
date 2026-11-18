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
                // Expanded Leading: Big Turn Arrow + Distance
                DynamicIslandExpandedRegion(.leading) {
                    HStack(spacing: 8) {
                        ZStack {
                            Circle()
                                .fill(Color(red: 1.0, green: 0.4, blue: 0.0))
                                .frame(width: 44, height: 44)
                            Image(systemName: context.state.turnIconName)
                                .font(.system(size: 22, weight: .bold))
                                .foregroundColor(.black)
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            Text(context.state.distanceToTurn)
                                .font(.system(size: 20, weight: .black, design: .rounded))
                                .foregroundColor(.white)
                            Text(context.state.isRerouting ? "Rerouting..." : "NEXT TURN")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundColor(Color(red: 1.0, green: 0.4, blue: 0.0))
                        }
                    }
                    .padding(.leading, 4)
                }
                
                // Expanded Trailing: ETA & Remaining Distance
                DynamicIslandExpandedRegion(.trailing) {
                    VStack(alignment: .trailing, spacing: 3) {
                        HStack(spacing: 4) {
                            Image(systemName: "clock.fill")
                                .font(.system(size: 10))
                                .foregroundColor(.white.opacity(0.6))
                            Text(context.state.etaFormatted)
                                .font(.system(size: 14, weight: .bold))
                                .foregroundColor(.white)
                        }
                        Text(context.state.remainingDistance)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundColor(.white.opacity(0.6))
                    }
                    .padding(.trailing, 4)
                }
                
                // Expanded Bottom: Instruction text + Speed & Lean Angle telemetry badges
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(context.state.turnInstruction)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(.white)
                            .lineLimit(2)
                        
                        HStack {
                            if context.state.speedKmh > 0 {
                                HStack(spacing: 3) {
                                    Image(systemName: "gauge.with.needle.fill")
                                        .font(.system(size: 9))
                                    Text("\(context.state.speedKmh) KM/H")
                                        .font(.system(size: 10, weight: .bold))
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
                                        .font(.system(size: 10, weight: .bold))
                                }
                                .foregroundColor(Color(red: 0.0, green: 0.82, blue: 0.95))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Color(red: 0.0, green: 0.82, blue: 0.95).opacity(0.18))
                                .clipShape(Capsule())
                            }
                            
                            Spacer()
                            
                            Text(context.attributes.bikeModel)
                                .font(.system(size: 9, weight: .semibold))
                                .foregroundColor(.white.opacity(0.4))
                        }
                    }
                    .padding(.horizontal, 4)
                    .padding(.top, 4)
                }
            } compactLeading: {
                Image(systemName: context.state.turnIconName)
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(Color(red: 1.0, green: 0.4, blue: 0.0))
            } compactTrailing: {
                Text(context.state.distanceToTurn)
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .foregroundColor(.white)
            } minimal: {
                Image(systemName: context.state.turnIconName)
                    .font(.system(size: 11, weight: .bold))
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
                Circle()
                    .fill(Color(red: 1.0, green: 0.4, blue: 0.0))
                    .frame(width: 50, height: 50)
                Image(systemName: context.state.turnIconName)
                    .font(.system(size: 24, weight: .bold))
                    .foregroundColor(.black)
            }
            
            // Instruction & Distance
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) {
                    Text(context.state.distanceToTurn)
                        .font(.system(size: 22, weight: .black, design: .rounded))
                        .foregroundColor(.white)
                    
                    if context.state.isRerouting {
                        Text("REROUTING")
                            .font(.system(size: 9, weight: .black))
                            .foregroundColor(.black)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color(red: 1.0, green: 0.4, blue: 0.0))
                            .clipShape(Capsule())
                    }
                }
                
                Text(context.state.turnInstruction)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(.white.opacity(0.9))
                    .lineLimit(2)
            }
            
            Spacer()
            
            // Remaining Metrics & Telemetry
            VStack(alignment: .trailing, spacing: 4) {
                HStack(spacing: 4) {
                    Image(systemName: "clock.fill")
                        .font(.system(size: 10))
                        .foregroundColor(Color(red: 1.0, green: 0.4, blue: 0.0))
                    Text(context.state.etaFormatted)
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(.white)
                }
                
                Text(context.state.remainingDistance)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(.white.opacity(0.6))
                
                if !context.state.leanAngleText.isEmpty {
                    Text(context.state.leanAngleText)
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(Color(red: 0.0, green: 0.82, blue: 0.95))
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(Color(red: 0.0, green: 0.82, blue: 0.95).opacity(0.18))
                        .clipShape(Capsule())
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .background(
            Color(red: 0.08, green: 0.09, blue: 0.11)
        )
    }
}
