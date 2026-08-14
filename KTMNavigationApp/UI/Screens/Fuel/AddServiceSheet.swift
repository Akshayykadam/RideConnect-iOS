import SwiftUI
import PhotosUI

// ═══════════════════════════════════════════════════════════════════
//  AddServiceSheet — Minimal service / expense logger
// ═══════════════════════════════════════════════════════════════════

struct AddServiceSheet: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var viewModel: FuelViewModel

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

    private let df: DateFormatter = {
        let f = DateFormatter(); f.dateStyle = .medium; return f
    }()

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
                        Image(systemName: "wrench.and.screwdriver.fill")
                            .font(.system(size: 18, weight: .bold))
                            .foregroundColor(KTMColors.orange)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("LOG SERVICE")
                                .font(KTMFonts.titleLarge(size: 18))
                                .foregroundColor(KTMColors.textPrimary)
                                .tracking(1.2)
                            Text("Record cost, odometer & bill photo.")
                                .font(KTMFonts.bodyRegular(size: 12))
                                .foregroundColor(KTMColors.textSecondary)
                        }
                        Spacer()
                        Button(action: { dismiss() }) {
                            Image(systemName: "xmark")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundColor(KTMColors.textTertiary)
                                .padding(8)
                                .background(KTMColors.surfaceHighlight)
                                .clipShape(KTMCutCornerShape(cutSize: 6))
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 24)
                    .padding(.bottom, 18)

                    Rectangle()
                        .fill(LinearGradient(colors: [.clear, KTMColors.surfaceHighlight, .clear],
                                             startPoint: .leading, endPoint: .trailing))
                        .frame(height: 1)

                    // ─── Form ────────────────────────────────────────────
                    VStack(spacing: 12) {

                        // Description
                        FuelFieldRow(label: "WHAT WAS DONE") {
                            FuelTextField(text: $titleText,
                                          placeholder: "e.g. Oil & Filter Change")
                        }

                        // Cost
                        FuelFieldRow(label: "AMOUNT SPENT") {
                            FuelTextField(text: $amountText,
                                          placeholder: "0",
                                          keyboardType: .decimalPad,
                                          prefix: "₹")
                        }

                        // Odometer + Date side-by-side
                        HStack(spacing: 10) {
                            FuelFieldRow(label: "ODOMETER") {
                                FuelTextField(text: $odometerText,
                                              placeholder: "km",
                                              keyboardType: .numberPad,
                                              suffix: "km")
                            }
                            FuelFieldRow(label: "DATE") {
                                KTMTactileButton(action: { showDatePicker.toggle() }) {
                                    HStack {
                                        Text(df.string(from: date))
                                            .font(KTMFonts.bodyMedium(size: 13))
                                            .foregroundColor(KTMColors.textPrimary)
                                        Spacer()
                                        Image(systemName: "calendar")
                                            .foregroundColor(KTMColors.orange)
                                            .font(.system(size: 13))
                                    }
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 14)
                                    .background(KTMColors.darkGray)
                                    .clipShape(KTMCutCornerShape(cutSize: 8))
                                    .overlay(KTMCutCornerShape(cutSize: 8)
                                        .stroke(KTMColors.surfaceHighlight, lineWidth: 1))
                                }
                            }
                        }

                        if showDatePicker {
                            DatePicker("", selection: $date, displayedComponents: .date)
                                .datePickerStyle(.graphical)
                                .colorScheme(.dark)
                                .accentColor(KTMColors.orange)
                        }

                        // Bill photo
                        FuelFieldRow(label: "BILL PHOTO") {
                            if let img = billUIImage {
                                ZStack(alignment: .topTrailing) {
                                    Image(uiImage: img)
                                        .resizable()
                                        .scaledToFit()
                                        .frame(maxHeight: 160)
                                        .clipShape(KTMCutCornerShape(cutSize: 8))
                                        .overlay(KTMCutCornerShape(cutSize: 8)
                                            .stroke(KTMColors.orange.opacity(0.35), lineWidth: 1))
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
                                    HStack(spacing: 10) {
                                        Image(systemName: "photo.on.rectangle.angled")
                                            .font(.system(size: 18, weight: .semibold))
                                            .foregroundColor(KTMColors.orange)
                                        Text("ATTACH BILL / RECEIPT")
                                            .font(KTMFonts.titleMedium(size: 12))
                                            .foregroundColor(KTMColors.textSecondary)
                                            .tracking(0.4)
                                        Spacer()
                                    }
                                    .padding(14)
                                    .background(KTMColors.darkGray)
                                    .clipShape(KTMCutCornerShape(cutSize: 8))
                                    .overlay(KTMCutCornerShape(cutSize: 8)
                                        .stroke(KTMColors.surfaceHighlight,
                                                style: StrokeStyle(lineWidth: 1, dash: [6, 4])))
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
                        FuelFieldRow(label: "NOTES (OPTIONAL)") {
                            TextField("Workshop name, parts replaced…",
                                      text: $notesText, axis: .vertical)
                                .font(KTMFonts.bodyRegular(size: 14))
                                .foregroundColor(KTMColors.textPrimary)
                                .lineLimit(3, reservesSpace: true)
                                .padding(12)
                                .background(KTMColors.darkGray)
                                .clipShape(KTMCutCornerShape(cutSize: 8))
                                .overlay(KTMCutCornerShape(cutSize: 8)
                                    .stroke(KTMColors.surfaceHighlight, lineWidth: 1))
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 18)
                    .padding(.bottom, 28)

                    // ─── Buttons ─────────────────────────────────────────
                    HStack(spacing: 10) {
                        KTMButton(text: "CANCEL", outlined: true) { dismiss() }
                            .frame(maxWidth: 130)
                        KTMButton(text: "SAVE SERVICE",
                                  icon: "checkmark",
                                  enabled: canSave) {
                            KTMHaptics.success()
                            viewModel.addServiceExpense(
                                date:        date,
                                title:       titleText.trimmingCharacters(in: .whitespaces),
                                serviceType: "GENERAL",
                                amount:      Double(amountText) ?? 0,
                                odometer:    Double(odometerText),
                                imageData:   billImageData,
                                notes:       notesText.isEmpty ? nil : notesText
                            )
                            dismiss()
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 36)
                }
            }
        }
    }
}
