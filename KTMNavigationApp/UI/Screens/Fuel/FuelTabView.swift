import SwiftUI

// ═══════════════════════════════════════════════════════════════════
//  FuelTabView — Fuel & Service History Tab
// ═══════════════════════════════════════════════════════════════════

struct CurrencyOption: Identifiable, Hashable {
    let id: String         // e.g. "INR"
    let symbol: String     // e.g. "₹"
    let name: String       // e.g. "Indian Rupee"
    let flag: String       // e.g. "🇮🇳"
}

let availableCurrencies: [CurrencyOption] = [
    CurrencyOption(id: "INR", symbol: "₹", name: "Indian Rupee", flag: "🇮🇳"),
    CurrencyOption(id: "USD", symbol: "$", name: "US Dollar", flag: "🇺🇸"),
    CurrencyOption(id: "EUR", symbol: "€", name: "Euro", flag: "🇪🇺"),
    CurrencyOption(id: "GBP", symbol: "£", name: "British Pound", flag: "🇬🇧"),
    CurrencyOption(id: "AUD", symbol: "A$", name: "Australian Dollar", flag: "🇦🇺"),
    CurrencyOption(id: "CAD", symbol: "C$", name: "Canadian Dollar", flag: "🇨🇦"),
    CurrencyOption(id: "JPY", symbol: "¥", name: "Japanese Yen", flag: "🇯🇵"),
    CurrencyOption(id: "CHF", symbol: "CHF", name: "Swiss Franc", flag: "🇨🇭"),
    CurrencyOption(id: "ZAR", symbol: "R", name: "South African Rand", flag: "🇿🇦"),
    CurrencyOption(id: "SEK", symbol: "kr", name: "Swedish Krona", flag: "🇸🇪"),
    CurrencyOption(id: "AED", symbol: "AED", name: "UAE Dirham", flag: "🇦🇪")
]

struct FuelTabView: View {
    @StateObject private var viewModel = FuelViewModel()
    @ObservedObject private var langManager = LanguageManager.shared
    @AppStorage("ktm_selected_bike") private var selectedBike = "DUKE_390"
    @AppStorage("use_metric") private var useMetric = true
    @AppStorage("app_currency_symbol") private var currencySymbol = "₹"
    @AppStorage("app_currency_code") private var currencyCode = "INR"

    @State private var selectedSubTab = 0   // 0: ALL  1: FUEL  2: SERVICES
    @State private var showAddFuel = false
    @State private var showAddService = false
    @State private var billViewerPath: String? = nil

    private var bikeName: String {
        switch selectedBike {
        case "DUKE_390":    return "KTM Duke 390"
        case "RC_390":      return "KTM RC 390"
        case "ADVENTURE_390": return "KTM Adventure 390"
        case "DUKE_200":    return "KTM Duke 200"
        case "DUKE_250":    return "KTM Duke 250"
        case "RC_200":      return "KTM RC 200"
        case "ENDURO_390":  return "KTM 390 Enduro R"
        case "SMC_R":       return "KTM 390 SMC R"
        default:            return selectedBike.replacingOccurrences(of: "_", with: " ")
        }
    }

