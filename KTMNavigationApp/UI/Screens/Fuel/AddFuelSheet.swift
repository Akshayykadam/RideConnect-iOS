import SwiftUI
import PhotosUI

// ═══════════════════════════════════════════════════════════════════
//  AddFuelSheet — Bottom sheet for logging a fuel fill-up
//  Modern Borderless KTM Design with Dynamic Currency & Strictly KM
// ═══════════════════════════════════════════════════════════════════

struct AddFuelSheet: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var viewModel: FuelViewModel
    @ObservedObject private var langManager = LanguageManager.shared
    @AppStorage("use_metric") private var useMetric = true

    // Form state
    @State private var date         = Date()
    @State private var odometerText = ""
    @State private var litresText   = ""
    @State private var priceText    = ""
    @State private var totalText    = ""
    @State private var isFull       = true
    @State private var notesText    = ""
    @State private var showDatePicker = false

    // Pump / bill photo
    @State private var selectedPhotoItem: PhotosPickerItem? = nil
    @State private var pumpImageData:   Data?    = nil
    @State private var pumpUIImage:     UIImage? = nil

    // Track which field was last changed so we know which to derive
    private enum LastEdited { case litres, price, total }
    @State private var lastEdited: LastEdited = .litres

    private var canSave: Bool {
        (Double(odometerText) ?? 0) > 0 &&
        (Double(litresText)   ?? 0) > 0 &&
        (Double(totalText)    ?? 0) > 0
    }

    // ── Smart recalculation ──────────────────────────────────────────
    private func onLitresChanged(_ v: String) {
        litresText = v; lastEdited = .litres
        let L = Double(v) ?? 0
        let P = Double(priceText) ?? 0
        let T = Double(totalText) ?? 0
        if L > 0 && P > 0 { totalText = fmt(L * P) }
        else if L > 0 && T > 0 { priceText = fmt(T / L) }
    }

    private func onPriceChanged(_ v: String) {
        priceText = v; lastEdited = .price
        let P = Double(v) ?? 0
        let L = Double(litresText) ?? 0
        let T = Double(totalText)  ?? 0
        if L > 0 && P > 0 { totalText  = fmt(L * P) }
        else if P > 0 && T > 0 { litresText = fmt(T / P) }
    }

    private func onTotalChanged(_ v: String) {
        totalText = v; lastEdited = .total
        let T = Double(v) ?? 0
        let L = Double(litresText) ?? 0
        let P = Double(priceText)  ?? 0
        if T > 0 && L > 0 { priceText  = fmt(T / L) }
        else if T > 0 && P > 0 { litresText = fmt(T / P) }
    }

    private func fmt(_ v: Double) -> String {
        v.truncatingRemainder(dividingBy: 1) == 0
            ? String(Int(v))
            : String(format: "%.2f", v)
    }

    var body: some View {
        ZStack {
            KTMColors.black.edgesIgnoringSafeArea(.all)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {

                    // ─── Header ──────────────────────────────────────────
                    HStack {
                        ZStack {
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(KTMColors.orange.opacity(0.15))
                                .frame(width: 40, height: 40)
                            Image(systemName: "fuelpump.fill")
                                .font(.system(size: 18, weight: .bold))
                                .foregroundColor(KTMColors.orange)
                        }
                        
                        VStack(alignment: .leading, spacing: 2) {
                            Text(KTMString("add_fuel_title"))
                                .font(KTMFonts.titleLarge(size: 18))
                                .foregroundColor(KTMColors.textPrimary)
                                .tracking(1.2)
                            Text(KTMString("add_fuel_sub"))
                                .font(KTMFonts.bodyRegular(size: 11))
                                .foregroundColor(KTMColors.textSecondary)
                        }
                        Spacer()
                        
                        Button(action: { dismiss() }) {
                            ZStack {
                                Circle()
                                    .fill(Color(red: 0.15, green: 0.16, blue: 0.18))
                                    .frame(width: 32, height: 32)
                                Image(systemName: "xmark")
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundColor(Color.white.opacity(0.75))
                            }
                        }
                    }
                    .padding(.horizontal, 24)
                    .padding(.top, 24)
                    .padding(.bottom, 16)

                    Rectangle()
                        .fill(LinearGradient(colors: [.clear, KTMColors.surfaceHighlight, .clear],
                                             startPoint: .leading, endPoint: .trailing))
                        .frame(height: 1)

                    VStack(spacing: 14) {

                        // Date
                        FuelFieldRow(label: KTMString("add_fuel_date")) {
                            KTMTactileButton(action: { showDatePicker.toggle() }) {
                                HStack {
                                    Text(KTMDateFormatters.mediumDate.string(from: date))
                                        .font(KTMFonts.bodyMedium(size: 15))
                                        .foregroundColor(KTMColors.textPrimary)
                                    Spacer()
                                    Image(systemName: "calendar")
                                        .foregroundColor(KTMColors.orange)
                                        .font(.system(size: 15, weight: .semibold))
                                }
                                .padding(.horizontal, 14)
                                .padding(.vertical, 14)
                                .background(Color(red: 0.11, green: 0.12, blue: 0.15))
                                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                            }
                            if showDatePicker {
                                DatePicker("", selection: $date, displayedComponents: .date)
                                    .datePickerStyle(.graphical)
                                    .colorScheme(.dark)
                                    .accentColor(KTMColors.orange)
                                    .padding(.vertical, 8)
                            }
                        }

                        // Odometer
                        FuelFieldRow(label: KTMString("add_fuel_odometer")) {
                            FuelTextField(text: $odometerText,
                                          placeholder: useMetric ? "e.g. 12500" : "e.g. 7700",
                                          keyboardType: .decimalPad,
                                          suffix: useMetric ? "km" : "mi")
                        }

                        // ── Tri-field smart row ───────────────────────────
                        VStack(spacing: 10) {
                            HStack(spacing: 10) {
                                // Litres
                                FuelFieldRow(label: KTMString("add_fuel_litres")) {
                                    FuelTextField(
                                        text: Binding(
                                            get: { litresText },
                                            set: { onLitresChanged($0) }
                                        ),
                                        placeholder: "0.00",
                                        keyboardType: .decimalPad,
                                        suffix: "L",
                                        highlight: lastEdited == .litres && !litresText.isEmpty
                                    )
                                }
                                // Price / L
                                FuelFieldRow(label: KTMString("add_fuel_price")) {
                                    FuelTextField(
                                        text: Binding(
                                            get: { priceText },
                                            set: { onPriceChanged($0) }
                                        ),
                                        placeholder: "0.00",
                                        keyboardType: .decimalPad,
                                        prefix: viewModel.currencySymbol,
                                        highlight: lastEdited == .price && !priceText.isEmpty
                                    )
                                }
                            }

                            // Total Cost — full-width, clean obsidian with subtle orange focus
                            FuelFieldRow(label: KTMString("add_fuel_total")) {
                                FuelTextField(
                                    text: Binding(
                                        get: { totalText },
                                        set: { onTotalChanged($0) }
                                    ),
                                    placeholder: "0.00",
                                    keyboardType: .decimalPad,
                                    prefix: viewModel.currencySymbol,
                                    highlight: lastEdited == .total && !totalText.isEmpty,
                                    accentBackground: true
                                )
                            }

                            // Derived hint
                            if canSave {
                                let L = Double(litresText) ?? 0
                                let T = Double(totalText)  ?? 0
                                HStack(spacing: 5) {
                                    Image(systemName: "checkmark.circle.fill")
                                        .font(.system(size: 11))
                                        .foregroundColor(KTMColors.success)
                                    Text(String(format: "%.2f L · %@%.2f/L · %@%.2f total", L, viewModel.currencySymbol, T/L, viewModel.currencySymbol, T))
                                        .font(KTMFonts.labelSmall(size: 10))
                                        .foregroundColor(KTMColors.textSecondary)
                                }
                                .padding(.leading, 4)
                            }
                        }

                        // Full Tank toggle
                        HStack {
                            Text(KTMString("add_fuel_full_tank"))
                                .font(KTMFonts.titleMedium(size: 13))
                                .foregroundColor(KTMColors.textPrimary)
                                .tracking(0.8)
                            Spacer()
                            Toggle("", isOn: $isFull)
                                .toggleStyle(SwitchToggleStyle(tint: KTMColors.orange))
                                .labelsHidden()
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .background(Color(red: 0.11, green: 0.12, blue: 0.15))
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

                        // Pump photo
                        FuelFieldRow(label: KTMString("add_fuel_photo")) {
                            if let img = pumpUIImage {
                                ZStack(alignment: .topTrailing) {
                                    Image(uiImage: img)
                                        .resizable()
                                        .scaledToFit()
                                        .frame(maxHeight: 150)
                                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                                    Button(action: {
                                        pumpUIImage   = nil
                                        pumpImageData = nil
                                        selectedPhotoItem = nil
                                    }) {
                                        Image(systemName: "xmark.circle.fill")
                                            .font(.system(size: 22))
                                            .foregroundColor(KTMColors.error)
                                            .padding(4)
                                    }
                                }
                            } else {
                                PhotosPicker(selection: $selectedPhotoItem,
                                             matching: .images,
                                             photoLibrary: .shared()) {
                                    HStack(spacing: 12) {
                                        ZStack {
                                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                                .fill(KTMColors.orange.opacity(0.15))
                                                .frame(width: 36, height: 36)
                                            Image(systemName: "camera.fill")
                                                .font(.system(size: 15, weight: .bold))
                                                .foregroundColor(KTMColors.orange)
                                        }
                                        Text(KTMString("add_fuel_attach_photo"))
                                            .font(KTMFonts.titleMedium(size: 12))
                                            .foregroundColor(KTMColors.textSecondary)
                                            .tracking(0.4)
                                        Spacer()
                                    }
                                    .padding(12)
                                    .background(Color(red: 0.11, green: 0.12, blue: 0.15))
                                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                                }
                                .onChange(of: selectedPhotoItem) { _, item in
                                    Task {
                                        if let data = try? await item?.loadTransferable(type: Data.self) {
                                            pumpImageData = data
                                            pumpUIImage   = UIImage(data: data)
                                        }
                                    }
                                }
                            }
                        }

                        // Notes
                        FuelFieldRow(label: KTMString("add_fuel_notes")) {
                            TextField(KTMString("add_fuel_notes_placeholder"), text: $notesText, axis: .vertical)
                                .font(KTMFonts.bodyRegular(size: 14))
                                .foregroundColor(KTMColors.textPrimary)
                                .lineLimit(3, reservesSpace: true)
                                .padding(12)
                                .background(Color(red: 0.11, green: 0.12, blue: 0.15))
                                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }
                    }
                    .padding(.horizontal, 24)
                    .padding(.top, 18)
                    .padding(.bottom, 28)

                    // Save button
                    KTMTactileButton(action: {
                        guard canSave else { return }
                        KTMHaptics.success()
                        let L = Double(litresText) ?? 0
                        let T = Double(totalText)  ?? 0
                        let P = T > 0 && L > 0 ? T / L : (Double(priceText) ?? 0)
                        let enteredOdo = Double(odometerText) ?? 0
                        let odoInKm = useMetric ? enteredOdo : (enteredOdo / 0.621371)
                        viewModel.addFuelEntry(
                            date: date,
                            odometer: odoInKm,
                            amountLitres: L,
                            pricePerLitre: P,
                            totalCost: T,
                            isFull: isFull,
                            imageData: pumpImageData,
                            notes: notesText.isEmpty ? nil : notesText
                        )
                        dismiss()
                    }) {
                        HStack(spacing: 8) {
                            Text(KTMString("add_fuel_save_btn"))
                                .font(KTMFonts.titleLarge(size: 15))
                            Image(systemName: "checkmark")
                                .font(.system(size: 14, weight: .bold))
                        }
                        .foregroundColor(canSave ? KTMColors.black : KTMColors.textTertiary)
                        .padding(.vertical, 16)
                        .frame(maxWidth: .infinity)
                        .background(canSave ? KTMColors.orange : Color(red: 0.14, green: 0.15, blue: 0.18))
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .shadow(color: canSave ? KTMColors.orange.opacity(0.25) : .clear, radius: 8, x: 0, y: 3)
                    }
                    .disabled(!canSave)
                    .padding(.horizontal, 24)
                    .padding(.bottom, 36)
                }
            }
        }
    }
}

