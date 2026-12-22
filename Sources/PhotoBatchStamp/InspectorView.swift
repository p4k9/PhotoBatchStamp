import PhotoBatchCore
import SwiftUI

struct InspectorView: View {
    @Bindable var viewModel: PhotoBatchViewModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                presetsSection
                Divider()
                filmStyleSection
                Divider()
                placementSection
                Divider()
                typographySection
                Divider()
                captionsSection
                Divider()
                rotationAndToneSection
                Divider()
                exportSection
            }
            .padding(14)
        }
        .frame(minWidth: 280, idealWidth: 310, maxWidth: 360)
    }

    // MARK: - Presets

    private var presetsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Quick Presets")
                .font(.headline)

            HStack(spacing: 8) {
                Button("Polaroid Classic") {
                    viewModel.applyPreset(.polaroidClassic)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)

                Button("Burned-In Optical") {
                    viewModel.applyPreset(.burnedInOptical)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
        }
    }

    // MARK: - Film Style Filters

    private var filmStyleSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Film Style Filter")
                    .font(.headline)
                Spacer()
                if viewModel.preset.filmFilter != .none {
                    Button("Clear") {
                        viewModel.preset.filmFilter = .none
                        viewModel.preset.filmFilterIntensity = 1.0
                    }
                    .buttonStyle(.link)
                    .controlSize(.small)
                }
            }

            Picker("Film Stock", selection: $viewModel.preset.filmFilter) {
                ForEach(FilmStyleFilter.allCases, id: \.self) { stock in
                    Text(stock.displayName).tag(stock)
                }
            }

            Text(viewModel.preset.filmFilter.subtitle)
                .font(.caption2)
                .foregroundStyle(.secondary)

            if viewModel.preset.filmFilter != .none {
                LabeledSlider(
                    title: "Filter Strength",
                    value: $viewModel.preset.filmFilterIntensity,
                    range: 0.0...1.0,
                    format: { String(format: "%.0f%%", $0 * 100) }
                )
            }
        }
    }

    // MARK: - Placement & Frame/Optical Controls

    private var placementSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Placement & Style")
                .font(.headline)

            Picker("Placement", selection: $viewModel.preset.placement) {
                Text("Polaroid Border").tag(StampPlacement.borderFrame)
                Text("Burned-In Optical").tag(StampPlacement.burnedIn)
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            switch viewModel.preset.placement {
            case .borderFrame:
                LabeledSlider(
                    title: "Side & Top Border",
                    value: sideAndTopBorderBinding,
                    range: 0.0...0.10,
                    format: { String(format: "%.1f%%", $0 * 100) }
                )
                LabeledSlider(
                    title: "Bottom Chin",
                    value: Binding(
                        get: { Double(viewModel.preset.borderFrame.bottomBorderRatio) },
                        set: { viewModel.preset.borderFrame.bottomBorderRatio = CGFloat($0) }
                    ),
                    range: 0.05...0.28,
                    format: { String(format: "%.1f%%", $0 * 100) }
                )
                LabeledSlider(
                    title: "Chin Anchor Offset",
                    value: Binding(
                        get: { Double(viewModel.preset.borderFrame.anchorVerticalBias) },
                        set: { viewModel.preset.borderFrame.anchorVerticalBias = CGFloat($0) }
                    ),
                    range: -0.25...0.25,
                    format: { String(format: "%+.0f%%", $0 * 100) }
                )
                HStack {
                    ColorPicker("Border Color", selection: borderColorBinding, supportsOpacity: false)
                    Spacer()
                    TextField("#FFFFFF", text: $viewModel.preset.borderFrame.borderColorHex)
                        .textFieldStyle(.roundedBorder)
                        .font(.caption.monospaced())
                        .frame(width: 82)
                }

            case .burnedIn:
                Picker("Optical Blend", selection: $viewModel.preset.burnedIn.blendMode) {
                    Text("Auto (Luminance)").tag(OpticalBlendMode.auto)
                    Text("Screen").tag(OpticalBlendMode.screen)
                    Text("Addition").tag(OpticalBlendMode.addition)
                    Text("Multiply").tag(OpticalBlendMode.multiply)
                }

                LabeledSlider(
                    title: "Stamp Opacity",
                    value: Binding(
                        get: { Double(viewModel.preset.burnedIn.opacity) },
                        set: { viewModel.preset.burnedIn.opacity = CGFloat($0) }
                    ),
                    range: 0.15...1.0,
                    format: { String(format: "%.0f%%", $0 * 100) }
                )
                LabeledSlider(
                    title: "Bottom Inset",
                    value: Binding(
                        get: { Double(viewModel.preset.burnedIn.bottomInsetRatio) },
                        set: { viewModel.preset.burnedIn.bottomInsetRatio = CGFloat($0) }
                    ),
                    range: 0.01...0.15,
                    format: { String(format: "%.1f%%", $0 * 100) }
                )
                LabeledSlider(
                    title: "Subtle Glow Radius",
                    value: Binding(
                        get: { Double(viewModel.preset.burnedIn.glowRadiusRatio) },
                        set: { viewModel.preset.burnedIn.glowRadiusRatio = CGFloat($0) }
                    ),
                    range: 0.0...0.025,
                    format: { String(format: "%.2f%%", $0 * 100) }
                )
                LabeledSlider(
                    title: "Glow Intensity",
                    value: Binding(
                        get: { Double(viewModel.preset.burnedIn.glowOpacity) },
                        set: { viewModel.preset.burnedIn.glowOpacity = CGFloat($0) }
                    ),
                    range: 0.0...1.0,
                    format: { String(format: "%.0f%%", $0 * 100) }
                )
            }
        }
    }

    // MARK: - Typography & EXIF

    private var typographySection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Typography & EXIF")
                .font(.headline)

            Picker("Font", selection: $viewModel.preset.fontName) {
                Section("Featured") {
                    ForEach(viewModel.curatedFonts, id: \.self) { name in
                        Text(name).tag(name)
                    }
                }
                Section("System Families") {
                    ForEach(viewModel.allSystemFonts, id: \.self) { family in
                        Text(family).tag(family)
                    }
                }
            }

            LabeledSlider(
                title: "Font Size",
                value: Binding(
                    get: { Double(viewModel.preset.fontSizeRatio) },
                    set: { viewModel.preset.fontSizeRatio = CGFloat($0) }
                ),
                range: 0.014...0.075,
                format: { String(format: "%.1f%%", $0 * 100) }
            )

            LabeledSlider(
                title: "EXIF Item Spacing",
                value: Binding(
                    get: { Double(viewModel.preset.exifItemSpacing) },
                    set: { viewModel.preset.exifItemSpacing = CGFloat($0) }
                ),
                range: 0.4...4.0,
                format: { String(format: "%.1f×", $0) }
            )

            Toggle("Lowercase ISO (iso 3200)", isOn: $viewModel.preset.lowercaseISO)
            Toggle("Show Shutter Unit (1/400s)", isOn: $viewModel.preset.showShutterUnit)

            HStack {
                ColorPicker("Text Color", selection: textColorBinding, supportsOpacity: true)
                Spacer()
                TextField("#000000", text: $viewModel.preset.textColorHex)
                    .textFieldStyle(.roundedBorder)
                    .font(.caption.monospaced())
                    .frame(width: 82)
            }

            if viewModel.shouldWarnDarkInkOnLightBlend {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                        .font(.caption2)
                    Text("Dark ink is faint in \(viewModel.preset.burnedIn.blendMode.rawValue.capitalized) mode.")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Light Ink") {
                        viewModel.preset.textColorHex = "#FFF4E0"
                    }
                    .buttonStyle(.link)
                    .controlSize(.small)
                }
            }
        }
    }

    // MARK: - Captions & EXIF Date

    private var captionsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Caption & EXIF Date")
                .font(.headline)

            VStack(alignment: .leading, spacing: 4) {
                Text("Batch Caption (left side)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                TextField("e.g. Saigon 2026", text: globalCaptionBinding)
                    .textFieldStyle(.roundedBorder)
            }

            if let selected = viewModel.selectedItem {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Override for \(selected.filename)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    TextField(
                        "Uses batch caption when empty",
                        text: Binding(
                            get: { selected.perPhotoCaption },
                            set: { viewModel.setSelectedPhotoCaption($0) }
                        )
                    )
                    .textFieldStyle(.roundedBorder)
                }
            }

            Toggle("Add EXIF Date (center)", isOn: $viewModel.preset.showCaptureDate)

            if viewModel.preset.showCaptureDate {
                Picker("Date Format", selection: $viewModel.preset.dateFormatStyle) {
                    ForEach(StampDateFormat.allCases, id: \.self) { style in
                        Text(style.displayName).tag(style)
                    }
                }

                HStack {
                    DatePicker(
                        "Stamp Date",
                        selection: Binding(
                            get: { viewModel.selectedPhotoPickerDate },
                            set: { viewModel.setSelectedPhotoDateOverride($0) }
                        ),
                        displayedComponents: [.date]
                    )
                    .datePickerStyle(.compact)
                }

                HStack {
                    if viewModel.selectedPhotoHasDateOverride {
                        Text("Custom date active")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button("Use EXIF Date") {
                            viewModel.clearSelectedPhotoDateOverride()
                        }
                        .buttonStyle(.link)
                        .controlSize(.small)
                    } else if let dateSummary = viewModel.selectedExifDateSummary {
                        Text("EXIF date: \(dateSummary)")
                            .font(.caption2.monospaced())
                            .foregroundStyle(.secondary)
                    } else if viewModel.selectedItem != nil {
                        Text("No EXIF date — pick a date above to stamp.")
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                    }
                }
            }
        }
    }

    // MARK: - Cropping, Rotation & Tonal Adjustments

    private var rotationAndToneSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Crop, Rotation & Tone")
                    .font(.headline)
                Spacer()
                Button("Reset to Original") {
                    viewModel.resetSelectedPhotoToOriginal()
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(viewModel.selectedItem == nil || !viewModel.hasAnyEditsToReset)
            }

            // Cropping controls
            VStack(alignment: .leading, spacing: 8) {
                Picker(
                    "Crop Aspect",
                    selection: Binding(
                        get: { viewModel.cropAspectRatio },
                        set: { viewModel.snapDraftCropToAspectRatio($0) }
                    )
                ) {
                    ForEach(CropAspectRatio.allCases, id: \.self) { ratio in
                        Text(ratio.displayName).tag(ratio)
                    }
                }

                HStack(spacing: 8) {
                    Button {
                        viewModel.toggleCropMode()
                    } label: {
                        Label(viewModel.isCropping ? "Apply Crop" : "Manual Crop", systemImage: "crop")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .disabled(viewModel.selectedItem == nil)

                    Button {
                        viewModel.runAIAutoCrop()
                    } label: {
                        Label("AI Auto-Crop", systemImage: "sparkles")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                    .disabled(viewModel.selectedItem == nil || viewModel.isRunningAutoCrop)
                }

                if viewModel.selectedPhotoHasCrop {
                    HStack {
                        Text("Crop active")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button("Clear Crop") {
                            viewModel.clearSelectedPhotoCrop()
                        }
                        .buttonStyle(.link)
                        .controlSize(.small)
                    }
                }
            }

            Divider()

            HStack {
                Text("Batch 90°")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Button {
                    viewModel.preset.rotation = viewModel.preset.rotation.rotatedCounterClockwise()
                } label: {
                    Image(systemName: "rotate.left")
                }
                .controlSize(.small)

                Text("\(viewModel.preset.rotation.normalizedQuarterTurns * 90)°")
                    .font(.caption.monospacedDigit())
                    .frame(width: 34)

                Button {
                    viewModel.preset.rotation = viewModel.preset.rotation.rotatedClockwise()
                } label: {
                    Image(systemName: "rotate.right")
                }
                .controlSize(.small)
            }

            LabeledSlider(
                title: "Straighten",
                value: $viewModel.preset.rotation.fineDegrees,
                range: -15.0...15.0,
                format: { String(format: "%+.1f°", $0) }
            )
            LabeledSlider(
                title: "Exposure",
                value: $viewModel.preset.tonalAdjustments.exposureEV,
                range: -2.0...2.0,
                format: { String(format: "%+.2f EV", $0) }
            )
            LabeledSlider(
                title: "Brightness",
                value: $viewModel.preset.tonalAdjustments.brightness,
                range: -0.4...0.4,
                format: { String(format: "%+.2f", $0) }
            )
            LabeledSlider(
                title: "Contrast",
                value: $viewModel.preset.tonalAdjustments.contrast,
                range: 0.5...1.5,
                format: { String(format: "%.2f", $0) }
            )
            LabeledSlider(
                title: "Saturation",
                value: $viewModel.preset.tonalAdjustments.saturation,
                range: 0.0...2.0,
                format: { String(format: "%.2f", $0) }
            )
            LabeledSlider(
                title: "Warmth",
                value: $viewModel.preset.tonalAdjustments.temperatureDelta,
                range: -1500...1500,
                format: { String(format: "%+.0fK", $0) }
            )
            LabeledSlider(
                title: "Highlights",
                value: $viewModel.preset.tonalAdjustments.highlights,
                range: 0.0...1.0,
                format: { String(format: "%.2f", $0) }
            )
            LabeledSlider(
                title: "Shadows",
                value: $viewModel.preset.tonalAdjustments.shadows,
                range: -0.5...1.0,
                format: { String(format: "%+.2f", $0) }
            )
        }
    }

    // MARK: - Export

    private var exportSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Export")
                .font(.headline)

            Picker("Format", selection: $viewModel.exportOptions.format) {
                ForEach(ExportFormat.allCases, id: \.self) { format in
                    Text(format.displayName).tag(format)
                }
            }
            .pickerStyle(.segmented)

            if viewModel.exportOptions.format.supportsLossyQuality {
                LabeledSlider(
                    title: "Quality",
                    value: $viewModel.exportOptions.quality,
                    range: 0.5...1.0,
                    format: { String(format: "%.0f%%", $0 * 100) }
                )
            }

            HStack {
                Text("Suffix")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                TextField("_stamped", text: $viewModel.exportOptions.filenameSuffix)
                    .textFieldStyle(.roundedBorder)
                    .font(.caption.monospaced())
            }

            Toggle("Preserve EXIF Metadata", isOn: $viewModel.exportOptions.preserveExifMetadata)
            Toggle("Overwrite Existing Files", isOn: $viewModel.exportOptions.overwriteExisting)

            VStack(spacing: 8) {
                Button {
                    viewModel.presentExportSinglePhotoPanelAndRun()
                } label: {
                    HStack {
                        Spacer()
                        Label("Export Current Photo…", systemImage: "photo.badge.arrow.down")
                        Spacer()
                    }
                }
                .buttonStyle(.bordered)
                .controlSize(.large)
                .disabled(viewModel.selectedItem == nil || viewModel.isExporting)

                Button {
                    viewModel.presentExportPanelAndRun()
                } label: {
                    HStack {
                        Spacer()
                        if viewModel.isExporting {
                            ProgressView()
                                .controlSize(.small)
                            Text("Exporting…")
                        } else {
                            Label(
                                viewModel.items.isEmpty
                                    ? "Export Batch…"
                                    : "Export All \(viewModel.items.count) Photo\(viewModel.items.count == 1 ? "" : "s")…",
                                systemImage: "square.and.arrow.up"
                            )
                        }
                        Spacer()
                    }
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(viewModel.items.isEmpty || viewModel.isExporting)
            }
            .padding(.top, 4)
        }
    }

    // MARK: - Custom Bindings

    private var sideAndTopBorderBinding: Binding<Double> {
        Binding(
            get: { Double(viewModel.preset.borderFrame.sideBorderRatio) },
            set: {
                let ratio = CGFloat($0)
                viewModel.preset.borderFrame.sideBorderRatio = ratio
                viewModel.preset.borderFrame.topBorderRatio = ratio
            }
        )
    }

    private var globalCaptionBinding: Binding<String> {
        Binding(
            get: { viewModel.preset.captionText ?? "" },
            set: { viewModel.preset.captionText = $0.isEmpty ? nil : $0 }
        )
    }

    private var textColorBinding: Binding<Color> {
        Binding(
            get: { viewModel.color(from: viewModel.preset.textColorHex, fallback: .charcoal) },
            set: { viewModel.preset.textColorHex = viewModel.hexString(from: $0, includeAlpha: true) }
        )
    }

    private var borderColorBinding: Binding<Color> {
        Binding(
            get: { viewModel.color(from: viewModel.preset.borderFrame.borderColorHex, fallback: .white) },
            set: { viewModel.preset.borderFrame.borderColorHex = viewModel.hexString(from: $0, includeAlpha: false) }
        )
    }
}

private struct LabeledSlider: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let format: (Double) -> String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(title)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Text(format(value))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.primary)
            }
            Slider(value: $value, in: range)
                .controlSize(.small)
        }
    }
}