    var body: some View {
        ZStack {
            KTMColors.black.edgesIgnoringSafeArea(.all)

            VStack(spacing: 0) {
                // ─── Header ───────────────────────────────────────────────
                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(KTMString("fuel_header_title"))
                            .font(KTMFonts.titleLarge(size: 24))
                            .foregroundColor(KTMColors.textPrimary)
                            .tracking(1.5)
                        Text(KTMString("fuel_header_sub"))
                            .font(KTMFonts.bodyRegular(size: 13))
                            .foregroundColor(KTMColors.textSecondary)
                    }
                    Spacer()
                    
                    // Currency Selection Dropdown Menu
                    Menu {
                        ForEach(availableCurrencies) { cur in
                            Button(action: {
                                KTMHaptics.selection()
                                currencySymbol = cur.symbol
                                currencyCode = cur.id
                                viewModel.setCurrency(symbol: cur.symbol, code: cur.id)
                            }) {
                                HStack {
                                    Text("\(cur.flag) \(cur.symbol) \(cur.id) — \(cur.name)")
                                    if currencyCode == cur.id {
                                        Image(systemName: "checkmark")
                                    }
                                }
                            }
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Text(currencySymbol)
                                .font(KTMFonts.blender(.heavy, size: 14))
                                .foregroundColor(KTMColors.orange)
                            Text(currencyCode)
                                .font(KTMFonts.blender(.bold, size: 11))
                                .foregroundColor(KTMColors.textSecondary)
                            Image(systemName: "chevron.up.chevron.down")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundColor(KTMColors.textTertiary)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .background(Color(red: 0.12, green: 0.13, blue: 0.16))
                        .clipShape(Capsule())
                    }
                }
                .padding(.horizontal, 24)
                .padding(.top, 16)
                .padding(.bottom, 16)

                // Technical Separator
                Rectangle()
                    .fill(LinearGradient(colors: [.clear, KTMColors.surfaceHighlight, .clear],
                                        startPoint: .leading, endPoint: .trailing))
                    .frame(height: 1)

                ScrollView {
                    VStack(spacing: 20) {
                        Spacer().frame(height: 8)

                        // ─── Bike Hero Card ───────────────────────────────────
                        let bike = getBikeDetails(for: selectedBike)

                        VStack(spacing: 0) {
                            // Orange accent bar
                            Rectangle()
                                .fill(KTMColors.orangeGradient)
                                .frame(height: 3)

                            HStack(alignment: .center, spacing: 12) {
                                VStack(alignment: .leading, spacing: 5) {
                                    Text(bike.displayName)
                                        .font(KTMFonts.titleLarge(size: 16))
                                        .foregroundColor(KTMColors.textPrimary)
                                        .tracking(1.0)
                                        .fixedSize(horizontal: false, vertical: true)
                                        .lineLimit(2)
                                    
                                    HStack(spacing: 6) {
                                        Text(KTMString("fuel_petrol_badge"))
                                            .font(KTMFonts.labelSmall(size: 9))
                                            .foregroundColor(KTMColors.black)
                                            .padding(.horizontal, 7)
                                            .padding(.vertical, 3)
                                            .background(KTMColors.orange)
                                            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                                        Text(KTMString("fuel_single_tank_badge"))
                                            .font(KTMFonts.labelSmall(size: 9))
                                            .foregroundColor(KTMColors.textTertiary)
                                            .tracking(0.5)
                                    }

                                    Spacer().frame(height: 2)

                                    // Grand total spend
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(viewModel.formatCurrency(viewModel.grandTotalSpend))
                                            .font(KTMFonts.titleLarge(size: 18))
                                            .foregroundColor(KTMColors.orange)
                                        Text(KTMString("fuel_total_spent"))
                                            .font(KTMFonts.labelSmall(size: 9))
                                            .foregroundColor(KTMColors.textTertiary)
                                            .tracking(0.8)
                                    }
                                }

                                Spacer()

                                // Selected Bike Render Image
                                KTMImage.bikeImage(named: bike.imageName)
                                    .frame(width: 140, height: 90)
                                    .shadow(color: Color.black.opacity(0.4), radius: 6, x: 0, y: 3)
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 14)
                            .background(KTMColors.darkGray)
                        }
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .shadow(color: Color.black.opacity(0.3), radius: 8, x: 0, y: 3)
                        .padding(.horizontal, 24)

                        // ─── KPI Grid ─────────────────────────────────────────
                        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                            // Total Fuel
                            FuelKPICell(icon: "fuelpump.fill",
                                        label: KTMString("fuel_kpi_fuel"),
                                        value: viewModel.formatCurrency(viewModel.totalFuelSpend),
                                        accent: KTMColors.orange)
                            // Total Service
                            FuelKPICell(icon: "wrench.and.screwdriver.fill",
                                        label: KTMString("fuel_kpi_service"),
                                        value: viewModel.formatCurrency(viewModel.totalServiceSpend),
                                        accent: KTMColors.info)
                            // Efficiency
                            FuelKPICell(icon: "gauge.with.dots.needle.67percent",
                                        label: KTMString("fuel_kpi_efficiency"),
                                        value: viewModel.avgEfficiencyKmL.map { viewModel.formatEfficiency($0, useMetric: useMetric) } ?? "—",
                                        accent: KTMColors.success)
                            // Cost per distance
                            FuelKPICell(icon: "chart.line.downtrend.xyaxis",
                                        label: useMetric ? KTMString("fuel_kpi_cost_km") : "COST / MI",
                                        value: viewModel.costPerKm.map { viewModel.formatCostPerKm($0, useMetric: useMetric) } ?? "—",
                                        accent: KTMColors.warning)
                        }
                        .padding(.horizontal, 24)

                        // ─── Action Buttons ───────────────────────────────────
                        HStack(spacing: 12) {
                            KTMTactileButton(action: {
                                showAddFuel = true
                            }) {
                                HStack(spacing: 8) {
                                    Text(KTMString("fuel_btn_add_fuel"))
                                        .font(KTMFonts.titleLarge(size: 15))
                                    Image(systemName: "fuelpump.fill")
                                        .font(.system(size: 14, weight: .bold))
                                }
                                .foregroundColor(KTMColors.black)
                                .padding(.vertical, 16)
                                .frame(maxWidth: .infinity)
                                .background(KTMColors.orange)
                                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                                .shadow(color: KTMColors.orange.opacity(0.25), radius: 8, x: 0, y: 3)
                            }

                            KTMTactileButton(action: {
                                showAddService = true
                            }) {
                                HStack(spacing: 8) {
                                    Text(KTMString("fuel_btn_add_service"))
                                        .font(KTMFonts.titleLarge(size: 15))
                                    Image(systemName: "wrench.and.screwdriver.fill")
                                        .font(.system(size: 14, weight: .bold))
                                }
                                .foregroundColor(KTMColors.orange)
                                .padding(.vertical, 16)
                                .frame(maxWidth: .infinity)
                                .background(Color(red: 0.12, green: 0.13, blue: 0.16))
                                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                            }
                        }
                        .padding(.horizontal, 24)

                        // ─── Sub-Tab Selector ─────────────────────────────────
                        HStack(spacing: 0) {
                            SubTabButton(label: KTMString("fuel_subtab_all"), index: 0, selected: $selectedSubTab)
                            SubTabButton(label: KTMString("fuel_subtab_fuel"), index: 1, selected: $selectedSubTab)
                            SubTabButton(label: KTMString("fuel_subtab_services"), index: 2, selected: $selectedSubTab)
                        }
                        .background(KTMColors.darkGray)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .padding(.horizontal, 24)

                        // ─── Activity List ────────────────────────────────────
                        LazyVStack(spacing: 10) {
                            if selectedSubTab == 0 || selectedSubTab == 1 {
                                ForEach(viewModel.fuelEntries) { entry in
                                    FuelEntryRow(entry: entry, viewModel: viewModel, useMetric: useMetric) {
                                        viewModel.deleteFuelEntry(entry)
                                    }
                                }
                            }

                            if selectedSubTab == 0 || selectedSubTab == 2 {
                                ForEach(viewModel.serviceExpenses) { expense in
                                    ServiceExpenseRow(expense: expense, viewModel: viewModel, useMetric: useMetric) {
                                        billViewerPath = expense.receiptImagePath
                                    } onDelete: {
                                        viewModel.deleteServiceExpense(expense)
                                    }
                                }
                            }

                            if filteredEmpty {
                                VStack(spacing: 16) {
                                    ZStack {
                                        Circle()
                                            .fill(KTMColors.darkGray)
                                            .frame(width: 72, height: 72)
                                        Image(systemName: selectedSubTab == 1 ? "fuelpump" : "wrench.and.screwdriver")
                                            .font(.system(size: 28, weight: .semibold))
                                            .foregroundColor(KTMColors.orange)
                                    }
                                    Text(selectedSubTab == 1 ? KTMString("fuel_empty_fuel_title") : selectedSubTab == 2 ? KTMString("fuel_empty_service_title") : KTMString("fuel_empty_all_title"))
                                        .font(KTMFonts.titleLarge(size: 17))
                                        .foregroundColor(KTMColors.textPrimary)
                                    Text(selectedSubTab == 1 ? KTMString("fuel_empty_fuel_desc") : selectedSubTab == 2 ? KTMString("fuel_empty_service_desc") : KTMString("fuel_empty_all_desc"))
                                        .font(KTMFonts.bodyRegular(size: 13))
                                        .foregroundColor(KTMColors.textSecondary)
                                        .multilineTextAlignment(.center)
                                        .padding(.horizontal, 32)
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 40)
                            }
                        }
                        .padding(.horizontal, 24)

                        Spacer().frame(height: 110)
                    }
                }
            }

            // ─── Full-screen bill viewer overlay ─────────────────────────
            if let path = billViewerPath {
                BillPhotoViewer(imagePath: path) {
                    withAnimation { billViewerPath = nil }
                }
                .transition(.opacity)
                .zIndex(10)
            }
        }
        .sheet(isPresented: $showAddFuel) {
            AddFuelSheet(viewModel: viewModel)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showAddService) {
            AddServiceSheet(viewModel: viewModel)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
        .onReceive(NotificationCenter.default.publisher(for: Notification.Name("open_fuel_sheet")).receive(on: RunLoop.main)) { _ in
            showAddFuel = true
        }
        .onReceive(NotificationCenter.default.publisher(for: Notification.Name("open_service_sheet")).receive(on: RunLoop.main)) { _ in
            showAddService = true
        }
    }

    private var filteredEmpty: Bool {
        switch selectedSubTab {
        case 1: return viewModel.fuelEntries.isEmpty
        case 2: return viewModel.serviceExpenses.isEmpty
        default: return viewModel.fuelEntries.isEmpty && viewModel.serviceExpenses.isEmpty
        }
    }
}

