import PhotoBatchCore
import SwiftUI

/// Dedicated, futuristic Darkroom editing pane with:
/// - Per-Photo vs Batch editing scope (`All Photos` ↔ `This Photo`)
/// - Live Scope RGB Histogram & 1-click Quick Refine Looks
/// - Visual Color-Swatch Film Simulation Rack (19 stocks)
/// - Light & White Balance + Interactive RGB/Master Tone Curves
/// - 6-Band HSL Selective Color Mixer
/// - Snapseed-style Structure/Clarity, Sharpening, Halation & Vignette
/// - Procedural Light Leaks, Analog Dust/Scratches & 90s Quartz LED Date Stamp
/// - Split Toning & Geometry
struct DarkroomInspectorView: View {
    @Bindable var viewModel: PhotoBatchViewModel

    @State private var filmCategoryFilter: FilmCategoryTab = .fujifilm
    @State private var selectedHSLBand: HSLColorBand = .orange
    @State private var expandQuickLooks = true
    @State private var expandFilm = true
    @State private var expandLight = true
    @State private var expandCurves = false
    @State private var expandHSL = false
    @State private var expandDetail = true
    @State private var expandAnalogFX = false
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
                editScopeBar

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
                            if viewModel.activeFilmFilter != .none {
                                Text(viewModel.activeFilmFilter.displayName)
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

                // Interactive RGB + Master Tone Curves
                GlassCard(darkroomStyled: true) {
                    DisclosureGroup(isExpanded: $expandCurves) {
                        toneCurvesContent
                            .padding(.top, 8)
                    } label: {
                        HStack {
                            Label("Tone Curves (RGB)", systemImage: "point.topleft.down.to.point.bottomright.curvepath")
                                .font(.system(size: 12.5, weight: .semibold))
                            Spacer()
                            if !viewModel.activeTonalAdjustments.toneCurves.isIdentity {
                                Circle().fill(StudioTheme.cyanPulse).frame(width: 6, height: 6)
                            }
                        }
                    }
                }

                // 6-Band HSL Selective Color Mixer
                GlassCard(darkroomStyled: true) {
                    DisclosureGroup(isExpanded: $expandHSL) {
                        hslMixerContent
                            .padding(.top, 8)
                    } label: {
                        HStack {
                            Label("HSL Color Mixer", systemImage: "paintpalette")
                                .font(.system(size: 12.5, weight: .semibold))
                            Spacer()
                            if !viewModel.activeTonalAdjustments.hslMixer.isIdentity {
                                Circle().fill(StudioTheme.fujiEmerald).frame(width: 6, height: 6)
                            }
                        }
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

                // Light Leaks, Analog Dust & 90s Quartz LED Date
                GlassCard(darkroomStyled: true) {
                    DisclosureGroup(isExpanded: $expandAnalogFX) {
                        analogFXContent
                            .padding(.top, 8)
                    } label: {
                        HStack {
                            Label("Light Leaks, Dust & Quartz", systemImage: "sun.dust")
                                .font(.system(size: 12.5, weight: .semibold))
                            Spacer()
                            if !viewModel.activeAnalogOverlays.isIdentity || viewModel.activeQuartzDate.enabled {
                                Circle().fill(StudioTheme.amberGlow).frame(width: 6, height: 6)
                            }
                        }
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

    // MARK: - Header & Per-Photo Scope Bar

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

    private var editScopeBar: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Apply Edits To")
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(.secondary)
                Spacer()
                FluidSegmentedSwitch(
                    options: [
                        (DarkroomEditScope.batch, "All Photos", "photo.stack"),
                        (DarkroomEditScope.singlePhoto, "This Photo", "photo")
                    ],
                    selection: $viewModel.darkroomEditScope,
                    accent: StudioTheme.cyanPulse
                )
            }

            if viewModel.selectedPhotoHasDarkroomOverride {
                HStack(spacing: 6) {
                    Image(systemName: "slider.horizontal.3")
                        .font(.caption2)
                        .foregroundStyle(StudioTheme.cyanPulse)
                    Text("Custom override active for this shot")
                        .font(.system(size: 10.5))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Sync All") {
                        viewModel.syncSelectedDarkroomOverrideToBatch()
                    }
                    .buttonStyle(.link)
                    .font(.caption2)
                    Button("Clear") {
                        viewModel.clearSelectedPhotoDarkroomOverride()
                    }
                    .buttonStyle(.link)
                    .font(.caption2)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(StudioTheme.cyanPulse.opacity(0.11), in: RoundedRectangle(cornerRadius: 7))
            }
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
                    let isSelected = viewModel.activeFilmFilter == stock
                    Button {
                        withAnimation(StudioTheme.quickSpring) {
                            viewModel.activeFilmFilter = stock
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

            if viewModel.activeFilmFilter != .none {
                Text(viewModel.activeFilmFilter.subtitle)
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)

                FluidSlider(
                    title: "Simulation Strength",
                    hint: "Blend film look smoothly with your original colors.",
                    showHint: viewModel.showToolHints,
                    value: Binding(
                        get: { viewModel.activeFilmFilterIntensity },
                        set: { viewModel.activeFilmFilterIntensity = $0 }
                    ),
                    range: 0.0...1.0,
                    resetValue: 1.0,
                    format: { String(format: "%.0f%%", $0 * 100) }
                )
            }

            VStack(alignment: .leading, spacing: 3) {
                HStack {
                    Text("Film Grain")
                        .font(.system(size: 11.5, weight: viewModel.activeFilmGrainAmount != nil ? .semibold : .regular))
                        .foregroundStyle(viewModel.activeFilmGrainAmount != nil ? .primary : .secondary)
                    Spacer()
                    if viewModel.activeFilmGrainAmount != nil {
                        Button("Auto") {
                            viewModel.activeFilmGrainAmount = nil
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
                        set: { viewModel.activeFilmGrainAmount = $0 }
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
            HStack(spacing: 6) {
                Button {
                    viewModel.toggleAutoEnhance()
                } label: {
                    Label(
                        viewModel.activeTonalAdjustments.autoEnhance ? "Auto Enhance On" : "Auto Enhance",
                        systemImage: "wand.and.stars"
                    )
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .tint(viewModel.activeTonalAdjustments.autoEnhance ? StudioTheme.fujiEmerald : nil)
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
                value: tonalBinding(\.exposureEV),
                range: -2.0...2.0,
                resetValue: 0.0,
                format: { String(format: "%+.2f EV", $0) }
            )
            FluidSlider(
                title: "Contrast",
                value: tonalBinding(\.contrast),
                range: 0.5...1.5,
                resetValue: 1.0,
                format: { String(format: "%.2f", $0) }
            )
            FluidSlider(
                title: "Highlights",
                hint: "Slide left to recover bright skies & blown highlights.",
                showHint: viewModel.showToolHints,
                value: tonalBinding(\.highlights),
                range: 0.0...1.0,
                resetValue: 1.0,
                format: { String(format: "%.2f", $0) }
            )
            FluidSlider(
                title: "Shadows",
                hint: "Slide right to open up dark shadow detail.",
                showHint: viewModel.showToolHints,
                value: tonalBinding(\.shadows),
                range: -0.5...1.0,
                resetValue: 0.0,
                format: { String(format: "%+.2f", $0) }
            )
            FluidSlider(
                title: "Whites",
                value: tonalBinding(\.whites),
                range: -0.25...0.25,
                resetValue: 0.0,
                format: { String(format: "%+.0f", $0 * 400) }
            )
            FluidSlider(
                title: "Blacks",
                value: tonalBinding(\.blacks),
                range: -0.25...0.25,
                resetValue: 0.0,
                format: { String(format: "%+.0f", $0 * 400) }
            )
            FluidSlider(
                title: "Brightness",
                value: tonalBinding(\.brightness),
                range: -0.4...0.4,
                resetValue: 0.0,
                format: { String(format: "%+.2f", $0) }
            )

            Divider().opacity(0.3)

            FluidSlider(
                title: "Warmth (Temp)",
                value: tonalBinding(\.temperatureDelta),
                range: -1800...1800,
                resetValue: 0.0,
                format: { String(format: "%+.0fK", $0) }
            )
            FluidSlider(
                title: "Tint (Green ↔ Magenta)",
                value: tonalBinding(\.tintDelta),
                range: -100...100,
                resetValue: 0.0,
                format: { String(format: "%+.0f", $0) }
            )
            FluidSlider(
                title: "Vibrance",
                hint: "Boosts muted colors gently while protecting skin tones.",
                showHint: viewModel.showToolHints,
                value: tonalBinding(\.vibrance),
                range: -1.0...1.0,
                resetValue: 0.0,
                format: { String(format: "%+.0f%%", $0 * 100) }
            )
            FluidSlider(
                title: "Saturation",
                value: tonalBinding(\.saturation),
                range: 0.0...2.0,
                resetValue: 1.0,
                format: { String(format: "%.2f", $0) }
            )
        }
    }

    // MARK: - Interactive RGB + Master Tone Curves

    private var toneCurvesContent: some View {
        VStack(alignment: .leading, spacing: 8) {
            if viewModel.showToolHints {
                GuideCallout(
                    text: "Drag any control point to sculpt contrast or lift shadows for a matte film look. Double-click a point to reset it.",
                    accent: StudioTheme.cyanPulse
                )
            }
            ToneCurveEditorView(
                curves: Binding(
                    get: { viewModel.activeTonalAdjustments.toneCurves },
                    set: { viewModel.activeTonalAdjustments.toneCurves = $0 }
                ),
                histogram: viewModel.previewHistogram
            )
        }
    }

    // MARK: - 6-Band HSL Selective Color Mixer

    private var hslMixerContent: some View {
        VStack(alignment: .leading, spacing: 10) {
            if viewModel.showToolHints {
                GuideCallout(
                    text: "Target one color family at a time—e.g. deepen Blue skies, warm Orange skin tones, or mute Neon Greens.",
                    accent: StudioTheme.fujiEmerald
                )
            }

            HStack(spacing: 5) {
                ForEach(HSLColorBand.allCases) { band in
                    let isSelected = selectedHSLBand == band
                    let isModified = !viewModel.activeTonalAdjustments.hslMixer[band].isIdentity
                    Button {
                        withAnimation(StudioTheme.quickSpring) {
                            selectedHSLBand = band
                        }
                    } label: {
                        VStack(spacing: 3) {
                            Circle()
                                .fill(hslSwatchColor(for: band))
                                .frame(width: isSelected ? 18 : 14, height: isSelected ? 18 : 14)
                                .overlay(
                                    Circle().stroke(isSelected ? Color.white : Color.white.opacity(0.25), lineWidth: isSelected ? 2 : 0.75)
                                )
                            Circle()
                                .fill(isModified ? StudioTheme.amberGlow : Color.clear)
                                .frame(width: 4, height: 4)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 3)
                    }
                    .buttonStyle(.plain)
                    .help(band.displayName)
                }
            }

            HStack {
                Text(selectedHSLBand.displayName)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(hslSwatchColor(for: selectedHSLBand))
                Spacer()
                if !viewModel.activeTonalAdjustments.hslMixer[selectedHSLBand].isIdentity {
                    Button("Reset \(selectedHSLBand.displayName)") {
                        viewModel.activeTonalAdjustments.hslMixer[selectedHSLBand] = .neutral
                    }
                    .buttonStyle(.link)
                    .font(.caption2)
                }
            }

            FluidSlider(
                title: "Hue Shift",
                value: Binding(
                    get: { viewModel.activeTonalAdjustments.hslMixer[selectedHSLBand].hue },
                    set: { viewModel.activeTonalAdjustments.hslMixer[selectedHSLBand].hue = $0 }
                ),
                range: -1.0...1.0,
                resetValue: 0.0,
                accent: hslSwatchColor(for: selectedHSLBand),
                format: { String(format: "%+.0f°", $0 * 36) }
            )
            FluidSlider(
                title: "Saturation",
                value: Binding(
                    get: { viewModel.activeTonalAdjustments.hslMixer[selectedHSLBand].saturation },
                    set: { viewModel.activeTonalAdjustments.hslMixer[selectedHSLBand].saturation = $0 }
                ),
                range: -1.0...1.0,
                resetValue: 0.0,
                accent: hslSwatchColor(for: selectedHSLBand),
                format: { String(format: "%+.0f%%", $0 * 100) }
            )
            FluidSlider(
                title: "Luminance",
                value: Binding(
                    get: { viewModel.activeTonalAdjustments.hslMixer[selectedHSLBand].luminance },
                    set: { viewModel.activeTonalAdjustments.hslMixer[selectedHSLBand].luminance = $0 }
                ),
                range: -1.0...1.0,
                resetValue: 0.0,
                accent: hslSwatchColor(for: selectedHSLBand),
                format: { String(format: "%+.0f%%", $0 * 100) }
            )
        }
    }

    private func hslSwatchColor(for band: HSLColorBand) -> Color {
        switch band {
        case .red: return Color(red: 0.96, green: 0.30, blue: 0.28)
        case .orange: return Color(red: 0.98, green: 0.58, blue: 0.20)
        case .yellow: return Color(red: 0.96, green: 0.84, blue: 0.24)
        case .green: return Color(red: 0.26, green: 0.82, blue: 0.46)
        case .blue: return Color(red: 0.28, green: 0.62, blue: 0.98)
        case .purple: return Color(red: 0.72, green: 0.40, blue: 0.96)
        }
    }

    // MARK: - Snapseed-Style Detail & Optics

    private var detailAndOpticsContent: some View {
        VStack(alignment: .leading, spacing: 9) {
            FluidSlider(
                title: "Structure / Clarity",
                hint: "Snapseed-style texture punch (+ crisp depth, − soft dream glow).",
                showHint: viewModel.showToolHints,
                value: tonalBinding(\.clarity),
                range: -1.0...1.0,
                resetValue: 0.0,
                accent: StudioTheme.cyanPulse,
                format: { String(format: "%+.0f%%", $0 * 100) }
            )
            FluidSlider(
                title: "Sharpening",
                hint: "Crisps fine edges without adding color speckle. Zoom in (⌘+) to inspect.",
                showHint: viewModel.showToolHints,
                value: tonalBinding(\.sharpness),
                range: 0.0...1.0,
                resetValue: 0.0,
                accent: StudioTheme.cyanPulse,
                format: { String(format: "%.0f%%", $0 * 100) }
            )
            FluidSlider(
                title: "Halation / Bloom",
                hint: "Warm analog red-orange glow around bright lamps & highlights.",
                showHint: viewModel.showToolHints,
                value: tonalBinding(\.halation),
                range: 0.0...1.0,
                resetValue: 0.0,
                accent: StudioTheme.amberGlow,
                format: { String(format: "%.0f%%", $0 * 100) }
            )
            FluidSlider(
                title: "Lens Vignette",
                hint: "Subtly darkens corners to draw the eye to your subject.",
                showHint: viewModel.showToolHints,
                value: tonalBinding(\.vignette),
                range: 0.0...1.0,
                resetValue: 0.0,
                accent: StudioTheme.amberGlow,
                format: { String(format: "%.0f%%", $0 * 100) }
            )
        }
    }

    // MARK: - Light Leaks, Analog Dust & 90s Quartz LED Date

    private var analogFXContent: some View {
        VStack(alignment: .leading, spacing: 10) {
            if viewModel.showToolHints {
                GuideCallout(
                    text: "Add organic 35mm light leaks, vintage negative dust, or a glowing 90s point-and-shoot Quartz LED date burn.",
                    accent: StudioTheme.amberGlow
                )
            }

            HStack {
                Text("Light Leak Style")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Picker("Leak Style", selection: Binding(
                    get: { viewModel.activeAnalogOverlays.lightLeakStyle },
                    set: { viewModel.activeAnalogOverlays.lightLeakStyle = $0 }
                )) {
                    ForEach(LightLeakStyle.allCases) { style in
                        Text(style.displayName).tag(style)
                    }
                }
                .labelsHidden()
                .controlSize(.small)
            }

            FluidSlider(
                title: "Light Leak Intensity",
                value: Binding(
                    get: { viewModel.activeAnalogOverlays.lightLeakIntensity },
                    set: { viewModel.activeAnalogOverlays.lightLeakIntensity = $0 }
                ),
                range: 0.0...1.0,
                resetValue: 0.0,
                accent: StudioTheme.amberGlow,
                format: { String(format: "%.0f%%", $0 * 100) }
            )

            FluidSlider(
                title: "Analog Dust & Scratches",
                value: Binding(
                    get: { viewModel.activeAnalogOverlays.dustIntensity },
                    set: { viewModel.activeAnalogOverlays.dustIntensity = $0 }
                ),
                range: 0.0...1.0,
                resetValue: 0.0,
                accent: StudioTheme.cyanPulse,
                format: { String(format: "%.0f%%", $0 * 100) }
            )

            if !viewModel.activeAnalogOverlays.isIdentity {
                HStack {
                    Text("Seed #\(viewModel.activeAnalogOverlays.seed)")
                        .font(.caption2.monospaced())
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Shuffle Pattern") {
                        viewModel.activeAnalogOverlays.seed = Int.random(in: 1...9999)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.mini)
                }
            }

            Divider().opacity(0.3)

            Toggle("90s Quartz LED Date Stamp", isOn: Binding(
                get: { viewModel.activeQuartzDate.enabled },
                set: { viewModel.activeQuartzDate.enabled = $0 }
            ))
            .font(.system(size: 12, weight: .semibold))

            if viewModel.activeQuartzDate.enabled {
                HStack {
                    Picker("LED Color", selection: Binding(
                        get: { viewModel.activeQuartzDate.color },
                        set: { viewModel.activeQuartzDate.color = $0 }
                    )) {
                        ForEach(QuartzDateColor.allCases, id: \.self) { c in
                            Text(c.displayName).tag(c)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .controlSize(.small)
                }

                Picker("Format", selection: Binding(
                    get: { viewModel.activeQuartzDate.format },
                    set: { viewModel.activeQuartzDate.format = $0 }
                )) {
                    ForEach(QuartzDateFormat.allCases, id: \.self) { f in
                        Text(f.displayName).tag(f)
                    }
                }
                .controlSize(.small)

                FluidSlider(
                    title: "LED Glow Bloom",
                    value: Binding(
                        get: { viewModel.activeQuartzDate.glowIntensity },
                        set: { viewModel.activeQuartzDate.glowIntensity = $0 }
                    ),
                    range: 0.0...1.0,
                    resetValue: 0.72,
                    accent: StudioTheme.amberGlow,
                    format: { String(format: "%.0f%%", $0 * 100) }
                )
            }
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
                TextField("#FFD199", text: Binding(
                    get: { viewModel.activeTonalAdjustments.splitToneHighlightHex },
                    set: { viewModel.activeTonalAdjustments.splitToneHighlightHex = $0 }
                ))
                .textFieldStyle(.roundedBorder)
                .font(.caption.monospaced())
                .frame(width: 78)
            }
            FluidSlider(
                title: "Highlight Strength",
                value: tonalBinding(\.splitToneHighlightStrength),
                range: 0.0...1.0,
                resetValue: 0.0,
                format: { String(format: "%.0f%%", $0 * 100) }
            )

            Divider().opacity(0.3)

            HStack {
                ColorPicker("Shadows Tint", selection: shadowTintBinding, supportsOpacity: false)
                Spacer()
                TextField("#4A7C89", text: Binding(
                    get: { viewModel.activeTonalAdjustments.splitToneShadowHex },
                    set: { viewModel.activeTonalAdjustments.splitToneShadowHex = $0 }
                ))
                .textFieldStyle(.roundedBorder)
                .font(.caption.monospaced())
                .frame(width: 78)
            }
            FluidSlider(
                title: "Shadow Strength",
                value: tonalBinding(\.splitToneShadowStrength),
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

    // MARK: - Helpers & Color Bindings

    private func tonalBinding(_ keyPath: WritableKeyPath<TonalAdjustments, Double>) -> Binding<Double> {
        Binding(
            get: { viewModel.activeTonalAdjustments[keyPath: keyPath] },
            set: { viewModel.activeTonalAdjustments[keyPath: keyPath] = $0 }
        )
    }

    private var highlightTintBinding: Binding<Color> {
        Binding(
            get: { viewModel.color(from: viewModel.activeTonalAdjustments.splitToneHighlightHex, fallback: RGBAColor(red: 1, green: 0.82, blue: 0.6)) },
            set: { viewModel.activeTonalAdjustments.splitToneHighlightHex = viewModel.hexString(from: $0, includeAlpha: false) }
        )
    }

    private var shadowTintBinding: Binding<Color> {
        Binding(
            get: { viewModel.color(from: viewModel.activeTonalAdjustments.splitToneShadowHex, fallback: RGBAColor(red: 0.29, green: 0.49, blue: 0.54)) },
            set: { viewModel.activeTonalAdjustments.splitToneShadowHex = viewModel.hexString(from: $0, includeAlpha: false) }
        )
    }
}
