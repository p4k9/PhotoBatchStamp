import PhotoBatchCore
import SwiftUI

/// Dedicated focused Darkroom editing panel with film simulation rack (Kodak, Fujifilm, Caffenol, CineStill, Ilford),
/// live RGB histogram, Snapseed-style Structure/Clarity & Sharpening, Split Toning, Halation, Vignette,
/// White Balance Eyedropper, Auto Enhance, and Geometry controls.
struct DarkroomInspectorView: View {
    @Bindable var viewModel: PhotoBatchViewModel

    @State private var expandFilm = true
    @State private var expandLight = true
    @State private var expandDetail = true
    @State private var expandSplitTone = false
    @State private var expandGeometry = false

    private let safelightAccent = Color(red: 0.96, green: 0.62, blue: 0.24)

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                darkroomHeader
                HistogramView(histogram: viewModel.previewHistogram)
                    .frame(height: 74)
                quickToolsRow

                Divider().opacity(0.4)

                DisclosureGroup(isExpanded: $expandFilm) {
                    filmRackContent
                        .padding(.top, 8)
                } label: {
                    Label("Film Simulation & Grain", systemImage: "film.stack")
                        .font(.subheadline.weight(.semibold))
                }

                Divider().opacity(0.4)

                DisclosureGroup(isExpanded: $expandLight) {
                    lightAndColorContent
                        .padding(.top, 8)
                } label: {
                    Label("Light & White Balance", systemImage: "sun.max")
                        .font(.subheadline.weight(.semibold))
                }

                Divider().opacity(0.4)

                DisclosureGroup(isExpanded: $expandDetail) {
                    detailAndOpticsContent
                        .padding(.top, 8)
                } label: {
                    Label("Detail & Optics", systemImage: "sparkles.tv")
                        .font(.subheadline.weight(.semibold))
                }

                Divider().opacity(0.4)

                DisclosureGroup(isExpanded: $expandSplitTone) {
                    splitToningContent
                        .padding(.top, 8)
                } label: {
                    Label("Split Toning", systemImage: "circle.lefthalf.filled")
                        .font(.subheadline.weight(.semibold))
                }

                Divider().opacity(0.4)

