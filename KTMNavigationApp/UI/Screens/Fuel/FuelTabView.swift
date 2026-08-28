import SwiftUI

// ═══════════════════════════════════════════════════════════════════
//  FuelTabView — Fuel & Service History Tab
// ═══════════════════════════════════════════════════════════════════

struct FuelTabView: View {
    @StateObject private var viewModel = FuelViewModel()
    @ObservedObject private var langManager = LanguageManager.shared
    @AppStorage("ktm_selected_bike") private var selectedBike = "DUKE_390"
    @AppStorage("use_metric") private var useMetric = true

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
        default:            return selectedBike.replacingOccurrences(of: "_", with: " ")
        }
    }

    var body: some View {
        ZStack {
            KTMColors.black.edgesIgnoringSafeArea(.all)

            VStack(spacing: 0) {
                // ─── Header ───────────────────────────────────────────────
                HStack {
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
                                            .clipShape(KTMCutCornerShape(cutSize: 4))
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
                        .clipShape(KTMCutCornerShape(cutSize: 10))
                        .overlay(KTMCutCornerShape(cutSize: 10).stroke(KTMColors.surfaceHighlight, lineWidth: 1))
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
                            // Cost per km
                            FuelKPICell(icon: "chart.line.downtrend.xyaxis",
                                        label: KTMString("fuel_kpi_cost_km"),
                                        value: viewModel.costPerKm.map { viewModel.formatCostPerKm($0, useMetric: useMetric) } ?? "—",
                                        accent: KTMColors.warning)
                        }
                        .padding(.horizontal, 24)

                        // ─── Action Buttons ───────────────────────────────────
                        HStack(spacing: 10) {
                            KTMButton(text: KTMString("fuel_btn_add_fuel"), icon: "fuelpump.fill") {
                                KTMHaptics.medium()
                                showAddFuel = true
                            }
                            KTMButton(text: KTMString("fuel_btn_add_service"), icon: "wrench.and.screwdriver.fill", outlined: true) {
                                KTMHaptics.medium()
                                showAddService = true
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
                        .clipShape(KTMCutCornerShape(cutSize: 8, topLeading: false, topTrailing: true, bottomLeading: true, bottomTrailing: false))
                        .overlay(KTMCutCornerShape(cutSize: 8, topLeading: false, topTrailing: true, bottomLeading: true, bottomTrailing: false).stroke(KTMColors.surfaceHighlight, lineWidth: 1))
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
                                    ServiceExpenseRow(expense: expense, viewModel: viewModel) {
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

                        Spacer().frame(height: 20)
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
        .clipShape(KTMCutCornerShape(cutSize: 8))
        .overlay(KTMCutCornerShape(cutSize: 8).stroke(KTMColors.surfaceHighlight, lineWidth: 1))
    }
}

// ─── Fuel Entry Row Card ──────────────────────────────────────────────

private struct FuelEntryRow: View {
    let entry: FuelEntryModel
    @ObservedObject var viewModel: FuelViewModel
    let useMetric: Bool
    let onDelete: () -> Void

    private let dateFormatter: DateFormatter = {
        let f = DateFormatter(); f.dateFormat = "dd MMM yyyy"; return f
    }()

    var body: some View {
        HStack(spacing: 14) {
            // Left accent strip
            Rectangle()
                .fill(KTMColors.orangeGradient)
                .frame(width: 3)
                .clipShape(Capsule())

            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(dateFormatter.string(from: entry.date))
                        .font(KTMFonts.titleMedium(size: 13))
                        .foregroundColor(KTMColors.textPrimary)

                    if entry.isFull {
                        Text(KTMString("fuel_entry_full_badge"))
                            .font(KTMFonts.labelSmall(size: 8))
                            .foregroundColor(KTMColors.black)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(KTMColors.success)
                            .clipShape(KTMCutCornerShape(cutSize: 4))
                    }

                    Spacer()

                    Text(viewModel.formatCurrency(entry.totalCost))
                        .font(KTMFonts.titleLarge(size: 16))
                        .foregroundColor(KTMColors.orange)
                }

                HStack(spacing: 16) {
                    FuelMetaChip(icon: "gauge.open.with.lines.needle.33percent", label: "\(String(format: "%.0f", entry.odometer)) km")
                    FuelMetaChip(icon: "drop.fill", label: String(format: "%.1f L", entry.amountLitres))
                    FuelMetaChip(icon: "indianrupeesign", label: String(format: "₹%.1f/L", entry.pricePerLitre))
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
        .clipShape(KTMCutCornerShape(cutSize: 8))
        .overlay(KTMCutCornerShape(cutSize: 8).stroke(KTMColors.surfaceHighlight, lineWidth: 1))
    }
}

// ─── Service Expense Row Card ─────────────────────────────────────────

private struct ServiceExpenseRow: View {
    let expense: ServiceExpenseModel
    @ObservedObject var viewModel: FuelViewModel
    let onViewBill: () -> Void
    let onDelete: () -> Void

    private let dateFormatter: DateFormatter = {
        let f = DateFormatter(); f.dateFormat = "dd MMM yyyy"; return f
    }()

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
                    FuelMetaChip(icon: "calendar", label: dateFormatter.string(from: expense.date))
                    if let odo = expense.odometer {
                        FuelMetaChip(icon: "gauge.open.with.lines.needle.33percent", label: "\(String(format: "%.0f", odo)) km")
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
                            .clipShape(KTMCutCornerShape(cutSize: 4))
                            .overlay(KTMCutCornerShape(cutSize: 4).stroke(KTMColors.orange.opacity(0.3), lineWidth: 1))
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
        .clipShape(KTMCutCornerShape(cutSize: 8))
        .overlay(KTMCutCornerShape(cutSize: 8).stroke(KTMColors.surfaceHighlight, lineWidth: 1))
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
