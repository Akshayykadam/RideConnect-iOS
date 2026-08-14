import Foundation
import SwiftData

/// Manages the SwiftData container and context lifecycle.
final class PersistenceController {
    static let shared = PersistenceController()
    
    let container: ModelContainer
    
    @MainActor
    var containerContext: ModelContext {
        container.mainContext
    }
    
    @MainActor
    var mainContext: ModelContext {
        container.mainContext
    }
    
    private init() {
        let schema = Schema([
            DeviceModel.self,
            RideModel.self,
            GPSPointModel.self,
            RouteModel.self,
            NavigationSessionModel.self,
            SegmentModel.self,
            SegmentEffortModel.self,
            FuelEntryModel.self,
            ServiceExpenseModel.self
        ])
        
        let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: false)
        
        do {
            container = try ModelContainer(for: schema, configurations: [config])
        } catch {
            fatalError("Could not create ModelContainer: \(error.localizedDescription)")
        }
    }
}
