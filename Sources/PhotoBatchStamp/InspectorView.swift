import PhotoBatchCore
import SwiftUI

struct InspectorView: View {
    @Bindable var viewModel: PhotoBatchViewModel
    @State private var isShowingSavePresetField = false
    @State private var newPresetName = ""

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
        .frame(minWidth: 290, idealWidth: 320, maxWidth: 370)
    }

    // MARK: - Presets & Copy/Paste Edits

    private var presetsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Presets & Edits")
                    .font(.headline)
                Spacer()
                Button {
                    isShowingSavePresetField.toggle()
                } label: {
                    Image(systemName: "plus.circle")
                }
                .buttonStyle(.borderless)
                .help("Save current settings as a custom preset")

                Button {
                    viewModel.importPresetFromPanel()
                } label: {
                    Image(systemName: "square.and.arrow.down")
                }
                .buttonStyle(.borderless)
                .help("Import preset JSON…")
            }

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

            if isShowingSavePresetField {
                HStack(spacing: 6) {
                    TextField("Preset name…", text: $newPresetName)
                        .textFieldStyle(.roundedBorder)
                        .controlSize(.small)
                    Button("Save") {
                        viewModel.saveCurrentPreset(named: newPresetName)
                        newPresetName = ""
                        isShowingSavePresetField = false
                    }
                    .controlSize(.small)
                    .buttonStyle(.borderedProminent)
                    .disabled(newPresetName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }

            if !viewModel.savedPresets.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Saved Presets")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                    ForEach(viewModel.savedPresets) { saved in
                        HStack(spacing: 6) {
                            Button {
                                viewModel.applySavedPreset(saved)
                            } label: {
                                HStack(spacing: 5) {
                                    Image(systemName: saved.preset.placement == .borderFrame ? "photo.artframe" : "sparkles")
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                    Text(saved.name)
                                        .font(.caption)
                                        .lineLimit(1)
                                    Spacer()
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)

                            Button {
                                viewModel.exportSavedPreset(saved)
                            } label: {
                                Image(systemName: "square.and.arrow.up")
                                    .font(.caption2)
                            }
                            .buttonStyle(.borderless)
                            .help("Export preset JSON")

                            Button {
                                viewModel.deleteSavedPreset(saved)
                            } label: {
                                Image(systemName: "xmark.circle")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                            .buttonStyle(.borderless)
                            .help("Delete saved preset")
                        }
                        .padding(.horizontal, 7)
                        .padding(.vertical, 4)
                        .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 6))
                    }
                }
            }

            // Copy / Paste Edits bar
            HStack(spacing: 6) {
                Button("Copy Edits") {
                    viewModel.copyEditsFromSelected()
                }
                .controlSize(.small)
                .disabled(viewModel.selectedItem == nil)

                Button("Paste") {
                    viewModel.pasteEditsToSelected()
                }
                .controlSize(.small)
                .disabled(viewModel.copiedEdits == nil || viewModel.selectedItem == nil)

                Button("Paste All") {
                    viewModel.pasteEditsToAllPhotos()
                }
                .controlSize(.small)
                .disabled(viewModel.copiedEdits == nil || viewModel.items.isEmpty)
            }
        }
    }

    // MARK: - Film Style Filters & Independent Grain

    private var filmStyleSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Film Style & Grain")
                    .font(.headline)
                Spacer()
                if viewModel.preset.filmFilter != .none || viewModel.preset.filmGrainAmount != nil {
                    Button("Clear") {
                        viewModel.preset.filmFilter = .none
                        viewModel.preset.filmFilterIntensity = 1.0
                        viewModel.preset.filmGrainAmount = nil
                    }
                    .buttonStyle(.link)
                    .controlSize(.small)
                }
            }

            Picker("Film Stock", selection: $viewModel.preset.filmFilter) {
                Text(FilmStyleFilter.none.displayName).tag(FilmStyleFilter.none)

                Section("Fujifilm-Inspired") {
                    ForEach(FilmStyleFilter.stocks(in: .fujifilm), id: \.self) { stock in
                        Text(stock.displayName).tag(stock)
                    }
                }
                Section("Kodak-Inspired") {
                    ForEach(FilmStyleFilter.stocks(in: .kodak), id: \.self) { stock in
                        Text(stock.displayName).tag(stock)
                    }
                }
                Section("Cult & Experimental") {
                    ForEach(FilmStyleFilter.stocks(in: .specialty), id: \.self) { stock in
                        Text(stock.displayName).tag(stock)
                    }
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

            HStack {
                Text("Film Grain")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                if viewModel.preset.filmGrainAmount != nil {
                    Button("Stock Default") {
                        viewModel.preset.filmGrainAmount = nil
                    }
                    .buttonStyle(.link)
                    .controlSize(.mini)
                }
                Text(String(format: "%.0f%%", viewModel.effectiveGrainAmount * 100))
                    .font(.caption.monospacedDigit())
            }
            Slider(
                value: Binding(
                    get: { viewModel.effectiveGrainAmount },
                    set: { viewModel.preset.filmGrainAmount = $0 }
                ),
                in: 0.0...1.0
            )
            .controlSize(.small)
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

    // MARK: - Typography & Extended EXIF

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
            Toggle("Show Camera Model", isOn: $viewModel.preset.showCameraModel)
            Toggle("Show Focal Length (35mm)", isOn: $viewModel.preset.showFocalLength)
            Toggle("Show Lens Name", isOn: $viewModel.preset.showLensModel)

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

    // MARK: - Darkroom Quick Entry & Crop Summary

    private var rotationAndToneSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Darkroom & Crop")
                    .font(.headline)
                Spacer()
                Button("Reset") {
                    viewModel.resetSelectedPhotoToOriginal()
                }
                .buttonStyle(.link)
                .controlSize(.small)
                .disabled(viewModel.selectedItem == nil || !viewModel.hasAnyEditsToReset)
            }

            Button {
                withAnimation(.easeInOut(duration: 0.18)) {
                    viewModel.workspaceMode = .darkroom
                }
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "slider.horizontal.below.sun.max")
                        .font(.title3)
                        .foregroundStyle(.orange)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Open Darkroom Editor")
                            .font(.subheadline.weight(.semibold))
                        Text("Clarity, Sharpness, WB Eyedropper, Split Toning, Halation & 19 Film Stocks")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    }
                    Spacer()
                    Text("⌘D")
                        .font(.caption2.monospaced())
                        .foregroundStyle(.secondary)
                }
                .padding(10)
                .background(Color.orange.opacity(0.10), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .stroke(Color.orange.opacity(0.28), lineWidth: 1)
                )
            }
            .buttonStyle(.plain)

            HStack(spacing: 6) {
                Button {
                    viewModel.toggleCropMode()
                } label: {
                    Label(viewModel.isCropping ? "Apply" : "Crop", systemImage: "crop")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(viewModel.selectedItem == nil)

                Button {
                    viewModel.runAIAutoCrop()
                } label: {
                    Label("AI Crop", systemImage: "sparkles")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(viewModel.selectedItem == nil || viewModel.isRunningAutoCrop)

                Button("All") {
                    viewModel.runAIAutoCropAll()
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(viewModel.items.isEmpty || viewModel.isRunningAutoCrop)
                .help("AI Auto-Crop all photos")
            }
        }
    }

    // MARK: - Export (Single + Batch + Social/Print Sizing)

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

            Picker("Size / Social", selection: $viewModel.exportOptions.sizingPreset) {
                ForEach(ExportSizingPreset.allCases, id: \.self) { sizing in
                    Text(sizing.displayName).tag(sizing)
                }
            }

            if viewModel.exportOptions.sizingPreset.mattedCanvasSize != nil {
                HStack {
                    ColorPicker("Mat Color", selection: matColorBinding, supportsOpacity: false)
                    Spacer()
                    TextField("#FFFFFF", text: $viewModel.exportOptions.matBackgroundHex)
                        .textFieldStyle(.roundedBorder)
                        .font(.caption.monospaced())
                        .frame(width: 82)
                }
            }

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

            if viewModel.pickedCount > 0 {
                Toggle("Export Picked Only (\(viewModel.pickedCount))", isOn: $viewModel.exportPickedOnly)
            }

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

                let exportCount = viewModel.itemsToExport.count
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
                                exportCount == 0
                                    ? "Export Batch…"
                                    : (viewModel.exportPickedOnly && viewModel.pickedCount > 0
                                        ? "Export \(exportCount) Picked Photo\(exportCount == 1 ? "" : "s")…"
                                        : "Export All \(exportCount) Photo\(exportCount == 1 ? "" : "s")…"),
                                systemImage: "square.and.arrow.up"
                            )
                        }
                        Spacer()
                    }
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(exportCount == 0 || viewModel.isExporting)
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

    private var matColorBinding: Binding<Color> {
        Binding(
            get: { viewModel.color(from: viewModel.exportOptions.matBackgroundHex, fallback: .white) },
            set: { viewModel.exportOptions.matBackgroundHex = viewModel.hexString(from: $0, includeAlpha: false) }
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