// ─── Sub-Tab Button ───────────────────────────────────────────────────

private struct SubTabButton: View {
    let label: String
    let index: Int
    @Binding var selected: Int
    var body: some View {
        KTMTactileButton(action: {
            withAnimation(.spring(response: 0.25, dampingFraction: 0.75)) { selected = index }
        }) {
            Text(label)
                .font(KTMFonts.titleMedium(size: 12))
                .foregroundColor(selected == index ? KTMColors.black : KTMColors.textPrimary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(selected == index ? KTMColors.orange : Color.clear)
        }
        .frame(maxWidth: .infinity)
    }
}

// ─── KPI Cell ─────────────────────────────────────────────────────────

private struct FuelKPICell: View {
    let icon: String
    let label: String
    let value: String
    let accent: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(accent)
                Text(label)
                    .font(KTMFonts.labelSmall(size: 9))
                    .foregroundColor(KTMColors.textTertiary)
                    .tracking(0.8)
            }
            Text(value)
                .font(KTMFonts.titleLarge(size: 17))
                .foregroundColor(KTMColors.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(KTMColors.darkGray)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .shadow(color: Color.black.opacity(0.25), radius: 4, x: 0, y: 2)
    }
}

// ─── Fuel Entry Row Card ──────────────────────────────────────────────