// ─── Shared Field Helpers ─────────────────────────────────────────────

struct FuelFieldRow<Content: View>: View {
    let label: String
    let content: Content
    init(label: String, @ViewBuilder content: () -> Content) {
        self.label = label; self.content = content()
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label)
                .font(KTMFonts.labelSmall(size: 10))
                .foregroundColor(KTMColors.textTertiary)
                .tracking(1.2)
            content
        }
    }
}

struct FuelTextField: View {
    @Binding var text: String
    let placeholder: String
    var keyboardType: UIKeyboardType = .default
    var suffix: String?   = nil
    var prefix: String?   = nil
    var highlight: Bool   = false
    var accentBackground: Bool = false

    var body: some View {
        HStack(spacing: 6) {
            if let prefix {
                Text(prefix)
                    .font(KTMFonts.bodyMedium(size: 14))
                    .foregroundColor(highlight || accentBackground ? KTMColors.orange : KTMColors.textTertiary)
            }
            TextField(placeholder, text: $text)
                .keyboardType(keyboardType)
                .font(KTMFonts.bodyMedium(size: 15))
                .foregroundColor(highlight || accentBackground ? KTMColors.orange : KTMColors.textPrimary)
            if let suffix {
                Text(suffix)
                    .font(KTMFonts.labelSmall(size: 11))
                    .foregroundColor(KTMColors.textTertiary)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 14)
        .background(
            accentBackground
                ? Color(red: 0.13, green: 0.13, blue: 0.17)
                : Color(red: 0.11, green: 0.12, blue: 0.15)
        )
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}
