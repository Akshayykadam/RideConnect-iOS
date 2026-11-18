import Foundation
import SwiftData
import UIKit
import Combine

// ═══════════════════════════════════════════════════════════════════
//  FuelViewModel — Business Logic for Fuel & Service History
// ═══════════════════════════════════════════════════════════════════

@MainActor
final class FuelViewModel: ObservableObject {

    // ─── Published State ─────────────────────────────────────────────
    @Published var fuelEntries: [FuelEntryModel] = []
    @Published var serviceExpenses: [ServiceExpenseModel] = []
    @Published var currencySymbol: String = UserDefaults.standard.string(forKey: "app_currency_symbol") ?? "₹"
    @Published var currencyCode: String = UserDefaults.standard.string(forKey: "app_currency_code") ?? "INR"

    // ─── Computed KPIs (auto-refresh on data changes) ────────────────
    var totalFuelSpend: Double { fuelEntries.reduce(0) { $0 + $1.totalCost } }
    var totalServiceSpend: Double { serviceExpenses.reduce(0) { $0 + $1.amount } }
    var grandTotalSpend: Double { totalFuelSpend + totalServiceSpend }

    /// Average fuel efficiency across consecutive full-tank fill-ups (km/L)
    var avgEfficiencyKmL: Double? {
        let full = fuelEntries.filter { $0.isFull }.sorted { $0.odometer < $1.odometer }
        guard full.count >= 2 else { return nil }
        var totalKm = 0.0
        var totalL  = 0.0
        for i in 1 ..< full.count {
            let km = full[i].odometer - full[i-1].odometer
            guard km > 0 else { continue }
            totalKm += km
            totalL  += full[i].amountLitres
        }
        guard totalL > 0 else { return nil }
        return totalKm / totalL
    }

    /// Total km driven derived from odometer range
    var totalKm: Double? {
        let sorted = fuelEntries.sorted { $0.odometer < $1.odometer }
        guard let first = sorted.first, let last = sorted.last, last.odometer > first.odometer else { return nil }
        return last.odometer - first.odometer
    }

    /// Cost per km (total fuel spend / total km)
    var costPerKm: Double? {
        guard let km = totalKm, km > 0 else { return nil }
        return totalFuelSpend / km
    }

    // ─── Monthly Spend Aggregation ────────────────────────────────────
    struct MonthBucket: Identifiable {
        let id: String
        let label: String          // "Aug 25"
        let fuelSpend: Double
        let serviceSpend: Double
        var total: Double { fuelSpend + serviceSpend }
    }

    var monthlyBuckets: [MonthBucket] {
        let cal = Calendar.current
        let now = Date()
        var buckets: [MonthBucket] = []
        let fmt = DateFormatter()
        fmt.dateFormat = "MMM yy"

        for offset in stride(from: -5, through: 0, by: 1) {
            guard let month = cal.date(byAdding: .month, value: offset, to: now) else { continue }
            let comps = cal.dateComponents([.year, .month], from: month)

            let fuel = fuelEntries.filter {
                let c = cal.dateComponents([.year, .month], from: $0.date)
                return c.year == comps.year && c.month == comps.month
            }.reduce(0.0) { $0 + $1.totalCost }

            let svc = serviceExpenses.filter {
                let c = cal.dateComponents([.year, .month], from: $0.date)
                return c.year == comps.year && c.month == comps.month
            }.reduce(0.0) { $0 + $1.amount }

            buckets.append(MonthBucket(id: "\(comps.year!)-\(comps.month!)",
                                       label: fmt.string(from: month),
                                       fuelSpend: fuel,
                                       serviceSpend: svc))
        }
        return buckets
    }

    // ─── Dependencies ────────────────────────────────────────────────
    private let context: ModelContext

    init(context: ModelContext? = nil) {
        self.context = context ?? PersistenceController.shared.containerContext
        loadAll()
    }

