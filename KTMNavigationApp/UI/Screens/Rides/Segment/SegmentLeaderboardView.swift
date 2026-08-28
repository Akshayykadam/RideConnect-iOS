import SwiftUI

struct SegmentLeaderboardView: View {
    let segmentId: UUID
    @StateObject private var viewModel = SegmentLeaderboardViewModel()
    @ObservedObject private var langManager = LanguageManager.shared
    
    private let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .short
        formatter.timeStyle = .none
        return formatter
    }()
    
    var body: some View {
        ZStack {
            KTMColors.black.edgesIgnoringSafeArea(.all)
            
            VStack(spacing: 20) {
                if let segment = viewModel.segment {
                    // Segment Info Header
                    KTMCard {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(segment.name)
                                .font(KTMFonts.titleMedium(size: 20))
                                .foregroundColor(KTMColors.textPrimary)
                            
                            HStack {
                                Text("\(KTMString("rides_stat_distance")): \(String(format: "%.1f m", segment.distanceMeters))")
                                    .font(KTMFonts.bodyRegular(size: 13))
                                    .foregroundColor(KTMColors.textSecondary)
                                Spacer()
                                Text(KTMString("rides_view_leaderboard"))
                                    .font(KTMFonts.labelSmall(size: 10))
                                    .foregroundColor(KTMColors.orange)
                            }
                        }
                    }
                    .padding(.horizontal)
                    
                    // Efforts list
                    ScrollView {
                        LazyVStack(spacing: 12) {
                            if viewModel.efforts.isEmpty {
                                VStack(spacing: 12) {
                                    Image(systemName: "flag.fill")
                                        .font(.system(size: 44))
                                        .foregroundColor(KTMColors.surfaceHighlight)
                                    Text(KTMString("segment_no_attempts"))
                                        .font(KTMFonts.bodyRegular(size: 14))
                                        .foregroundColor(KTMColors.textSecondary)
                                }
                                .padding(.top, 64)
                            } else {
                                ForEach(0..<viewModel.efforts.count, id: \.self) { idx in
                                    let effort = viewModel.efforts[idx]
                                    KTMCard {
                                        HStack {
                                            // Position
                                            ZStack {
                                                Circle()
                                                    .fill(idx == 0 ? KTMColors.orange : KTMColors.surfaceHighlight)
                                                    .frame(width: 32, height: 32)
                                                Text("\(idx + 1)")
                                                    .font(KTMFonts.bodyBold(size: 13))
                                                    .foregroundColor(idx == 0 ? KTMColors.black : KTMColors.textPrimary)
                                            }
                                            .padding(.trailing, 8)
                                            
                                            VStack(alignment: .leading, spacing: 4) {
                                                Text(dateFormatter.string(from: effort.startTime))
                                                    .font(KTMFonts.bodyBold(size: 14))
                                                    .foregroundColor(KTMColors.textPrimary)
                                                Text("Max: \(UnitFormatter.formatSpeed(kmh: effort.maxSpeedKmh, decimals: 1))")
                                                    .font(KTMFonts.bodyRegular(size: 12))
                                                    .foregroundColor(KTMColors.textSecondary)
                                            }
                                            Spacer()
                                            
                                            VStack(alignment: .trailing, spacing: 4) {
                                                Text(String(format: "%.1fs", Double(effort.durationMs) / 1000.0))
                                                    .font(KTMFonts.titleLarge(size: 18))
                                                    .foregroundColor(KTMColors.orange)
                                                Text("Avg: \(UnitFormatter.formatSpeed(kmh: effort.avgSpeedKmh, decimals: 1))")
                                                    .font(KTMFonts.labelSmall(size: 9))
                                                    .foregroundColor(KTMColors.textSecondary)
                                            }
                                        }
                                    }
                                }
                            }
                        }
                        .padding(.horizontal)
                    }
                } else {
                    ProgressView()
                }
            }
        }
        .navigationBarTitle(KTMString("segment_standings_title"), displayMode: .inline)
        .onAppear {
            viewModel.loadLeaderboard(segmentId: segmentId)
        }
    }
}