private struct FuelEntryRow: View {
    let entry: FuelEntryModel
    @ObservedObject var viewModel: FuelViewModel
    let useMetric: Bool
    let onDelete: () -> Void

    var body: some View {
        HStack(spacing: 14) {
            // Left accent strip
            Rectangle()
                .fill(KTMColors.orangeGradient)
                .frame(width: 3)
                .clipShape(Capsule())

            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(KTMDateFormatters.dateOnly.string(from: entry.date))
                        .font(KTMFonts.titleMedium(size: 13))
                        .foregroundColor(KTMColors.textPrimary)

                    if entry.isFull {
                        Text(KTMString("fuel_entry_full_badge"))
                            .font(KTMFonts.labelSmall(size: 8))
                            .foregroundColor(KTMColors.black)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(KTMColors.success)
                            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    }

                    Spacer()

                    Text(viewModel.formatCurrency(entry.totalCost))
                        .font(KTMFonts.titleLarge(size: 16))
                        .foregroundColor(KTMColors.orange)
                }

                HStack(spacing: 16) {
                    let odoStr = useMetric ? "\(String(format: "%.0f", entry.odometer)) km" : "\(String(format: "%.0f", entry.odometer * 0.621371)) mi"
                    FuelMetaChip(icon: "gauge.open.with.lines.needle.33percent", label: odoStr)
                    FuelMetaChip(icon: "drop.fill", label: String(format: "%.1f L", entry.amountLitres))
                    FuelMetaChip(icon: "tag.fill", label: String(format: "%@%.2f/L", viewModel.currencySymbol, entry.pricePerLitre))
                }
            }