    // ─── Load ─────────────────────────────────────────────────────────
    func loadAll() {
        do {
            let fuelDescriptor = FetchDescriptor<FuelEntryModel>(
                sortBy: [SortDescriptor(\.date, order: .reverse)]
            )
            fuelEntries = try context.fetch(fuelDescriptor)

            let svcDescriptor = FetchDescriptor<ServiceExpenseModel>(
                sortBy: [SortDescriptor(\.date, order: .reverse)]
            )
            serviceExpenses = try context.fetch(svcDescriptor)
        } catch {
            print("[FuelViewModel] load error: \(error)")
        }
    }

    // ─── Fuel CRUD ────────────────────────────────────────────────────
    func addFuelEntry(date: Date,
                      odometer: Double,
                      amountLitres: Double,
                      pricePerLitre: Double,
                      totalCost: Double,
                      isFull: Bool,
                      imageData: Data? = nil,
                      notes: String?) {
        let path = imageData.flatMap { saveReceiptImage(data: $0) }
        let entry = FuelEntryModel(date: date,
                                   odometer: odometer,
                                   amountLitres: amountLitres,
                                   pricePerLitre: pricePerLitre,
                                   totalCost: totalCost,
                                   isFull: isFull,
                                   receiptImagePath: path,
                                   notes: notes?.isEmpty == true ? nil : notes)
        context.insert(entry)
        save()
        loadAll()
    }

    func deleteFuelEntry(_ entry: FuelEntryModel) {
        context.delete(entry)
        save()
        loadAll()
    }

    // ─── Service CRUD ─────────────────────────────────────────────────
    func addServiceExpense(date: Date,
                           title: String,
                           serviceType: String,
                           amount: Double,
                           odometer: Double?,
                           imageData: Data?,
                           notes: String?) {
        let path = imageData.flatMap { saveReceiptImage(data: $0) }
        let expense = ServiceExpenseModel(date: date,
                                          title: title,
                                          serviceType: serviceType,
                                          amount: amount,
                                          odometer: odometer,
                                          receiptImagePath: path,
                                          notes: notes?.isEmpty == true ? nil : notes)
        context.insert(expense)
        save()
        loadAll()
    }

    func deleteServiceExpense(_ expense: ServiceExpenseModel) {
        // Clean up stored bill image
        if let path = expense.receiptImagePath {
            try? FileManager.default.removeItem(atPath: path)
        }
        context.delete(expense)
        save()
        loadAll()
    }

    // ─── Image Persistence ────────────────────────────────────────────
    /// Saves a JPEG to Documents/bills/ and returns the file path.
    func saveReceiptImage(data: Data) -> String? {
        let billsDir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("bills", isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: billsDir, withIntermediateDirectories: true)
        } catch { return nil }

        let filename = "\(UUID().uuidString).jpg"
        let fileURL = billsDir.appendingPathComponent(filename)
        do {
            try data.write(to: fileURL)
            return fileURL.path
        } catch {
            return nil
        }
    }

    // ─── Private ─────────────────────────────────────────────────────
    private func save() {
        do { try context.save() } catch { print("[FuelViewModel] save error: \(error)") }
    }
}

// ─── Formatting Helpers ───────────────────────────────────────────────

extension FuelViewModel {
    func setCurrency(symbol: String, code: String) {
        currencySymbol = symbol
        currencyCode = code
        UserDefaults.standard.set(symbol, forKey: "app_currency_symbol")
        UserDefaults.standard.set(code, forKey: "app_currency_code")
    }

    func formatCurrency(_ val: Double) -> String {
        let f = NumberFormatter()
        f.numberStyle = .currency
        f.currencySymbol = currencySymbol
        f.maximumFractionDigits = 0
        return f.string(from: NSNumber(value: val)) ?? "\(currencySymbol)\(Int(val))"
    }

    func formatEfficiency(_ kmL: Double, useMetric: Bool) -> String {
        if useMetric {
            return String(format: "%.1f km/L", kmL)
        } else {
            return String(format: "%.1f MPG", kmL * 2.35215)
        }
    }

    func formatCostPerKm(_ c: Double, useMetric: Bool) -> String {
        if useMetric {
            return String(format: "%@%.2f/km", currencySymbol, c)
        } else {
            return String(format: "%@%.2f/mi", currencySymbol, c * 1.60934)
        }
    }
}
