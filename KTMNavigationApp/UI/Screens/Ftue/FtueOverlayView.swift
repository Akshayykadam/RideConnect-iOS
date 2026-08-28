import SwiftUI

struct FtueOverlayView: View {
    @ObservedObject var ftueManager = FtueManager.shared
    @ObservedObject private var langManager = LanguageManager.shared
    @State private var isPulsing = false

    var body: some View {
        if ftueManager.isActive, let step = ftueManager.currentStep {
            GeometryReader { screenGeo in
                let target = ftueManager.targetBounds[step.key]
                let targetBounds = target?.bounds ?? .zero
                let hasTarget = target != nil && targetBounds.width > 0 && targetBounds.height > 0

                ZStack {
                    // ─── 1. Dimmed Backdrop with Spotlight Cutout ─────────────
                    Canvas { context, size in
                        // Fill whole screen with dark overlay
                        context.fill(
                            Path(CGRect(origin: .zero, size: size)),
                            with: .color(Color.black.opacity(0.85))
                        )

                        if hasTarget {
                            let paddedRect = targetBounds.insetBy(dx: -6, dy: -6)
                            let cutoutPath: Path = {
                                switch target?.shapeType ?? .roundedRect {
                                case .circle:
                                    return Path(ellipseIn: paddedRect)
                                case .cutCorner, .roundedRect:
                                    return Path(roundedRect: paddedRect, cornerRadius: 10)
                                }
                            }()

                            // Cut out target using clear blend mode
                            context.blendMode = .clear
                            context.fill(cutoutPath, with: .color(.clear))
                        }
                    }
                    .compositingGroup()
                    .edgesIgnoringSafeArea(.all)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    }

                    // ─── 2. Pulsing KTM Orange Spotlight Outline ─────────────
                    if hasTarget {
                        let paddedRect = targetBounds.insetBy(dx: -6, dy: -6)
                        RoundedRectangle(cornerRadius: 10)
                            .stroke(
                                KTMColors.orange.opacity(isPulsing ? 1.0 : 0.4),
                                lineWidth: isPulsing ? 2.5 : 1.5
                            )
                            .frame(width: paddedRect.width, height: paddedRect.height)
                            .position(x: paddedRect.midX, y: paddedRect.midY)
                            .shadow(color: KTMColors.orange.opacity(0.5), radius: isPulsing ? 8 : 2)
                            .allowsHitTesting(true)
                            .onTapGesture {
                                ftueManager.onTargetInteracted(key: step.key)
                            }
                    }

                    // ─── 3. Smart Positioned Tooltip Card ─────────────────────
                    let isTopHalf = hasTarget && (targetBounds.midY < screenGeo.size.height * 0.45)
                    VStack {
                        if isTopHalf {
                            Spacer()
                                .frame(height: max(targetBounds.maxY + 16, 60))
                        } else {
                            Spacer()
                        }

                        FtueTooltipCard(
                            step: step,
                            currentIndex: ftueManager.currentStepIndex,
                            totalSteps: ftueManager.totalSteps,
                            onNext: { ftueManager.nextStep() },
                            onPrev: { ftueManager.previousStep() },
                            onSkip: { ftueManager.skipTour() }
                        )
                        .padding(.horizontal, 16)

                        if !isTopHalf {
                            Spacer()
                                .frame(height: max(screenGeo.size.height - targetBounds.minY + 16, 40))
                        } else {
                            Spacer()
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .onAppear {
                withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) {
                    isPulsing = true
                }
            }
        }
    }
}

// MARK: - Tooltip Coach Mark Card
private struct FtueTooltipCard: View {
    let step: FtueStep
    let currentIndex: Int
    let totalSteps: Int
    let onNext: () -> Void
    let onPrev: () -> Void
    let onSkip: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Header: Step Badge & Skip Tour
            HStack {
                HStack(spacing: 4) {
                    Text("\(KTMString("ftue_step_prefix")) \(currentIndex + 1) \(KTMString("ftue_step_of")) \(totalSteps)")
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .foregroundColor(KTMColors.orange)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(KTMColors.orange.opacity(0.18))
                .overlay(
                    KTMCutCornerShape(cutSize: 4)
                        .stroke(KTMColors.orange, lineWidth: 1)
                )
                .clipShape(KTMCutCornerShape(cutSize: 4))

                Spacer()

                Button(action: onSkip) {
                    Text(KTMString("ftue_skip_tour"))
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .foregroundColor(KTMColors.textTertiary)
                        .padding(4)
                }
            }

            // Title
            Text(step.title)
                .font(.system(size: 16, weight: .black))
                .foregroundColor(.white)

            // Description
            Text(step.description)
                .font(KTMFonts.bodyRegular(size: 13))
                .foregroundColor(Color.white.opacity(0.85))
                .lineSpacing(3)

            // Interactive Action Prompt Banner
            HStack(spacing: 8) {
                Image(systemName: "hand.tap.fill")
                    .font(.system(size: 14))
                    .foregroundColor(KTMColors.orange)

                Text(step.actionHint)
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .foregroundColor(Color(red: 1.0, green: 0.75, blue: 0.3))
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(red: 0.13, green: 0.10, blue: 0.05))
            .overlay(
                KTMCutCornerShape(cutSize: 6)
                    .stroke(Color(red: 1.0, green: 0.6, blue: 0.0).opacity(0.6), lineWidth: 1)
            )
            .clipShape(KTMCutCornerShape(cutSize: 6))

            // Footer: Progress Dots + Navigation Buttons
            HStack {
                // Progress Dots
                HStack(spacing: 6) {
                    ForEach(0..<totalSteps, id: \.self) { idx in
                        Capsule()
                            .fill(
                                idx == currentIndex ? KTMColors.orange : (idx < currentIndex ? KTMColors.orange.opacity(0.5) : Color.white.opacity(0.2))
                            )
                            .frame(width: idx == currentIndex ? 20 : 6, height: 6)
                    }
                }

                Spacer()

                // Nav Action Buttons
                HStack(spacing: 8) {
                    if currentIndex > 0 {
                        Button(action: onPrev) {
                            Text(KTMString("btn_back"))
                                .font(.system(size: 11, weight: .bold, design: .monospaced))
                                .foregroundColor(.white)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .background(KTMColors.darkGray)
                                .clipShape(KTMCutCornerShape(cutSize: 6))
                        }
                    }

                    Button(action: onNext) {
                        HStack(spacing: 4) {
                            Text(currentIndex == totalSteps - 1 ? KTMString("btn_finish") : KTMString("btn_next"))
                                .font(.system(size: 11, weight: .bold, design: .monospaced))
                                .foregroundColor(.white)

                            Image(systemName: currentIndex == totalSteps - 1 ? "checkmark" : "arrow.right")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundColor(.white)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(KTMColors.orange)
                        .clipShape(KTMCutCornerShape(cutSize: 6))
                    }
                }
            }
            .padding(.top, 4)
        }
        .padding(18)
        .background(Color(red: 0.08, green: 0.09, blue: 0.11).opacity(0.96))
        .overlay(
            KTMCutCornerShape(cutSize: 14)
                .stroke(KTMColors.orange, lineWidth: 1.5)
        )
        .clipShape(KTMCutCornerShape(cutSize: 14))
        .shadow(color: Color.black.opacity(0.6), radius: 20, x: 0, y: 10)
    }
}