            Button(action: {
                KTMHaptics.warning()
                onDelete()
            }) {
                Image(systemName: "trash")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(KTMColors.textTertiary)
                    .padding(8)
            }
        }
        .padding(.vertical, 12)
        .padding(.trailing, 10)
        .padding(.leading, 12)
        .background(KTMColors.darkGray)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .shadow(color: Color.black.opacity(0.25), radius: 4, x: 0, y: 2)
    }
}

// ─── Service Expense Row Card ─────────────────────────────────────────

private struct ServiceExpenseRow: View {
    let expense: ServiceExpenseModel
    @ObservedObject var viewModel: FuelViewModel
    let useMetric: Bool
    let onViewBill: () -> Void
    let onDelete: () -> Void

    private var categoryColor: Color {
        switch expense.serviceType {
        case "OIL_CHANGE": return KTMColors.warning
        case "TYRE":       return KTMColors.info
        case "BRAKE":      return KTMColors.error
        case "CHAIN":      return KTMColors.success
        default:           return KTMColors.textSecondary
        }
    }

    private var categoryIcon: String {
        switch expense.serviceType {
        case "OIL_CHANGE": return "drop.fill"
        case "TYRE":       return "circle.circle"
        case "BRAKE":      return "exclamationmark.circle.fill"
        case "CHAIN":      return "link"
        case "GENERAL":    return "wrench.and.screwdriver.fill"
        default:           return "ellipsis.circle.fill"
        }
    }

    var body: some View {
        HStack(spacing: 14) {
            // Left accent strip
            Rectangle()
                .fill(LinearGradient(colors: [categoryColor, categoryColor.opacity(0.4)],
                                     startPoint: .top, endPoint: .bottom))
                .frame(width: 3)
                .clipShape(Capsule())

            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Image(systemName: categoryIcon)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(categoryColor)
                    Text(expense.title)
                        .font(KTMFonts.titleMedium(size: 13))
                        .foregroundColor(KTMColors.textPrimary)
                        .lineLimit(1)
                    Spacer()
                    Text(viewModel.formatCurrency(expense.amount))
                        .font(KTMFonts.titleLarge(size: 16))
                        .foregroundColor(KTMColors.textPrimary)
                }

                HStack(spacing: 16) {
                    FuelMetaChip(icon: "calendar", label: KTMDateFormatters.dateOnly.string(from: expense.date))
                    if let odo = expense.odometer {
                        let odoStr = useMetric ? "\(String(format: "%.0f", odo)) km" : "\(String(format: "%.0f", odo * 0.621371)) mi"
                        FuelMetaChip(icon: "gauge.open.with.lines.needle.33percent", label: odoStr)
                    }
                    Spacer()
                    // Bill photo chip
                    if expense.receiptImagePath != nil {
                        KTMTactileButton(action: onViewBill) {
                            HStack(spacing: 5) {
                                Image(systemName: "photo.fill")
                                    .font(.system(size: 10, weight: .bold))
                                Text(KTMString("fuel_entry_bill_chip"))
                                    .font(KTMFonts.labelSmall(size: 9))
                                    .tracking(0.5)
                            }
                            .foregroundColor(KTMColors.orange)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(KTMColors.orange.opacity(0.12))
                            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                        }
                    }
                }
            }

            Button(action: {
                KTMHaptics.warning()
                onDelete()
            }) {
                Image(systemName: "trash")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(KTMColors.textTertiary)
                    .padding(8)
            }
        }
        .padding(.vertical, 12)
        .padding(.trailing, 10)
        .padding(.leading, 12)
        .background(KTMColors.darkGray)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .shadow(color: Color.black.opacity(0.25), radius: 4, x: 0, y: 2)
    }
}

// ─── Shared Meta Chip ─────────────────────────────────────────────────

private struct FuelMetaChip: View {
    let icon: String
    let label: String
    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: icon)
                .font(.system(size: 9, weight: .semibold))
                .foregroundColor(KTMColors.textTertiary)
            Text(label)
                .font(KTMFonts.bodyRegular(size: 11))
                .foregroundColor(KTMColors.textSecondary)
        }
    }
}