                DisclosureGroup(isExpanded: $expandGeometry) {
                    geometryContent
                        .padding(.top, 8)
                } label: {
                    Label("Crop, Flip & Straighten", systemImage: "crop.rotate")
                        .font(.subheadline.weight(.semibold))
                }
            }
            .padding(14)
        }
        .background(Color(red: 0.09, green: 0.095, blue: 0.11))
        .frame(minWidth: 310, idealWidth: 340, maxWidth: 390)
    }

    // MARK: - Header & Quick Tools

    private var darkroomHeader: some View {
        HStack(spacing: 8) {
            Circle()
                .fill(safelightAccent)
                .frame(width: 8, height: 8)
                .shadow(color: safelightAccent.opacity(0.8), radius: 4)
            Text("DARKROOM")
                .font(.caption.weight(.bold).monospaced())
                .tracking(1.6)
                .foregroundStyle(safelightAccent)

            Spacer()

            Button("Reset") {
                viewModel.resetSelectedPhotoToOriginal()
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .disabled(viewModel.selectedItem == nil || !viewModel.hasAnyEditsToReset)

            Button("Done") {
                withAnimation(.easeInOut(duration: 0.18)) {
                    viewModel.workspaceMode = .stamp
                }
            }
            .buttonStyle(.borderedProminent)
            .tint(safelightAccent)
            .controlSize(.small)
        }
    }

    private var quickToolsRow: some View {
        HStack(spacing: 6) {
            Button {
                viewModel.toggleAutoEnhance()
            } label: {
                Label("Auto", systemImage: "wand.and.stars")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .tint(viewModel.preset.tonalAdjustments.autoEnhance ? safelightAccent : nil)
            .controlSize(.small)
            .disabled(viewModel.selectedItem == nil)
            .help("Toggle CoreImage Auto Enhance (⌥⌘E)")

            Button {
                viewModel.isPickingWhiteBalance.toggle()
                if viewModel.isPickingWhiteBalance {
                    viewModel.isCropping = false
                    viewModel.isComparingSplit = false
                }
            } label: {
                Label("WB Pick", systemImage: "eyedropper")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .tint(viewModel.isPickingWhiteBalance ? safelightAccent : nil)
            .controlSize(.small)
            .disabled(viewModel.selectedItem == nil)
            .help("Click a neutral surface on the photo to balance color (⌥⌘W)")

            Button {
                viewModel.isComparingSplit.toggle()
                if viewModel.isComparingSplit {
                    viewModel.isCropping = false
                    viewModel.isPickingWhiteBalance = false
                }
            } label: {
                Label("Split", systemImage: "rectangle.split.2x1")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .tint(viewModel.isComparingSplit ? safelightAccent : nil)
            .controlSize(.small)
            .disabled(viewModel.selectedItem == nil)
            .help("Before / After Split Comparison (\\)")
        }
    }

    // MARK: - Film Simulation Rack

    private var filmRackContent: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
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
                .labelsHidden()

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

            Text(viewModel.preset.filmFilter.subtitle)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 6))

            if viewModel.preset.filmFilter != .none {
                DarkroomSlider(
                    title: "Simulation Strength",
                    value: $viewModel.preset.filmFilterIntensity,
                    range: 0.0...1.0,
                    resetValue: 1.0,
                    format: { String(format: "%.0f%%", $0 * 100) }
                )
            }

            VStack(alignment: .leading, spacing: 2) {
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
    }

    // MARK: - Light & White Balance

    private var lightAndColorContent: some View {
        VStack(alignment: .leading, spacing: 9) {
            DarkroomSlider(
                title: "Exposure",
                value: $viewModel.preset.tonalAdjustments.exposureEV,
                range: -2.0...2.0,
                resetValue: 0.0,
                format: { String(format: "%+.2f EV", $0) }
            )
            DarkroomSlider(
                title: "Brightness",
                value: $viewModel.preset.tonalAdjustments.brightness,
                range: -0.4...0.4,
                resetValue: 0.0,
                format: { String(format: "%+.2f", $0) }
            )
            DarkroomSlider(
                title: "Contrast",
                value: $viewModel.preset.tonalAdjustments.contrast,
                range: 0.5...1.5,
                resetValue: 1.0,
                format: { String(format: "%.2f", $0) }
            )
            DarkroomSlider(
                title: "Highlights",
                value: $viewModel.preset.tonalAdjustments.highlights,
                range: 0.0...1.0,
                resetValue: 1.0,
                format: { String(format: "%.2f", $0) }
            )
            DarkroomSlider(
                title: "Shadows",
                value: $viewModel.preset.tonalAdjustments.shadows,
                range: -0.5...1.0,
                resetValue: 0.0,
                format: { String(format: "%+.2f", $0) }
            )
            DarkroomSlider(
                title: "Whites",
                value: $viewModel.preset.tonalAdjustments.whites,
                range: -0.25...0.25,
                resetValue: 0.0,
                format: { String(format: "%+.0f", $0 * 400) }
            )
            DarkroomSlider(
                title: "Blacks",
                value: $viewModel.preset.tonalAdjustments.blacks,
                range: -0.25...0.25,
                resetValue: 0.0,
                format: { String(format: "%+.0f", $0 * 400) }
            )

            Divider().opacity(0.35)

            DarkroomSlider(
                title: "Warmth (Temp)",
                value: $viewModel.preset.tonalAdjustments.temperatureDelta,
                range: -1800...1800,
                resetValue: 0.0,
                format: { String(format: "%+.0fK", $0) }
            )
            DarkroomSlider(
                title: "Tint (Green ↔ Magenta)",
                value: $viewModel.preset.tonalAdjustments.tintDelta,
                range: -100...100,
                resetValue: 0.0,
                format: { String(format: "%+.0f", $0) }
            )
            DarkroomSlider(
                title: "Vibrance",
                value: $viewModel.preset.tonalAdjustments.vibrance,
                range: -1.0...1.0,
                resetValue: 0.0,
                format: { String(format: "%+.0f%%", $0 * 100) }
            )
            DarkroomSlider(
                title: "Saturation",
                value: $viewModel.preset.tonalAdjustments.saturation,
                range: 0.0...2.0,
                resetValue: 1.0,
                format: { String(format: "%.2f", $0) }
            )
        }
    }

    // MARK: - Detail & Optics (Snapseed-Style Structure/Clarity + Sharpness + Halation + Vignette)

    private var detailAndOpticsContent: some View {
        VStack(alignment: .leading, spacing: 9) {
            DarkroomSlider(
                title: "Structure / Clarity",
                value: $viewModel.preset.tonalAdjustments.clarity,
                range: -1.0...1.0,
                resetValue: 0.0,
                format: { String(format: "%+.0f%%", $0 * 100) }
            )
            DarkroomSlider(
                title: "Sharpening",
                value: $viewModel.preset.tonalAdjustments.sharpness,
                range: 0.0...1.0,
                resetValue: 0.0,
                format: { String(format: "%.0f%%", $0 * 100) }
            )
            DarkroomSlider(
                title: "Halation / Bloom",
                value: $viewModel.preset.tonalAdjustments.halation,
                range: 0.0...1.0,
                resetValue: 0.0,
                format: { String(format: "%.0f%%", $0 * 100) }
            )
            DarkroomSlider(
                title: "Lens Vignette",
                value: $viewModel.preset.tonalAdjustments.vignette,
                range: 0.0...1.0,
                resetValue: 0.0,
                format: { String(format: "%.0f%%", $0 * 100) }
            )
        }
    }

    // MARK: - Split Toning

    private var splitToningContent: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                ColorPicker("Highlights Tint", selection: highlightTintBinding, supportsOpacity: false)
                Spacer()
                TextField("#FFD199", text: $viewModel.preset.tonalAdjustments.splitToneHighlightHex)
                    .textFieldStyle(.roundedBorder)
                    .font(.caption.monospaced())
                    .frame(width: 78)
            }
            DarkroomSlider(
                title: "Highlight Strength",
                value: $viewModel.preset.tonalAdjustments.splitToneHighlightStrength,
                range: 0.0...1.0,
                resetValue: 0.0,
                format: { String(format: "%.0f%%", $0 * 100) }
            )

            Divider().opacity(0.35)

            HStack {
                ColorPicker("Shadows Tint", selection: shadowTintBinding, supportsOpacity: false)
                Spacer()
                TextField("#4A7C89", text: $viewModel.preset.tonalAdjustments.splitToneShadowHex)
                    .textFieldStyle(.roundedBorder)
                    .font(.caption.monospaced())
                    .frame(width: 78)
            }
            DarkroomSlider(
                title: "Shadow Strength",
                value: $viewModel.preset.tonalAdjustments.splitToneShadowStrength,
                range: 0.0...1.0,
                resetValue: 0.0,
                format: { String(format: "%.0f%%", $0 * 100) }
            )
        }
    }

    // MARK: - Crop, Flip & Straighten

    private var geometryContent: some View {
        VStack(alignment: .leading, spacing: 10) {
            Picker(
                "Aspect Ratio",
                selection: Binding(
                    get: { viewModel.cropAspectRatio },
                    set: { viewModel.snapDraftCropToAspectRatio($0) }
                )
            ) {
                ForEach(CropAspectRatio.allCases, id: \.self) { ratio in
                    Text(ratio.displayName).tag(ratio)
                }
            }

            HStack(spacing: 6) {
                Button {
                    viewModel.toggleCropMode()
                } label: {
                    Label(viewModel.isCropping ? "Apply" : "Manual", systemImage: "crop")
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
                .buttonStyle(.borderedProminent)
                .tint(safelightAccent)
                .controlSize(.small)
                .disabled(viewModel.selectedItem == nil || viewModel.isRunningAutoCrop)

                Button("All") {
                    viewModel.runAIAutoCropAll()
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(viewModel.items.isEmpty || viewModel.isRunningAutoCrop)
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

            HStack(spacing: 6) {
                Button {
                    viewModel.toggleFlipHorizontal()
                } label: {
                    Label("Flip H", systemImage: "arrow.left.and.right.righttriangle.left.righttriangle.right")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .tint(viewModel.preset.rotation.flipHorizontal ? safelightAccent : nil)
                .controlSize(.small)
                .disabled(viewModel.selectedItem == nil)

                Button {
                    viewModel.toggleFlipVertical()
                } label: {
                    Label("Flip V", systemImage: "arrow.up.and.down.righttriangle.up.righttriangle.down")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .tint(viewModel.preset.rotation.flipVertical ? safelightAccent : nil)
                .controlSize(.small)
                .disabled(viewModel.selectedItem == nil)
            }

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

            DarkroomSlider(
                title: "Straighten (Auto-Trim)",
                value: $viewModel.preset.rotation.fineDegrees,
                range: -15.0...15.0,
                resetValue: 0.0,
                format: { String(format: "%+.1f°", $0) }
            )
        }
    }

    // MARK: - Split-Tone Color Bindings

    private var highlightTintBinding: Binding<Color> {
        Binding(
            get: { viewModel.color(from: viewModel.preset.tonalAdjustments.splitToneHighlightHex, fallback: RGBAColor(red: 1, green: 0.82, blue: 0.6)) },
            set: { viewModel.preset.tonalAdjustments.splitToneHighlightHex = viewModel.hexString(from: $0, includeAlpha: false) }
        )
    }

    private var shadowTintBinding: Binding<Color> {
        Binding(
            get: { viewModel.color(from: viewModel.preset.tonalAdjustments.splitToneShadowHex, fallback: RGBAColor(red: 0.29, green: 0.49, blue: 0.54)) },
            set: { viewModel.preset.tonalAdjustments.splitToneShadowHex = viewModel.hexString(from: $0, includeAlpha: false) }
        )
    }
}

/// Darkroom slider supporting double-click on the label to reset cleanly to its neutral value.
private struct DarkroomSlider: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let resetValue: Double
    let format: (Double) -> String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(title)
                    .font(.caption)
                    .foregroundStyle(abs(value - resetValue) > 1e-4 ? .primary : .secondary)
                    .onTapGesture(count: 2) {
                        value = resetValue
                    }
                    .help("Double-click to reset \(title)")
                Spacer()
                Text(format(value))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(abs(value - resetValue) > 1e-4 ? Color.orange : Color.secondary)
            }
            Slider(value: $value, in: range)
                .controlSize(.small)
        }
    }
}
