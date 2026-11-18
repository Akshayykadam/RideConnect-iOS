import Foundation
import ActivityKit

/// Shared ActivityAttributes definition for KTM Turn-by-Turn Navigation Live Activity & Dynamic Island.
public struct KTMNavigationActivityAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable {
        public var turnIconName: String       // SF symbol name (e.g. "arrow.turn.up.right")
        public var turnInstruction: String    // e.g. "Turn right onto Grand Ridge Rd"
        public var distanceToTurn: String     // e.g. "250 m"
        public var remainingDistance: String  // e.g. "14.2 km"
        public var etaFormatted: String       // e.g. "18 min"
        public var speedKmh: Int              // e.g. 74
        public var leanAngleText: String      // e.g. "28° R"
        public var isRerouting: Bool
        
        public init(
            turnIconName: String,
            turnInstruction: String,
            distanceToTurn: String,
            remainingDistance: String,
            etaFormatted: String,
            speedKmh: Int = 0,
            leanAngleText: String = "",
            isRerouting: Bool = false
        ) {
            self.turnIconName = turnIconName
            self.turnInstruction = turnInstruction
            self.distanceToTurn = distanceToTurn
            self.remainingDistance = remainingDistance
            self.etaFormatted = etaFormatted
            self.speedKmh = speedKmh
            self.leanAngleText = leanAngleText
            self.isRerouting = isRerouting
        }
    }
    
    public var destinationTitle: String
    public var bikeModel: String
    
    public init(destinationTitle: String, bikeModel: String = "KTM Motorcycle") {
        self.destinationTitle = destinationTitle
        self.bikeModel = bikeModel
    }
}
