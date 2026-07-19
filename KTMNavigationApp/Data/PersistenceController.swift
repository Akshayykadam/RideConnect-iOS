import Foundation
import SwiftData

/// Manages the SwiftData container and context lifecycle.
final class PersistenceController {
    static let shared = PersistenceController()
    
    let container: ModelContainer
    
    var containerContext: ModelContext {
        ModelContext(container)
    }
    
    private init() {
        let schema = Schema([
            DeviceModel.self,
            RideModel.self,
            GPSPointModel.self,
            RouteModel.self,
            NavigationSessionModel.self,
            SegmentModel.self,
            SegmentEffortModel.self
        ])
        
        let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: false)
        
        do {
            container = try ModelContainer(for: schema, configurations: [config])
        } catch {
            fatalError("Could not create ModelContainer: \(error.localizedDescription)")
        }
    }
}
