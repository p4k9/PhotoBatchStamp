import PhotoBatchCore
import SwiftUI

struct InspectorView: View {
    @Bindable var viewModel: PhotoBatchViewModel
    @State private var isShowingSavePresetField = false
    @State private var newPresetName = ""
    @State private var expandContactSheet = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                darkroomLaunchCard
                presetsCard
                placementCard
                typographyCard
                captionsCard
                exportCard
            }
            .padding(12)
        }
        .background(Color(nsColor: .windowBackgroundColor))
        .frame(minWidth: 300, idealWidth: 330, maxWidth: 380)
    }

    // MARK: - Futuristic Darkroom Launch Card

    private var darkroomLaunchCard: some View {
        Button {
            withAnimation(StudioTheme.fluidSpring) {
                viewModel.workspaceMode = .darkroom
            }
        } label: {
            HStack(spacing: 11) {
                ZStack {
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [StudioTheme.amberGlow, Color(red: 0.88, green: 0.44, blue: 0.16)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                    Image(systemName: "slider.horizontal.below.sun.max")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(Color(red: 0.08, green: 0.06, blue: 0.02))
                }
                .frame(width: 36, height: 36)
                .shadow(color: StudioTheme.amberGlow.opacity(0.35), radius: 6, x: 0, y: 2)

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text("Darkroom Editor")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(Color.white)
                        if viewModel.activeDarkroomEditCount > 0 {
                            Text("\(viewModel.activeDarkroomEditCount)")
                                .font(.system(size: 10, weight: .bold, design: .monospaced))
                                .foregroundStyle(.black)
                                .padding(.horizontal, 5.5)
                                .padding(.vertical, 1)
                                .background(StudioTheme.amberGlow, in: Capsule())
                        }
                    }
                    Text("19 Film Stocks, Clarity, Sharpness, WB & Split Tone")
                        .font(.system(size: 10.5))
                        .foregroundStyle(Color.white.opacity(0.72))
                        .lineLimit(1)
                }

                Spacer()

                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(StudioTheme.amberGlow.opacity(0.88))
            }
            .padding(11)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [StudioTheme.studioCardDark, StudioTheme.studioPanelDark],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(
                        LinearGradient(
                            colors: [StudioTheme.amberGlow.opacity(0.55), StudioTheme.amberGlow.opacity(0.18)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 1
                    )
            )
            .shadow(color: Color.black.opacity(0.22), radius: 8, x: 0, y: 3)
        }
        .buttonStyle(.plain)
        .help("Open focused Darkroom Mode (⌘D)")
    }

    // MARK: - Presets & Copy/Paste Card

    private var presetsCard: some View {
        GlassCard {
            HStack {
                Label("Presets & Style", systemImage: "wand.and.rays")
                    .font(.system(size: 12.5, weight: .semibold))
                Spacer()
                Button {
                    withAnimation(StudioTheme.quickSpring) {
                        isShowingSavePresetField.toggle()
                    }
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

            LazyVGrid(
                columns: [GridItem(.flexible(), spacing: 6), GridItem(.flexible(), spacing: 6), GridItem(.flexible(), spacing: 6)],
                spacing: 6
            ) {
                Button("Polaroid") {
                    withAnimation(StudioTheme.quickSpring) { viewModel.applyPreset(.polaroidClassic) }
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .frame(maxWidth: .infinity)

                Button("Blur Mat") {
                    withAnimation(StudioTheme.quickSpring) { viewModel.applyPreset(.galleryBlurMat) }
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .frame(maxWidth: .infinity)

                Button("35mm Strip") {
                    withAnimation(StudioTheme.quickSpring) { viewModel.applyPreset(.filmStrip35mm) }
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .frame(maxWidth: .infinity)

                Button("Museum Mat") {
                    withAnimation(StudioTheme.quickSpring) { viewModel.applyPreset(.museumArchival) }
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .frame(maxWidth: .infinity)

                Button("Burned-In") {
                    withAnimation(StudioTheme.quickSpring) { viewModel.applyPreset(.burnedInOptical) }
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .frame(maxWidth: .infinity)
            }

            // 1-Click Instant Camera Aspect Locks (auto-crop + authentic frame ratios)
            VStack(alignment: .leading, spacing: 5) {
                Text("Instant Camera Locks")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
                LazyVGrid(
                    columns: [GridItem(.flexible(), spacing: 6), GridItem(.flexible(), spacing: 6)],
                    spacing: 5
                ) {
                    ForEach(InstantFrameFormat.allCases) { format in
                        Button {
                            withAnimation(StudioTheme.quickSpring) {
                                viewModel.applyInstantFrameFormat(format)
                            }
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "camera.aperture")
                                    .font(.system(size: 10))
                                    .foregroundStyle(StudioTheme.amberGlow)
                                Text(format.displayName)
                                    .font(.system(size: 10.5, weight: .medium))
                                    .lineLimit(1)
                                Spacer(minLength: 0)
                            }
                            .padding(.horizontal, 7)
                            .padding(.vertical, 5)
                            .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 7))
                        }
                        .buttonStyle(.plain)
                        .help(format.subtitle)
                    }
                }
            }

            // Quick film simulation selector right inside Stamp Mode
            HStack {
                Text("Film Look")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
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
                .controlSize(.small)
                .frame(maxWidth: 185)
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
                    .tint(StudioTheme.amberGlow)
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
                                    Image(systemName: placementIcon(for: saved.preset.placement))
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

            HStack(spacing: 6) {
                Button("Copy Edits") { viewModel.copyEditsFromSelected() }
                    .controlSize(.small)
                    .disabled(viewModel.selectedItem == nil)
                Button("Paste") { viewModel.pasteEditsToSelected() }
                    .controlSize(.small)
                    .disabled(viewModel.copiedEdits == nil || viewModel.selectedItem == nil)
                Button("Paste All") { viewModel.pasteEditsToAllPhotos() }
                    .controlSize(.small)
                    .disabled(viewModel.copiedEdits == nil || viewModel.items.isEmpty)
            }
        }
    }

    // MARK: - Placement & Frame/Optical Card

    private var placementCard: some View {
        GlassCard {
            Label(
                placementTitle(for: viewModel.preset.placement),
                systemImage: placementIcon(for: viewModel.preset.placement)
            )
            .font(.system(size: 12.5, weight: .semibold))

            switch viewModel.preset.placement {
            case .borderFrame:
                if viewModel.showToolHints {
                    GuideCallout(text: "Adjust the thin side margins and thicker Polaroid bottom chin holding your text.")
                }

                FluidSlider(
                    title: "Side & Top Border",
                    value: sideAndTopBorderBinding,
                    range: 0.0...0.10,
                    resetValue: 0.028,
                    accent: StudioTheme.cyanPulse,
                    format: { String(format: "%.1f%%", $0 * 100) }
                )
                FluidSlider(
                    title: "Bottom Chin",
                    value: Binding(
                        get: { Double(viewModel.preset.borderFrame.bottomBorderRatio) },
                        set: { viewModel.preset.borderFrame.bottomBorderRatio = CGFloat($0) }
                    ),
                    range: 0.05...0.28,
                    resetValue: 0.125,
                    accent: StudioTheme.cyanPulse,
                    format: { String(format: "%.1f%%", $0 * 100) }
                )
                FluidSlider(
                    title: "Chin Vertical Offset",
                    value: Binding(
                        get: { Double(viewModel.preset.borderFrame.anchorVerticalBias) },
                        set: { viewModel.preset.borderFrame.anchorVerticalBias = CGFloat($0) }
                    ),
                    range: -0.25...0.25,
                    resetValue: 0.0,
                    accent: StudioTheme.cyanPulse,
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

            case .blurMatFrame:
                if viewModel.showToolHints {
                    GuideCallout(text: "Softly blurred photo surround with thin inner keyline, plus an optional equal-width outer white mat.")
                }

                Toggle("Add Outer White Mat", isOn: $viewModel.preset.blurMatFrame.showOuterMat)
                    .font(.system(size: 12))

                if viewModel.preset.blurMatFrame.showOuterMat {
                    FluidSlider(
                        title: "Outer Mat Width",
                        value: Binding(
                            get: { Double(viewModel.preset.blurMatFrame.outerMarginRatio) },
                            set: { viewModel.preset.blurMatFrame.outerMarginRatio = CGFloat($0) }
                        ),
                        range: 0.01...0.18,
                        resetValue: 0.08,
                        accent: StudioTheme.cyanPulse,
                        format: { String(format: "%.1f%%", $0 * 100) }
                    )
                    HStack {
                        ColorPicker("Outer Color", selection: blurOuterColorBinding, supportsOpacity: false)
                        Spacer()
                        TextField("#FFFFFF", text: $viewModel.preset.blurMatFrame.outerBorderColorHex)
                            .textFieldStyle(.roundedBorder)
                            .font(.caption.monospaced())
                            .frame(width: 82)
                    }
                }

                FluidSlider(
                    title: "Blurred Photo Mat",
                    value: Binding(
                        get: { Double(viewModel.preset.blurMatFrame.blurBorderRatio) },
                        set: { viewModel.preset.blurMatFrame.blurBorderRatio = CGFloat($0) }
                    ),
                    range: 0.0...0.18,
                    resetValue: 0.072,
                    accent: StudioTheme.cyanPulse,
                    format: { String(format: "%.1f%%", $0 * 100) }
                )
                FluidSlider(
                    title: "Mat Blur Softness",
                    value: Binding(
                        get: { Double(viewModel.preset.blurMatFrame.blurRadiusRatio) },
                        set: { viewModel.preset.blurMatFrame.blurRadiusRatio = CGFloat($0) }
                    ),
                    range: 0.0...0.06,
                    resetValue: 0.022,
                    accent: StudioTheme.amberGlow,
                    format: { String(format: "%.1f%%", $0 * 100) }
                )
                FluidSlider(
                    title: "Inner Keyline Width",
                    value: Binding(
                        get: { Double(viewModel.preset.blurMatFrame.keylineWidthRatio) },
                        set: { viewModel.preset.blurMatFrame.keylineWidthRatio = CGFloat($0) }
                    ),
                    range: 0.0...0.02,
                    resetValue: 0.006,
                    accent: StudioTheme.cyanPulse,
                    format: { String(format: "%.2f%%", $0 * 100) }
                )
                HStack {
                    ColorPicker("Keyline Color", selection: blurKeylineColorBinding, supportsOpacity: false)
                    Spacer()
                    TextField("#E6E3DC", text: $viewModel.preset.blurMatFrame.keylineColorHex)
                        .textFieldStyle(.roundedBorder)
                        .font(.caption.monospaced())
                        .frame(width: 82)
                }

            case .filmStripFrame:
                if viewModel.showToolHints {
                    GuideCallout(text: "Real 35mm film scan simulation: Kodak KS-1870 sprocket holes with scanner backlight bloom, celluloid grain, DX barcodes, and physical film gates.")
                }

                // Strip Orientation (Auto / Horizontal / Vertical)
                HStack {
                    Text("Orientation")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Picker("Orientation", selection: $viewModel.preset.filmStripFrame.orientation) {
                        ForEach(FilmStripOrientation.allCases, id: \.self) { orient in
                            Text(orient.displayName).tag(orient)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .controlSize(.small)
                    .frame(maxWidth: 190)
                }

                // Chemical Film Base Style (auto-sets authentic base & edge-imprint colors)
                HStack {
                    Text("Film Base")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Picker(
                        "Film Base",
                        selection: Binding(
                            get: { viewModel.preset.filmStripFrame.baseStyle },
                            set: { newStyle in
                                viewModel.preset.filmStripFrame.baseStyle = newStyle
                                viewModel.preset.filmStripFrame.filmBaseColorHex = newStyle.defaultBaseHex
                                viewModel.preset.filmStripFrame.markingColorHex = newStyle.defaultMarkingHex
                            }
                        )
                    ) {
                        ForEach(FilmBaseStyle.allCases, id: \.self) { style in
                            Text(style.displayName).tag(style)
                        }
                    }
                    .labelsHidden()
                    .controlSize(.small)
                    .frame(maxWidth: 155)
                }

                // Sprocket Backing (Backlit Light Table vs Dark Flatbed)
                HStack {
                    Text("Sprockets")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Picker("Sprocket Backing", selection: $viewModel.preset.filmStripFrame.sprocketBacking) {
                        ForEach(SprocketBackingStyle.allCases, id: \.self) { backing in
                            Text(backing.displayName).tag(backing)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .controlSize(.small)
                    .frame(maxWidth: 190)
                }

                // Camera Gate vs Hand-Filed Darkroom Enlarger Carrier
                HStack {
                    Text("Gate Edge")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Picker("Gate Style", selection: $viewModel.preset.filmStripFrame.gateStyle) {
                        ForEach(FilmGateStyle.allCases, id: \.self) { gate in
                            Text(gate.displayName).tag(gate)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .controlSize(.small)
                    .frame(maxWidth: 190)
                }

                VStack(alignment: .leading, spacing: 5) {
                    Toggle("Sprocket Perforations (KS-1870)", isOn: $viewModel.preset.filmStripFrame.showSprockets)
                    Toggle("Factory Edge Markings", isOn: $viewModel.preset.filmStripFrame.showEdgeMarkings)
                    Toggle("35mm DX Optical Barcode", isOn: $viewModel.preset.filmStripFrame.showDXBarcode)
                    Toggle("Adjacent Frame Peek", isOn: $viewModel.preset.filmStripFrame.showNeighborFramePeek)
                }
                .font(.system(size: 12))

                Stepper(
                    "Start Frame #\(viewModel.preset.filmStripFrame.frameNumber)",
                    value: $viewModel.preset.filmStripFrame.frameNumber,
                    in: 1...36
                )
                .font(.system(size: 12))

                VStack(alignment: .leading, spacing: 3) {
                    Text("Custom Edge Stock Label (optional)")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    TextField("Auto from Film Look (e.g. KODAK 400TX)", text: $viewModel.preset.filmStripFrame.customStockLabel)
                        .textFieldStyle(.roundedBorder)
                        .font(.caption.monospaced())
                }

                FluidSlider(
                    title: "Scanner Backlight Bloom",
                    hint: "Optical lamp halation glowing around backlit sprocket holes & markings.",
                    showHint: viewModel.showToolHints,
                    value: $viewModel.preset.filmStripFrame.backlightBloom,
                    range: 0.0...1.0,
                    resetValue: 0.65,
                    accent: StudioTheme.amberGlow,
                    format: { String(format: "%.0f%%", $0 * 100) }
                )

                FluidSlider(
                    title: "Rebate Grain & Dust",
                    hint: "Continuous celluloid emulsion grain & fine scanner glass dust.",
                    showHint: viewModel.showToolHints,
                    value: $viewModel.preset.filmStripFrame.rebateGrainStrength,
                    range: 0.0...1.0,
                    resetValue: 0.55,
                    accent: StudioTheme.cyanPulse,
                    format: { String(format: "%.0f%%", $0 * 100) }
                )

                FluidSlider(
                    title: "Celluloid Rail Width",
                    value: Binding(
                        get: { Double(viewModel.preset.filmStripFrame.railHeightRatio) },
                        set: { viewModel.preset.filmStripFrame.railHeightRatio = CGFloat($0) }
                    ),
                    range: 0.12...0.28,
                    resetValue: 0.205,
                    accent: StudioTheme.amberGlow,
                    format: { String(format: "%.1f%%", $0 * 100) }
                )

                HStack {
                    ColorPicker("Film Base", selection: filmBaseColorBinding, supportsOpacity: false)
                    Spacer()
                    TextField("#100E0C", text: $viewModel.preset.filmStripFrame.filmBaseColorHex)
                        .textFieldStyle(.roundedBorder)
                        .font(.caption.monospaced())
                        .frame(width: 82)
                }
                HStack {
                    ColorPicker("Edge Ink", selection: filmMarkingColorBinding, supportsOpacity: false)
                    Spacer()
                    TextField("#F0A43A", text: $viewModel.preset.filmStripFrame.markingColorHex)
                        .textFieldStyle(.roundedBorder)
                        .font(.caption.monospaced())
                        .frame(width: 82)
                }

            case .museumMatFrame:
                if viewModel.showToolHints {
                    GuideCallout(text: "Archival double-bevel museum mat with generous paper margins and a realistic recessed window shadow.")
                }

                FluidSlider(
                    title: "Archival Outer Mat",
                    value: Binding(
                        get: { Double(viewModel.preset.museumMatFrame.outerMatRatio) },
                        set: { viewModel.preset.museumMatFrame.outerMatRatio = CGFloat($0) }
                    ),
                    range: 0.04...0.26,
                    resetValue: 0.14,
                    accent: StudioTheme.cyanPulse,
                    format: { String(format: "%.1f%%", $0 * 100) }
                )
                FluidSlider(
                    title: "Inner Bevel Width",
                    value: Binding(
                        get: { Double(viewModel.preset.museumMatFrame.innerBevelRatio) },
                        set: { viewModel.preset.museumMatFrame.innerBevelRatio = CGFloat($0) }
                    ),
                    range: 0.0...0.045,
                    resetValue: 0.014,
                    accent: StudioTheme.cyanPulse,
                    format: { String(format: "%.1f%%", $0 * 100) }
                )
                FluidSlider(
                    title: "Recessed Inner Shadow",
                    value: $viewModel.preset.museumMatFrame.recessShadowStrength,
                    range: 0.0...1.0,
                    resetValue: 0.55,
                    accent: StudioTheme.amberGlow,
                    format: { String(format: "%.0f%%", $0 * 100) }
                )
                HStack {
                    ColorPicker("Mat Paper", selection: museumMatColorBinding, supportsOpacity: false)
                    Spacer()
                    TextField("#F6F4EF", text: $viewModel.preset.museumMatFrame.matColorHex)
                        .textFieldStyle(.roundedBorder)
                        .font(.caption.monospaced())
                        .frame(width: 82)
                }
                HStack {
                    ColorPicker("Bevel Cut", selection: museumBevelColorBinding, supportsOpacity: false)
                    Spacer()
                    TextField("#DFD9CD", text: $viewModel.preset.museumMatFrame.bevelColorHex)
                        .textFieldStyle(.roundedBorder)
                        .font(.caption.monospaced())
                        .frame(width: 82)
                }

            case .burnedIn:
                if viewModel.showToolHints {
                    GuideCallout(text: "Auto mode measures photo brightness and picks light glowing ink on dark scenes or dark ink on bright scenes.")
                }

                Picker("Optical Blend", selection: $viewModel.preset.burnedIn.blendMode) {
                    Text("Auto (Luminance)").tag(OpticalBlendMode.auto)
                    Text("Screen").tag(OpticalBlendMode.screen)
                    Text("Addition").tag(OpticalBlendMode.addition)
                    Text("Multiply").tag(OpticalBlendMode.multiply)
                }

                FluidSlider(
                    title: "Stamp Opacity",
                    value: Binding(
                        get: { Double(viewModel.preset.burnedIn.opacity) },
                        set: { viewModel.preset.burnedIn.opacity = CGFloat($0) }
                    ),
                    range: 0.15...1.0,
                    resetValue: 0.88,
                    accent: StudioTheme.cyanPulse,
                    format: { String(format: "%.0f%%", $0 * 100) }
                )
                FluidSlider(
                    title: "Bottom Inset",
                    value: Binding(
                        get: { Double(viewModel.preset.burnedIn.bottomInsetRatio) },
                        set: { viewModel.preset.burnedIn.bottomInsetRatio = CGFloat($0) }
                    ),
                    range: 0.01...0.15,
                    resetValue: 0.042,
                    accent: StudioTheme.cyanPulse,
                    format: { String(format: "%.1f%%", $0 * 100) }
                )
                FluidSlider(
                    title: "Optical Glow Radius",
                    value: Binding(
                        get: { Double(viewModel.preset.burnedIn.glowRadiusRatio) },
                        set: { viewModel.preset.burnedIn.glowRadiusRatio = CGFloat($0) }
                    ),
                    range: 0.0...0.025,
                    resetValue: 0.006,
                    accent: StudioTheme.amberGlow,
                    format: { String(format: "%.2f%%", $0 * 100) }
                )
                FluidSlider(
                    title: "Glow Intensity",
                    value: Binding(
                        get: { Double(viewModel.preset.burnedIn.glowOpacity) },
                        set: { viewModel.preset.burnedIn.glowOpacity = CGFloat($0) }
                    ),
                    range: 0.0...1.0,
                    resetValue: 0.38,
                    accent: StudioTheme.amberGlow,
                    format: { String(format: "%.0f%%", $0 * 100) }
                )
            }
        }
    }

    // MARK: - Typography & Extended EXIF Card

    private var typographyCard: some View {
        GlassCard {
            HStack {
                Label("Data Stamp & EXIF", systemImage: "textformat")
                    .font(.system(size: 12.5, weight: .semibold))
                Spacer()
                Toggle("Show", isOn: $viewModel.preset.showDataStamp)
                    .toggleStyle(.switch)
                    .controlSize(.mini)
                    .labelsHidden()
                    .help(viewModel.preset.showDataStamp ? "Hide data stamp (keep edits & border)" : "Show EXIF & caption data stamp")
            }

            if !viewModel.preset.showDataStamp {
                GuideCallout(
                    text: "Data stamp is hidden — your darkroom edits, film look, and border frame are applied cleanly with no text overlay.",
                    accent: StudioTheme.amberGlow
                )
            } else {
                HStack {
                    Text("Alignment")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    FluidSegmentedSwitch(
                        options: [
                            (StampAlignment.left, "Left", "text.alignleft"),
                            (StampAlignment.center, "Center", "text.aligncenter"),
                            (StampAlignment.right, "Right", "text.alignright")
                        ],
                        selection: $viewModel.preset.stampAlignment,
                        accent: StudioTheme.cyanPulse
                    )
                }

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

                FluidSlider(
                    title: "Font Size",
                    value: Binding(
                        get: { Double(viewModel.preset.fontSizeRatio) },
                        set: { viewModel.preset.fontSizeRatio = CGFloat($0) }
                    ),
                    range: 0.014...0.075,
                    resetValue: 0.030,
                    accent: StudioTheme.cyanPulse,
                    format: { String(format: "%.1f%%", $0 * 100) }
                )

                FluidSlider(
                    title: "EXIF Spacing",
                    value: Binding(
                        get: { Double(viewModel.preset.exifItemSpacing) },
                        set: { viewModel.preset.exifItemSpacing = CGFloat($0) }
                    ),
                    range: 0.4...4.0,
                    resetValue: 1.8,
                    accent: StudioTheme.cyanPulse,
                    format: { String(format: "%.1f×", $0) }
                )

                VStack(alignment: .leading, spacing: 5) {
                    Toggle("Lowercase ISO (iso 3200)", isOn: $viewModel.preset.lowercaseISO)
                    Toggle("Show Shutter Unit (1/400s)", isOn: $viewModel.preset.showShutterUnit)
                    Toggle("Show Camera Model", isOn: $viewModel.preset.showCameraModel)
                    Toggle("Show Focal Length (35mm)", isOn: $viewModel.preset.showFocalLength)
                    Toggle("Show Lens Name", isOn: $viewModel.preset.showLensModel)
                }
                .font(.system(size: 12))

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
    }

    // MARK: - Captions & EXIF Date Card

    @ViewBuilder
    private var captionsCard: some View {
        if viewModel.preset.showDataStamp {
            GlassCard {
                Label("Caption & Date Line", systemImage: "text.alignleft")
                    .font(.system(size: 12.5, weight: .semibold))

                // Visual schematic of the single bottom line reflecting alignment
                stampLineSchematic

                VStack(alignment: .leading, spacing: 4) {
                    Text("Batch Caption")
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

                Toggle("Add EXIF Date", isOn: $viewModel.preset.showCaptureDate)
                    .font(.system(size: 12))

                if viewModel.preset.showCaptureDate {
                    Picker("Date Format", selection: $viewModel.preset.dateFormatStyle) {
                        ForEach(StampDateFormat.allCases, id: \.self) { style in
                            Text(style.displayName).tag(style)
                        }
                    }

                    DatePicker(
                        "Stamp Date",
                        selection: Binding(
                            get: { viewModel.selectedPhotoPickerDate },
                            set: { viewModel.setSelectedPhotoDateOverride($0) }
                        ),
                        displayedComponents: [.date]
                    )
                    .datePickerStyle(.compact)

                    HStack {
                        if viewModel.selectedPhotoHasDateOverride {
                            Text("Custom date active")
                                .font(.caption2)
                                .foregroundStyle(StudioTheme.amberGlow)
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
    }

    private var stampLineSchematic: some View {
        let hasCap = viewModel.preset.captionText?.isEmpty == false
        let hasDate = viewModel.preset.showCaptureDate
        return HStack(spacing: 8) {
            if viewModel.preset.stampAlignment == .right {
                Spacer(minLength: 4)
            }
            if viewModel.preset.stampAlignment == .center && !hasCap && !hasDate {
                Spacer(minLength: 4)
                Text("EXIF Data")
                    .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                    .foregroundStyle(.primary)
                Spacer(minLength: 4)
            } else {
                if hasCap || viewModel.preset.stampAlignment == .center {
                    Text(hasCap ? "Caption" : "Left")
                        .font(.system(size: 9.5, weight: .medium, design: .monospaced))
                        .foregroundStyle(hasCap ? Color.primary : Color.secondary.opacity(0.45))
                }
                if viewModel.preset.stampAlignment == .center { Spacer(minLength: 4) }
                if hasDate || viewModel.preset.stampAlignment == .center {
                    Text(hasDate ? "Date" : "·")
                        .font(.system(size: 9.5, weight: .medium, design: .monospaced))
                        .foregroundStyle(hasDate ? StudioTheme.amberGlow : Color.secondary.opacity(0.45))
                }
                if viewModel.preset.stampAlignment == .center { Spacer(minLength: 4) }
                Text("EXIF Data")
                    .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                    .foregroundStyle(.primary)
            }
            if viewModel.preset.stampAlignment == .left {
                Spacer(minLength: 4)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 6))
    }

    // MARK: - Export Card

    private var exportCard: some View {
        GlassCard {
            Label("Export", systemImage: "square.and.arrow.up")
                .font(.system(size: 12.5, weight: .semibold))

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
                FluidSlider(
                    title: "Quality",
                    value: $viewModel.exportOptions.quality,
                    range: 0.5...1.0,
                    resetValue: 0.92,
                    accent: StudioTheme.fujiEmerald,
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

            VStack(alignment: .leading, spacing: 5) {
                Toggle("Preserve EXIF Metadata", isOn: $viewModel.exportOptions.preserveExifMetadata)
                Toggle("Overwrite Existing Files", isOn: $viewModel.exportOptions.overwriteExisting)
                if viewModel.pickedCount > 0 {
                    Toggle("Export Picked Only (\(viewModel.pickedCount))", isOn: $viewModel.exportPickedOnly)
                }
            }
            .font(.system(size: 12))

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
                .tint(StudioTheme.amberGlow)
                .controlSize(.large)
                .disabled(exportCount == 0 || viewModel.isExporting)

                Divider().opacity(0.3).padding(.vertical, 2)

                // Darkroom Contact Sheet / Proof Grid Exporter
                DisclosureGroup(isExpanded: $expandContactSheet) {
                    VStack(alignment: .leading, spacing: 8) {
                        Picker("Grid", selection: $viewModel.contactSheetOptions.gridLayout) {
                            ForEach(ContactSheetGridLayout.allCases, id: \.self) { grid in
                                Text(grid.displayName).tag(grid)
                            }
                        }
                        .controlSize(.small)

                        Picker("Paper", selection: $viewModel.contactSheetOptions.background) {
                            ForEach(ContactSheetBackground.allCases, id: \.self) { bg in
                                Text(bg.displayName).tag(bg)
                            }
                        }
                        .pickerStyle(.segmented)
                        .controlSize(.small)

                        TextField("Sheet Title", text: $viewModel.contactSheetOptions.sheetTitle)
                            .textFieldStyle(.roundedBorder)
                            .font(.caption.monospaced())

                        HStack(spacing: 12) {
                            Toggle("Frame #", isOn: $viewModel.contactSheetOptions.showFrameNumbers)
                            Toggle("EXIF", isOn: $viewModel.contactSheetOptions.showExifCaptions)
                        }
                        .font(.caption)

                        Button {
                            viewModel.presentExportContactSheetPanelAndRun()
                        } label: {
                            HStack {
                                Spacer()
                                Label("Export Contact Sheet…", systemImage: "square.grid.3x3")
                                Spacer()
                            }
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.regular)
                        .disabled(exportCount == 0 || viewModel.isExporting)
                    }
                    .padding(.top, 6)
                } label: {
                    Label("Contact Sheet / Proof Grid", systemImage: "square.grid.3x3")
                        .font(.system(size: 11.5, weight: .semibold))
                }
            }
            .padding(.top, 2)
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

    private var blurOuterColorBinding: Binding<Color> {
        Binding(
            get: { viewModel.color(from: viewModel.preset.blurMatFrame.outerBorderColorHex, fallback: .white) },
            set: { viewModel.preset.blurMatFrame.outerBorderColorHex = viewModel.hexString(from: $0, includeAlpha: false) }
        )
    }

    private var blurKeylineColorBinding: Binding<Color> {
        Binding(
            get: { viewModel.color(from: viewModel.preset.blurMatFrame.keylineColorHex, fallback: RGBAColor(red: 0.90, green: 0.89, blue: 0.86, alpha: 1.0)) },
            set: { viewModel.preset.blurMatFrame.keylineColorHex = viewModel.hexString(from: $0, includeAlpha: false) }
        )
    }

    private var filmBaseColorBinding: Binding<Color> {
        Binding(
            get: { viewModel.color(from: viewModel.preset.filmStripFrame.filmBaseColorHex, fallback: RGBAColor(red: 0.067, green: 0.067, blue: 0.075, alpha: 1.0)) },
            set: { viewModel.preset.filmStripFrame.filmBaseColorHex = viewModel.hexString(from: $0, includeAlpha: false) }
        )
    }

    private var filmMarkingColorBinding: Binding<Color> {
        Binding(
            get: { viewModel.color(from: viewModel.preset.filmStripFrame.markingColorHex, fallback: RGBAColor(red: 0.95, green: 0.66, blue: 0.23, alpha: 1.0)) },
            set: { viewModel.preset.filmStripFrame.markingColorHex = viewModel.hexString(from: $0, includeAlpha: false) }
        )
    }

    private var museumMatColorBinding: Binding<Color> {
        Binding(
            get: { viewModel.color(from: viewModel.preset.museumMatFrame.matColorHex, fallback: RGBAColor(red: 0.965, green: 0.957, blue: 0.937, alpha: 1.0)) },
            set: { viewModel.preset.museumMatFrame.matColorHex = viewModel.hexString(from: $0, includeAlpha: false) }
        )
    }

    private var museumBevelColorBinding: Binding<Color> {
        Binding(
            get: { viewModel.color(from: viewModel.preset.museumMatFrame.bevelColorHex, fallback: RGBAColor(red: 0.875, green: 0.85, blue: 0.80, alpha: 1.0)) },
            set: { viewModel.preset.museumMatFrame.bevelColorHex = viewModel.hexString(from: $0, includeAlpha: false) }
        )
    }

    private func placementTitle(for placement: StampPlacement) -> String {
        switch placement {
        case .borderFrame: return "Polaroid Frame"
        case .blurMatFrame: return "Blur Mat Frame"
        case .filmStripFrame: return "35mm Film Strip"
        case .museumMatFrame: return "Museum Double-Bevel Mat"
        case .burnedIn: return "Optical Burn-In"
        }
    }

    private func placementIcon(for placement: StampPlacement) -> String {
        switch placement {
        case .borderFrame: return "photo.artframe"
        case .blurMatFrame: return "rectangle.inset.filled"
        case .filmStripFrame: return "film"
        case .museumMatFrame: return "square.on.square.dashed"
        case .burnedIn: return "sparkles"
        }
    }

    private var matColorBinding: Binding<Color> {
        Binding(
            get: { viewModel.color(from: viewModel.exportOptions.matBackgroundHex, fallback: .white) },
            set: { viewModel.exportOptions.matBackgroundHex = viewModel.hexString(from: $0, includeAlpha: false) }
        )
    }
}
