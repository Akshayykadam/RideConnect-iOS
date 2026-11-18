import SwiftUI
import PhotosUI

// ═══════════════════════════════════════════════════════════════════
//  AddServiceSheet — Minimal service / expense logger
//  Modern Borderless KTM Design with Dynamic Currency & Strictly KM
// ═══════════════════════════════════════════════════════════════════

struct AddServiceSheet: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var viewModel: FuelViewModel
    @ObservedObject private var langManager = LanguageManager.shared
    @AppStorage("use_metric") private var useMetric = true

    @State private var titleText    = ""
    @State private var amountText   = ""
    @State private var odometerText = ""
    @State private var notesText    = ""
    @State private var date         = Date()
    @State private var showDatePicker = false

    // Bill photo
    @State private var selectedPhotoItem: PhotosPickerItem? = nil
    @State private var billImageData: Data?   = nil
    @State private var billUIImage:   UIImage? = nil

    private var canSave: Bool {
        !titleText.trimmingCharacters(in: .whitespaces).isEmpty &&
        (Double(amountText) ?? 0) > 0
    }

    var body: some View {
        ZStack {
            KTMColors.black.edgesIgnoringSafeArea(.all)

            ScrollView {
                VStack(alignment: .leading, spacing: 0) {

                    // ─── Header ──────────────────────────────────────────
                    HStack(spacing: 12) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(KTMColors.orange.opacity(0.15))
                                .frame(width: 40, height: 40)
                            Image(systemName: "wrench.and.screwdriver.fill")
                                .font(.system(size: 18, weight: .bold))
                                .foregroundColor(KTMColors.orange)
                        }
                        
                        VStack(alignment: .leading, spacing: 2) {
                            Text(KTMString("add_service_title"))
                                .font(KTMFonts.titleLarge(size: 18))
                                .foregroundColor(KTMColors.textPrimary)
                                .tracking(1.2)
                            Text(KTMString("add_service_sub"))
                                .font(KTMFonts.bodyRegular(size: 12))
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
                    .padding(.horizontal, 20)
                    .padding(.top, 24)
                    .padding(.bottom, 16)

                    Rectangle()
                        .fill(LinearGradient(colors: [.clear, KTMColors.surfaceHighlight, .clear],
                                             startPoint: .leading, endPoint: .trailing))
                        .frame(height: 1)

                    // ─── Form ────────────────────────────────────────────
                    VStack(spacing: 14) {

                        // Description
                        FuelFieldRow(label: KTMString("add_service_what")) {
                            FuelTextField(text: $titleText,
                                          placeholder: KTMString("add_service_what_placeholder"))
                        }

                        // Cost
                        FuelFieldRow(label: KTMString("add_service_amount")) {
                            FuelTextField(text: $amountText,
                                          placeholder: "0",
                                          keyboardType: .decimalPad,
                                          prefix: viewModel.currencySymbol,
                                          accentBackground: true)
                        }

                        // Odometer + Date side-by-side
                        HStack(spacing: 10) {
                            FuelFieldRow(label: KTMString("add_fuel_odometer")) {
                                FuelTextField(text: $odometerText,
                                              placeholder: useMetric ? "km" : "mi",
                                              keyboardType: .numberPad,
                                              suffix: useMetric ? "km" : "mi")
                            }

                            FuelFieldRow(label: KTMString("add_fuel_date")) {
                                KTMTactileButton(action: { showDatePicker.toggle() }) {
                                    HStack {
                                        Text(KTMDateFormatters.mediumDate.string(from: date))
                                            .font(KTMFonts.bodyMedium(size: 14))
                                            .foregroundColor(KTMColors.textPrimary)
                                            .lineLimit(1)
                                        Spacer()
                                        Image(systemName: "calendar")
                                            .foregroundColor(KTMColors.orange)
                                            .font(.system(size: 13, weight: .semibold))
                                    }
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 14)
                                    .background(Color(red: 0.11, green: 0.12, blue: 0.15))
                                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                                }
                            }
                        }

                        if showDatePicker {
                            DatePicker("", selection: $date, displayedComponents: .date)
                                .datePickerStyle(.graphical)
                                .colorScheme(.dark)
                                .accentColor(KTMColors.orange)
                                .padding(.vertical, 4)
                        }

                        // Bill photo
                        FuelFieldRow(label: KTMString("add_service_photo")) {
                            if let img = billUIImage {
                                ZStack(alignment: .topTrailing) {
                                    Image(uiImage: img)
                                        .resizable()
                                        .scaledToFit()
                                        .frame(maxHeight: 140)
                                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                                    Button(action: {
                                        billUIImage   = nil
                                        billImageData = nil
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
                                            Image(systemName: "photo.on.rectangle.angled")
                                                .font(.system(size: 15, weight: .semibold))
                                                .foregroundColor(KTMColors.orange)
                                        }
                                        Text(KTMString("add_service_attach_photo"))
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
                                            billImageData = data
                                            billUIImage   = UIImage(data: data)
                                        }
                                    }
                                }
                            }
                        }

                        // Notes
                        FuelFieldRow(label: KTMString("add_fuel_notes")) {
                            TextField("Workshop name, parts replaced…",
                                      text: $notesText, axis: .vertical)
                                .font(KTMFonts.bodyRegular(size: 14))
                                .foregroundColor(KTMColors.textPrimary)
                                .lineLimit(3, reservesSpace: true)
                                .padding(12)
                                .background(Color(red: 0.11, green: 0.12, blue: 0.15))
                                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 18)
                    .padding(.bottom, 28)

                    // ─── Buttons ─────────────────────────────────────────
                    HStack(spacing: 12) {
                        KTMTactileButton(action: { dismiss() }) {
                            Text(KTMString("btn_cancel"))
                                .font(KTMFonts.titleLarge(size: 15))
                                .foregroundColor(KTMColors.textSecondary)
                                .padding(.vertical, 16)
                                .frame(maxWidth: .infinity)
                                .background(Color(red: 0.14, green: 0.15, blue: 0.18))
                                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }
                        .frame(maxWidth: 130)

                        KTMTactileButton(action: {
                            guard canSave else { return }
                            KTMHaptics.success()
                            let enteredOdo = Double(odometerText)
                            let odoInKm = enteredOdo.map { useMetric ? $0 : ($0 / 0.621371) }
                            viewModel.addServiceExpense(
                                date:        date,
                                title:       titleText.trimmingCharacters(in: .whitespaces),
                                serviceType: "GENERAL",
                                amount:      Double(amountText) ?? 0,
                                odometer:    odoInKm,
                                imageData:   billImageData,
                                notes:       notesText.isEmpty ? nil : notesText
                            )
                            dismiss()
                        }) {
                            HStack(spacing: 8) {
                                Text(KTMString("add_service_save_btn"))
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
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 36)
                }
            }
        }
    }
}
