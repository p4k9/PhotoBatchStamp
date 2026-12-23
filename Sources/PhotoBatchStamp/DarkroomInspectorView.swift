import PhotoBatchCore
import SwiftUI

/// Dedicated, futuristic Darkroom editing pane with 1-click Quick Refine looks,
/// visual color-swatch Film Simulation Rack (Fuji, Kodak, Caffenol, CineStill, Ilford),
/// live RGB Histogram, Snapseed-style Structure/Clarity & Sharpening, Split Toning,
/// Halation, White Balance Eyedropper, and optional plain-English Tool Guide hints.
struct DarkroomInspectorView: View {
    @Bindable var viewModel: PhotoBatchViewModel

    @State private var filmCategoryFilter: FilmCategoryTab = .fujifilm
    @State private var expandQuickLooks = true
    @State private var expandFilm = true
    @State private var expandLight = true
    @State private var expandDetail = true
    @State private var expandSplitTone = false
    @State private var expandGeometry = false

    private enum FilmCategoryTab: String, CaseIterable {
        case fujifilm = "Fuji"
        case kodak = "Kodak"
        case specialty = "Cult"
        case all = "All"

        var stocks: [FilmStyleFilter] {
            switch self {
            case .fujifilm: return [.none] + FilmStyleFilter.stocks(in: .fujifilm)
            case .kodak: return [.none] + FilmStyleFilter.stocks(in: .kodak)
            case .specialty: return [.none] + FilmStyleFilter.stocks(in: .specialty)
            case .all: return FilmStyleFilter.allCases
            }
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                darkroomHeader

                // Live RGB & Luminance Scope
                GlassCard(darkroomStyled: true, padding: 10) {
                    HStack {
                        Text("LIVE SCOPE")
                            .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                            .tracking(1.2)
                            .foregroundStyle(.secondary)
                        Spacer()
                        if viewModel.activeDarkroomEditCount > 0 {
                            Text("\(viewModel.activeDarkroomEditCount) active")
                                .font(.system(size: 10, weight: .semibold, design: .monospaced))
                                .foregroundStyle(StudioTheme.amberGlow)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background(StudioTheme.amberGlow.opacity(0.14), in: Capsule())
                        }
                    }
                    HistogramView(histogram: viewModel.previewHistogram)
                        .frame(height: 68)
                }

                // 1-Click Beginner Quick Refine Starter Bar
                GlassCard(darkroomStyled: true) {
                    DisclosureGroup(isExpanded: $expandQuickLooks) {
                        quickRefineContent
                            .padding(.top, 8)
                    } label: {
                        Label("Quick Refine Looks", systemImage: "wand.and.stars.inverse")
                            .font(.system(size: 12.5, weight: .semibold))
                    }
                }

                // Visual Film Simulation Rack
                GlassCard(darkroomStyled: true) {
                    DisclosureGroup(isExpanded: $expandFilm) {
                        filmRackContent
                            .padding(.top, 8)
                    } label: {
                        HStack {
                            Label("Film Simulations", systemImage: "film.stack")
                                .font(.system(size: 12.5, weight: .semibold))
                            Spacer()
                            if viewModel.preset.filmFilter != .none {
                                Text(viewModel.preset.filmFilter.displayName)
                                    .font(.system(size: 10.5, weight: .medium))
                                    .foregroundStyle(StudioTheme.amberGlow)
                            }
                        }
                    }
                }

                // Light & White Balance
                GlassCard(darkroomStyled: true) {
                    DisclosureGroup(isExpanded: $expandLight) {
                        lightAndColorContent
                            .padding(.top, 8)
                    } label: {
                        Label("Light & White Balance", systemImage: "sun.max")
                            .font(.system(size: 12.5, weight: .semibold))
                    }
                }

                // Snapseed-Style Detail & Optics
                GlassCard(darkroomStyled: true) {
                    DisclosureGroup(isExpanded: $expandDetail) {
                        detailAndOpticsContent
                            .padding(.top, 8)
                    } label: {
                        Label("Detail & Optics", systemImage: "sparkles.tv")
                            .font(.system(size: 12.5, weight: .semibold))
                    }
                }

                // Split Toning
                GlassCard(darkroomStyled: true) {
                    DisclosureGroup(isExpanded: $expandSplitTone) {
                        splitToningContent
                            .padding(.top, 8)
                    } label: {
                        Label("Split Toning", systemImage: "circle.lefthalf.filled")
                            .font(.system(size: 12.5, weight: .semibold))
                    }
                }

                // Geometry
                GlassCard(darkroomStyled: true) {
                    DisclosureGroup(isExpanded: $expandGeometry) {
                        geometryContent
                            .padding(.top, 8)
                    } label: {
                        Label("Crop, Flip & Straighten", systemImage: "crop.rotate")
                            .font(.system(size: 12.5, weight: .semibold))
                    }
                }
            }
            .padding(12)
        }
        .background(StudioTheme.studioPanelDark)
        .environment(\.colorScheme, .dark)
        .frame(minWidth: 325, idealWidth: 350, maxWidth: 400)
    }

    // MARK: - Header

    private var darkroomHeader: some View {
        HStack(spacing: 8) {
            Circle()
                .fill(StudioTheme.amberGlow)
                .frame(width: 8, height: 8)
                .shadow(color: StudioTheme.amberGlow.opacity(0.85), radius: 5)

            Text("DARKROOM")
                .font(.system(size: 11.5, weight: .bold, design: .monospaced))
                .tracking(1.8)
                .foregroundStyle(StudioTheme.amberGlow)

            Spacer()

            Button("Reset") {
                withAnimation(StudioTheme.quickSpring) {
                    viewModel.resetSelectedPhotoToOriginal()
                }
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .disabled(viewModel.selectedItem == nil || !viewModel.hasAnyEditsToReset)

            Button {
                withAnimation(StudioTheme.fluidSpring) {
                    viewModel.workspaceMode = .stamp
                }
            } label: {
                Text("Done")
                    .font(.system(size: 11.5, weight: .semibold))
            }
            .buttonStyle(.borderedProminent)
            .tint(StudioTheme.amberGlow)
            .controlSize(.small)
        }
        .padding(.horizontal, 2)
    }

    // MARK: - 1-Click Beginner Quick Refine

    private var quickRefineContent: some View {
        VStack(alignment: .leading, spacing: 8) {
            if viewModel.showToolHints {
                GuideCallout(
                    text: "New here? Tap a 1-click starting look below, then fine-tune any slider—double-click a slider name to reset it.",
                    accent: StudioTheme.amberGlow
                )
            }

            LazyVGrid(
                columns: [GridItem(.flexible(), spacing: 6), GridItem(.flexible(), spacing: 6)],
                spacing: 6
            ) {
                ForEach(QuickRefineLook.allCases) { look in
                    Button {
                        withAnimation(StudioTheme.quickSpring) {
                            viewModel.applyQuickRefineLook(look)
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: look.icon)
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundStyle(StudioTheme.amberGlow)
                            Text(look.title)
                                .font(.system(size: 11.5, weight: .medium))
                                .foregroundStyle(.white)
                                .lineLimit(1)
                            Spacer(minLength: 0)
                        }
                        .padding(.horizontal, 9)
                        .padding(.vertical, 7)
                        .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .stroke(Color.white.opacity(0.10), lineWidth: 0.75)
                        )
                    }
                    .buttonStyle(.plain)
                    .disabled(viewModel.selectedItem == nil)
                    .help(look.explanation)
                }
            }
        }
    }

    // MARK: - Visual Film Simulation Swatch Rack

    private var filmRackContent: some View {
        VStack(alignment: .leading, spacing: 10) {
            Picker("Brand", selection: $filmCategoryFilter) {
                ForEach(FilmCategoryTab.allCases, id: \.self) { tab in
                    Text(tab.rawValue).tag(tab)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .controlSize(.small)

            LazyVGrid(
                columns: [GridItem(.flexible(), spacing: 6), GridItem(.flexible(), spacing: 6)],
                spacing: 6
            ) {
                ForEach(filmCategoryFilter.stocks, id: \.self) { stock in
                    let isSelected = viewModel.preset.filmFilter == stock
                    Button {
                        withAnimation(StudioTheme.quickSpring) {
                            viewModel.preset.filmFilter = stock
                        }
                    } label: {
                        HStack(spacing: 7) {
                            RoundedRectangle(cornerRadius: 4, style: .continuous)
                                .fill(
                                    LinearGradient(
                                        colors: [stock.swatchColors.0, stock.swatchColors.1],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    )
                                )
                                .frame(width: 18, height: 18)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                                        .stroke(Color.white.opacity(0.25), lineWidth: 0.6)
                                )

                            Text(stock.displayName)
                                .font(.system(size: 11, weight: isSelected ? .semibold : .regular))
                                .foregroundStyle(isSelected ? .white : Color.white.opacity(0.84))
                                .lineLimit(1)
                                .minimumScaleFactor(0.85)
                            Spacer(minLength: 0)
                        }
                        .padding(.horizontal, 7)
                        .padding(.vertical, 6)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(isSelected ? StudioTheme.amberGlow.opacity(0.20) : Color.white.opacity(0.05))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .stroke(isSelected ? StudioTheme.amberGlow : Color.white.opacity(0.09), lineWidth: isSelected ? 1.25 : 0.75)
                        )
                    }
                    .buttonStyle(.plain)
                    .help(stock.subtitle)
                }
            }

            if viewModel.preset.filmFilter != .none {
                Text(viewModel.preset.filmFilter.subtitle)
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)

                FluidSlider(
                    title: "Simulation Strength",
                    hint: "Blend film look smoothly with your original colors.",
                    showHint: viewModel.showToolHints,
                    value: $viewModel.preset.filmFilterIntensity,
                    range: 0.0...1.0,
                    resetValue: 1.0,
                    format: { String(format: "%.0f%%", $0 * 100) }
                )
            }

            VStack(alignment: .leading, spacing: 3) {
                HStack {
                    Text("Film Grain")
                        .font(.system(size: 11.5, weight: viewModel.preset.filmGrainAmount != nil ? .semibold : .regular))
                        .foregroundStyle(viewModel.preset.filmGrainAmount != nil ? .primary : .secondary)
                    Spacer()
                    if viewModel.preset.filmGrainAmount != nil {
                        Button("Auto") {
                            viewModel.preset.filmGrainAmount = nil
                        }
                        .buttonStyle(.link)
                        .controlSize(.mini)
                    }
                    Text(String(format: "%.0f%%", viewModel.effectiveGrainAmount * 100))
                        .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1.5)
                        .background(Color.white.opacity(0.06), in: Capsule())
                }
                Slider(
                    value: Binding(
                        get: { viewModel.effectiveGrainAmount },
                        set: { viewModel.preset.filmGrainAmount = $0 }
                    ),
                    in: 0.0...1.0
                )
                .controlSize(.small)
                .tint(StudioTheme.amberGlow)
            }
        }
    }

    // MARK: - Light & White Balance

    private var lightAndColorContent: some View {
        VStack(alignment: .leading, spacing: 9) {
            // Instant Auto Enhance + Eyedropper actions
            HStack(spacing: 6) {
                Button {
                    viewModel.toggleAutoEnhance()
                } label: {
                    Label(
                        viewModel.preset.tonalAdjustments.autoEnhance ? "Auto Enhance On" : "Auto Enhance",
                        systemImage: "wand.and.stars"
                    )
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .tint(viewModel.preset.tonalAdjustments.autoEnhance ? StudioTheme.fujiEmerald : nil)
                .controlSize(.small)
                .disabled(viewModel.selectedItem == nil)

                Button {
                    viewModel.isPickingWhiteBalance.toggle()
                    if viewModel.isPickingWhiteBalance {
                        viewModel.isCropping = false
                        viewModel.isComparingSplit = false
                    }
                } label: {
                    Label("WB Eyedropper", systemImage: "eyedropper")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .tint(viewModel.isPickingWhiteBalance ? StudioTheme.amberGlow : nil)
                .controlSize(.small)
                .disabled(viewModel.selectedItem == nil)
            }

            FluidSlider(
                title: "Exposure",
                hint: "Overall brightness like adjusting camera shutter or ISO.",
                showHint: viewModel.showToolHints,
                value: $viewModel.preset.tonalAdjustments.exposureEV,
                range: -2.0...2.0,
                resetValue: 0.0,
                format: { String(format: "%+.2f EV", $0) }
            )
            FluidSlider(
                title: "Contrast",
                value: $viewModel.preset.tonalAdjustments.contrast,
                range: 0.5...1.5,
                resetValue: 1.0,
                format: { String(format: "%.2f", $0) }
            )
            FluidSlider(
                title: "Highlights",
                hint: "Slide left to recover bright skies & blown highlights.",
                showHint: viewModel.showToolHints,
                value: $viewModel.preset.tonalAdjustments.highlights,
                range: 0.0...1.0,
                resetValue: 1.0,
                format: { String(format: "%.2f", $0) }
            )
            FluidSlider(
                title: "Shadows",
                hint: "Slide right to open up dark shadow detail.",
                showHint: viewModel.showToolHints,
                value: $viewModel.preset.tonalAdjustments.shadows,
                range: -0.5...1.0,
                resetValue: 0.0,
                format: { String(format: "%+.2f", $0) }
            )
            FluidSlider(
                title: "Whites",
                value: $viewModel.preset.tonalAdjustments.whites,
                range: -0.25...0.25,
                resetValue: 0.0,
                format: { String(format: "%+.0f", $0 * 400) }
            )
            FluidSlider(
                title: "Blacks",
                value: $viewModel.preset.tonalAdjustments.blacks,
                range: -0.25...0.25,
                resetValue: 0.0,
                format: { String(format: "%+.0f", $0 * 400) }
            )
            FluidSlider(
                title: "Brightness",
                value: $viewModel.preset.tonalAdjustments.brightness,
                range: -0.4...0.4,
                resetValue: 0.0,
                format: { String(format: "%+.2f", $0) }
            )

            Divider().opacity(0.3)

            FluidSlider(
                title: "Warmth (Temp)",
                value: $viewModel.preset.tonalAdjustments.temperatureDelta,
                range: -1800...1800,
                resetValue: 0.0,
                format: { String(format: "%+.0fK", $0) }
            )
            FluidSlider(
                title: "Tint (Green ↔ Magenta)",
                value: $viewModel.preset.tonalAdjustments.tintDelta,
                range: -100...100,
                resetValue: 0.0,
                format: { String(format: "%+.0f", $0) }
            )
            FluidSlider(
                title: "Vibrance",
                hint: "Boosts muted colors gently while protecting skin tones.",
                showHint: viewModel.showToolHints,
                value: $viewModel.preset.tonalAdjustments.vibrance,
                range: -1.0...1.0,
                resetValue: 0.0,
                format: { String(format: "%+.0f%%", $0 * 100) }
            )
            FluidSlider(
                title: "Saturation",
                value: $viewModel.preset.tonalAdjustments.saturation,
                range: 0.0...2.0,
                resetValue: 1.0,
                format: { String(format: "%.2f", $0) }
            )
        }
    }

    // MARK: - Snapseed-Style Detail & Optics

    private var detailAndOpticsContent: some View {
        VStack(alignment: .leading, spacing: 9) {
            FluidSlider(
                title: "Structure / Clarity",
                hint: "Snapseed-style texture punch (+ crisp depth, − soft dream glow).",
                showHint: viewModel.showToolHints,
                value: $viewModel.preset.tonalAdjustments.clarity,
                range: -1.0...1.0,
                resetValue: 0.0,
                accent: StudioTheme.cyanPulse,
                format: { String(format: "%+.0f%%", $0 * 100) }
            )
            FluidSlider(
                title: "Sharpening",
                hint: "Crisps fine edges without adding color speckle.",
                showHint: viewModel.showToolHints,
                value: $viewModel.preset.tonalAdjustments.sharpness,
                range: 0.0...1.0,
                resetValue: 0.0,
                accent: StudioTheme.cyanPulse,
                format: { String(format: "%.0f%%", $0 * 100) }
            )
            FluidSlider(
                title: "Halation / Bloom",
                hint: "Warm analog red-orange glow around bright lamps & highlights.",
                showHint: viewModel.showToolHints,
                value: $viewModel.preset.tonalAdjustments.halation,
                range: 0.0...1.0,
                resetValue: 0.0,
                accent: StudioTheme.amberGlow,
                format: { String(format: "%.0f%%", $0 * 100) }
            )
            FluidSlider(
                title: "Lens Vignette",
                hint: "Subtly darkens corners to draw the eye to your subject.",
                showHint: viewModel.showToolHints,
                value: $viewModel.preset.tonalAdjustments.vignette,
                range: 0.0...1.0,
                resetValue: 0.0,
                accent: StudioTheme.amberGlow,
                format: { String(format: "%.0f%%", $0 * 100) }
            )
        }
    }

    // MARK: - Split Toning

    private var splitToningContent: some View {
        VStack(alignment: .leading, spacing: 10) {
            if viewModel.showToolHints {
                GuideCallout(
                    text: "Color highlights and shadows separately—for example warm gold highlights with cool teal shadows.",
                    accent: StudioTheme.fujiEmerald
                )
            }

            HStack {
                ColorPicker("Highlights Tint", selection: highlightTintBinding, supportsOpacity: false)
                Spacer()
                TextField("#FFD199", text: $viewModel.preset.tonalAdjustments.splitToneHighlightHex)
                    .textFieldStyle(.roundedBorder)
                    .font(.caption.monospaced())
                    .frame(width: 78)
            }
            FluidSlider(
                title: "Highlight Strength",
                value: $viewModel.preset.tonalAdjustments.splitToneHighlightStrength,
                range: 0.0...1.0,
                resetValue: 0.0,
                format: { String(format: "%.0f%%", $0 * 100) }
            )

            Divider().opacity(0.3)

            HStack {
                ColorPicker("Shadows Tint", selection: shadowTintBinding, supportsOpacity: false)
                Spacer()
                TextField("#4A7C89", text: $viewModel.preset.tonalAdjustments.splitToneShadowHex)
                    .textFieldStyle(.roundedBorder)
                    .font(.caption.monospaced())
                    .frame(width: 78)
            }
            FluidSlider(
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
                .tint(StudioTheme.amberGlow)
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
                .tint(viewModel.preset.rotation.flipHorizontal ? StudioTheme.amberGlow : nil)
                .controlSize(.small)
                .disabled(viewModel.selectedItem == nil)

                Button {
                    viewModel.toggleFlipVertical()
                } label: {
                    Label("Flip V", systemImage: "arrow.up.and.down.righttriangle.up.righttriangle.down")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .tint(viewModel.preset.rotation.flipVertical ? StudioTheme.amberGlow : nil)
                .controlSize(.small)
                .disabled(viewModel.selectedItem == nil)
            }

            FluidSlider(
                title: "Straighten (Auto-Trim)",
                hint: "Levels crooked horizons and automatically trims corners.",
                showHint: viewModel.showToolHints,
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
