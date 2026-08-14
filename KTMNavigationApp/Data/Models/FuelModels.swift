import Foundation
import SwiftData

// ═══════════════════════════════════════════════════════════════════
//  FUEL & SERVICE EXPENSE — SwiftData Schemas
// ═══════════════════════════════════════════════════════════════════

/// A single fuel fill-up event.
@Model
final class FuelEntryModel {
    var id: UUID = UUID()
    var date: Date
    /// Odometer reading at fill-up (km)
    var odometer: Double
    /// Litres added
    var amountLitres: Double
    /// Price per litre (local currency)
    var pricePerLitre: Double
    /// Total cost (amountLitres × pricePerLitre, or overridden)
    var totalCost: Double
    /// Whether the tank was filled to the brim
    var isFull: Bool
    /// File-system path of the attached pump / bill photo
    var receiptImagePath: String?
    var notes: String?

    init(date: Date = Date(),
         odometer: Double,
         amountLitres: Double,
         pricePerLitre: Double,
         totalCost: Double,
         isFull: Bool = true,
         receiptImagePath: String? = nil,
         notes: String? = nil) {
        self.date = date
        self.odometer = odometer
        self.amountLitres = amountLitres
        self.pricePerLitre = pricePerLitre
        self.totalCost = totalCost
        self.isFull = isFull
        self.receiptImagePath = receiptImagePath
        self.notes = notes
    }
}

/// A bike service or maintenance expense record.
@Model
final class ServiceExpenseModel {
    var id: UUID = UUID()
    var date: Date
    /// Short service title shown on the card (e.g. "Engine Oil Change")
    var title: String
    /// Quick-select category chip value
    var serviceType: String          // "OIL_CHANGE" | "TYRE" | "BRAKE" | "CHAIN" | "GENERAL" | "CUSTOM"
    /// Amount spent in local currency
    var amount: Double
    /// Odometer at service time (optional)
    var odometer: Double?
    /// File-system path of the attached bill photo (saved in app documents)
    var receiptImagePath: String?
    var notes: String?

    init(date: Date = Date(),
         title: String,
         serviceType: String = "GENERAL",
         amount: Double,
         odometer: Double? = nil,
         receiptImagePath: String? = nil,
         notes: String? = nil) {
        self.date = date
        self.title = title
        self.serviceType = serviceType
        self.amount = amount
        self.odometer = odometer
        self.receiptImagePath = receiptImagePath
        self.notes = notes
    }
}
