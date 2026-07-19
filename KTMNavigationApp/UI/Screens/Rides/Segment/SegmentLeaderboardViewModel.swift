import Foundation
import Combine
import SwiftData

@MainActor
final class SegmentLeaderboardViewModel: ObservableObject {
    @Published var segment: SegmentModel?
    @Published var efforts: [SegmentEffortModel] = []
    
    private let context = PersistenceController.shared.containerContext
    
    func loadLeaderboard(segmentId: UUID) {
        let segPredicate = #Predicate<SegmentModel> { $0.id == segmentId }
        var segDesc = FetchDescriptor<SegmentModel>(predicate: segPredicate)
        segDesc.fetchLimit = 1
        
        if let found = try? context.fetch(segDesc).first {
            self.segment = found
            
            // Fetch efforts sorted by durationMs ascending
            let effortPredicate = #Predicate<SegmentEffortModel> {
                $0.segment?.id == segmentId
            }
            var effortDesc = FetchDescriptor<SegmentEffortModel>(
                predicate: effortPredicate,
                sortBy: [SortDescriptor(\.durationMs, order: .forward)]
            )
            
            self.efforts = (try? context.fetch(effortDesc)) ?? []
        }
    }
}
