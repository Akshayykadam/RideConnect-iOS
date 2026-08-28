import SwiftUI

/// Premium floating testing HUD control card for driving navigation simulations
struct SimulatorControlHudView: View {
    @ObservedObject private var simulator = NavigationSimulatorManager.shared
    @ObservedObject private var langManager = LanguageManager.shared
    
    var body: some View {
        VStack(spacing: 10) {
            // Header Row
            HStack(spacing: 8) {
                ZStack {
                    Circle()
                        .fill(KTMColors.orange.opacity(0.2))
                        .frame(width: 28, height: 28)
                    Image(systemName: "play.circle.fill")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(KTMColors.orange)
                }
                
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 6) {
                        Text(KTMString("sim_title"))
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(KTMColors.orange)
                            .tracking(0.8)
                        
                        Text(simulator.isPaused ? KTMString("sim_paused") : KTMString("sim_running"))
                            .font(.system(size: 8, weight: .bold))
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2)
                            .background(simulator.isPaused ? Color.yellow.opacity(0.25) : KTMColors.success.opacity(0.25))
                            .foregroundColor(simulator.isPaused ? Color.yellow : KTMColors.success)
                            .cornerRadius(3)
                    }
                    
                    Text(simulator.activeRouteName)
                        .font(.system(size: 11, weight: .regular))
                        .foregroundColor(Color.white.opacity(0.6))
                        .lineLimit(1)
                }
                
                Spacer()
                
                // Speed indicator chip
                Text("\(Int(simulator.speedMultiplier))x \(KTMString("sim_speed_label"))")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Color.white.opacity(0.12))
                    .cornerRadius(6)
            }
            
            Divider()
                .background(Color.white.opacity(0.12))
            
            // Testing Actions Row
            HStack(spacing: 8) {
                // Play / Pause Button
                Button(action: {
                    KTMHaptics.medium()
                    if simulator.isPaused {
                        simulator.resume()
                    } else {
                        simulator.pause()
                    }
                }) {
                    HStack(spacing: 4) {
                        Image(systemName: simulator.isPaused ? "play.fill" : "pause.fill")
                            .font(.system(size: 12, weight: .bold))
                        Text(simulator.isPaused ? KTMString("sim_resume") : KTMString("sim_pause"))
                            .font(.system(size: 11, weight: .bold))
                    }
                    .foregroundColor(.black)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(KTMColors.orange)
                    .cornerRadius(6)
                }
                
                // Restart Button
                Button(action: {
                    KTMHaptics.light()
                    simulator.restart()
                }) {
                    Image(systemName: "arrow.counterclockwise")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(.white)
                        .padding(6)
                        .background(Color.white.opacity(0.12))
                        .cornerRadius(6)
                }
                
                // Skip to Next Step Button
                Button(action: {
                    KTMHaptics.light()
                    simulator.skipToNextStep()
                }) {
                    HStack(spacing: 4) {
                        Image(systemName: "forward.fill")
                            .font(.system(size: 11, weight: .bold))
                        Text(KTMString("sim_next_turn"))
                            .font(.system(size: 10, weight: .bold))
                    }
                    .foregroundColor(.white)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 6)
                    .background(Color.white.opacity(0.12))
                    .cornerRadius(6)
                }
                
                Spacer()
                
                // Speed Selector Pills (1x, 2x, 5x, 10x)
                HStack(spacing: 3) {
                    ForEach([1.0, 2.0, 5.0, 10.0], id: \.self) { speed in
                        Button(action: {
                            KTMHaptics.light()
                            simulator.setSpeed(speed)
                        }) {
                            Text("\(Int(speed))x")
                                .font(.system(size: 9, weight: .bold))
                                .padding(.horizontal, 5)
                                .padding(.vertical, 4)
                                .background(simulator.speedMultiplier == speed ? KTMColors.orange : Color.white.opacity(0.1))
                                .foregroundColor(simulator.speedMultiplier == speed ? .black : .white)
                                .cornerRadius(4)
                        }
                    }
                }
            }
            
            // Route Scrubbing Slider
            HStack(spacing: 8) {
                Text("\(Int(simulator.progressFraction * 100))%")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundColor(KTMColors.orange)
                    .frame(width: 32, alignment: .leading)
                
                Slider(value: Binding(
                    get: { simulator.progressFraction },
                    set: { newFraction in
                        simulator.seekToFraction(newFraction)
                    }
                ), in: 0.0...1.0)
                .accentColor(KTMColors.orange)
            }
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 14)
                .fill(Color(red: 0.08, green: 0.08, blue: 0.1).opacity(0.94))
                .overlay(
                    RoundedRectangle(cornerRadius: 14)
                        .stroke(KTMColors.orange.opacity(0.4), lineWidth: 1)
                )
        )
        .shadow(color: Color.black.opacity(0.6), radius: 10, x: 0, y: 5)
    }
}
