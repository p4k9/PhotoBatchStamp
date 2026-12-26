import AppKit
import PhotoBatchCore
import SwiftUI
import UniformTypeIdentifiers

struct PreviewCanvasView: View {
    @Bindable var viewModel: PhotoBatchViewModel
    @Environment(\.colorScheme) private var systemColorScheme
    @State private var isDropTargeted = false
    @State private var keyDownMonitor: Any?
    @State private var keyUpMonitor: Any?
    @State private var panDragStartOffset: CGSize?
    @State private var pinchStartZoom: CGFloat?

    private var isDarkroom: Bool {
        viewModel.workspaceMode == .darkroom
    }

    var body: some View {
        VStack(spacing: 0) {
            previewHeaderBar
            Divider().opacity(isDarkroom ? 0.25 : 0.6)

            ZStack {
                canvasBackdrop

                if viewModel.isCropping {
                    if let uncropped = viewModel.uncroppedPreviewImage {
                        VStack(spacing: 0) {
                            CropOverlayView(
                                image: uncropped,
                                cropRect: $viewModel.draftCropRect,
                                aspectRatio: viewModel.cropAspectRatio
                            )
                            .padding(24)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)

                            Divider()
                            cropActionToolbar
                        }
                    } else {
                        ProgressView("Preparing crop view…")
                    }
                } else if viewModel.isPeekingOriginal, let original = viewModel.originalPreviewImage {
                    ZStack(alignment: .top) {
                        Image(nsImage: original)
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                            .shadow(color: .black.opacity(0.42), radius: 18, x: 0, y: 8)
                            .padding(.horizontal, 28)
                            .padding(.top, 24)
                            .padding(.bottom, 76)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)

                        HStack(spacing: 6) {
                            Circle().fill(StudioTheme.cyanPulse).frame(width: 7, height: 7)
                            Text("Original Photo  •  Release Space to return")
                                .font(.system(size: 11.5, weight: .semibold))
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(.ultraThinMaterial, in: Capsule())
                        .overlay(Capsule().stroke(Color.white.opacity(0.18), lineWidth: 1))
                        .padding(.top, 14)
                    }
                } else if viewModel.isComparingSplit,
                          let original = viewModel.originalPreviewImage,
                          let edited = viewModel.activePreviewImage {
                    BeforeAfterComparisonView(
                        originalImage: original,
                        editedImage: edited,
                        splitPosition: $viewModel.splitPosition
                    )
                    .padding(.horizontal, 24)
                    .padding(.top, 20)
                    .padding(.bottom, 76)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if let previewImage = viewModel.activePreviewImage {
                    if viewModel.isPickingWhiteBalance {
                        WhiteBalancePickerCanvas(image: previewImage) { normalizedPoint in
                            viewModel.applyWhiteBalanceEyedropper(atNormalizedTopLeft: normalizedPoint)
                        }
                        .padding(.horizontal, 28)
                        .padding(.top, 52)
                        .padding(.bottom, 76)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .overlay(alignment: .top) {
                            HStack(spacing: 8) {
                                Image(systemName: "eyedropper")
                                    .foregroundStyle(StudioTheme.amberGlow)
                                Text("Click any neutral gray or white spot to balance color")
                                    .font(.system(size: 12, weight: .medium))
                                Button("Cancel") {
                                    viewModel.isPickingWhiteBalance = false
                                }
                                .buttonStyle(.link)
                                .controlSize(.small)
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(.ultraThinMaterial, in: Capsule())
                            .overlay(Capsule().stroke(StudioTheme.amberGlow.opacity(0.4), lineWidth: 1))
                            .padding(.top, 12)
                        }
                    } else {
                        ZStack(alignment: .top) {
                            Image(nsImage: previewImage)
                                .resizable()
                                .aspectRatio(contentMode: .fit)
                                .shadow(
                                    color: .black.opacity(isDarkroom ? 0.62 : 0.34),
                                    radius: isDarkroom ? 22 : 16,
                                    x: 0,
                                    y: 8
                                )
                                .scaleEffect(viewModel.canvasZoom)
                                .offset(viewModel.canvasPanOffset)
                                .padding(.horizontal, 28)
                                .padding(.top, 22)
                                .padding(.bottom, 76)
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                                .contentShape(Rectangle())
                                .gesture(
                                    DragGesture()
                                        .onChanged { value in
                                            guard viewModel.canvasZoom > 1.01 else { return }
                                            if panDragStartOffset == nil {
                                                panDragStartOffset = viewModel.canvasPanOffset
                                            }
                                            let base = panDragStartOffset ?? .zero
                                            viewModel.canvasPanOffset = CGSize(
                                                width: base.width + value.translation.width,
                                                height: base.height + value.translation.height
                                            )
                                        }
                                        .onEnded { _ in
                                            panDragStartOffset = nil
                                        }
                                )
                                .gesture(
                                    MagnificationGesture()
                                        .onChanged { scale in
                                            if pinchStartZoom == nil {
                                                pinchStartZoom = viewModel.canvasZoom
                                            }
                                            let base = pinchStartZoom ?? 1.0
                                            viewModel.setCanvasZoom(base * scale)
                                        }
                                        .onEnded { _ in
                                            pinchStartZoom = nil
                                        }
                                )
                                .onTapGesture(count: 2) {
                                    withAnimation(StudioTheme.fluidSpring) {
                                        if viewModel.canvasZoom > 1.05 {
                                            viewModel.resetCanvasZoom()
                                        } else {
                                            viewModel.setCanvasZoom(2.0)
                                        }
                                    }
                                }
                                .clipped()

                            // Floating zoom indicator pill when zoomed in for localized inspection
                            if viewModel.canvasZoom > 1.01 {
                                HStack(spacing: 8) {
                                    Image(systemName: "magnifyingglass")
                                        .font(.system(size: 11, weight: .semibold))
                                        .foregroundStyle(StudioTheme.amberGlow)
                                    Text("\(Int((viewModel.canvasZoom * 100).rounded()))%  •  Drag to pan  •  Double-click to Fit")
                                        .font(.system(size: 11, weight: .medium))
                                    Button("Fit") {
                                        withAnimation(StudioTheme.quickSpring) {
                                            viewModel.resetCanvasZoom()
                                        }
                                    }
                                    .buttonStyle(.link)
                                    .controlSize(.small)
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(StudioTheme.studioCardDark.opacity(0.9), in: Capsule())
                                .overlay(Capsule().stroke(StudioTheme.amberGlow.opacity(0.35), lineWidth: 1))
                                .padding(.top, 12)
                            }
                        }
                    }
                } else if viewModel.selectedItem != nil {
                    ProgressView("Rendering preview…")
                } else {
                    emptyDropZone
                }

                // Floating futuristic bottom action dock whenever a photo is loaded (outside Crop Mode)
                if viewModel.selectedItem != nil && !viewModel.isCropping {
                    VStack {
                        Spacer()
                        floatingCanvasDock
                            .padding(.bottom, 14)
                    }
                }

                // Subtle top-right processing pill
                if (viewModel.isRenderingPreview && viewModel.previewImage != nil) || viewModel.isRunningAutoCrop {
                    VStack {
                        HStack {
                            Spacer()
                            HStack(spacing: 6) {
                                ProgressView()
                                    .controlSize(.small)
                                if viewModel.isRunningAutoCrop {
                                    Text(viewModel.batchAutoCropProgress.map { "AI Auto-Crop \($0)…" } ?? "AI Auto-Crop…")
                                        .font(.caption.weight(.medium))
                                }
                            }
                            .padding(.horizontal, 11)
                            .padding(.vertical, 6)
                            .background(.ultraThinMaterial, in: Capsule())
                            .overlay(Capsule().stroke(Color.white.opacity(0.14), lineWidth: 0.75))
                        }
                        Spacer()
                    }
                    .padding(14)
                }

                // Drag-and-drop highlight ring
                if isDropTargeted {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(StudioTheme.amberGlow.opacity(0.08))
                        .overlay(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .stroke(StudioTheme.amberGlow, style: StrokeStyle(lineWidth: 2.5, dash: [8]))
                        )
                        .overlay {
                            Label("Drop photos or folders to add to batch", systemImage: "square.and.arrow.down")
                                .font(.title3.weight(.semibold))
                                .padding(.horizontal, 20)
                                .padding(.vertical, 12)
                                .background(.regularMaterial, in: Capsule())
                        }
                        .padding(16)
                }
            }
            .onDrop(of: [.fileURL], isTargeted: $isDropTargeted) { providers in
                handleFileDrop(providers: providers, viewModel: viewModel)
            }

            if viewModel.isExporting || viewModel.lastExportSummary != nil || viewModel.statusBanner != nil {
                Divider().opacity(isDarkroom ? 0.25 : 0.4)
                exportFooterBar
            }
        }
        .environment(\.colorScheme, isDarkroom ? .dark : systemColorScheme)
        .onAppear { installSpacebarPeekMonitors() }
        .onDisappear { removeSpacebarPeekMonitors() }
    }

    // MARK: - Ambient Canvas Backdrop

    private var canvasBackdrop: some View {
        ZStack {
            if isDarkroom {
                StudioTheme.studioCanvasDark
                RadialGradient(
                    colors: [StudioTheme.amberGlow.opacity(0.06), .clear],
                    center: .top,
                    startRadius: 20,
                    endRadius: 520
                )
            } else {
                Color(nsColor: .underPageBackgroundColor)
                RadialGradient(
                    colors: [Color.accentColor.opacity(0.04), .clear],
                    center: .topLeading,
                    startRadius: 20,
                    endRadius: 480
                )
            }
        }
    }

    // MARK: - Clean Top Studio Header Bar

    private var previewHeaderBar: some View {
        HStack(spacing: 12) {
            if isDarkroom {
                Button {
                    withAnimation(StudioTheme.fluidSpring) {
                        viewModel.showFilmstripInDarkroom.toggle()
                    }
                } label: {
                    Image(systemName: "sidebar.leading")
                        .font(.system(size: 13, weight: .medium))
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .tint(viewModel.showFilmstripInDarkroom ? StudioTheme.amberGlow : nil)
                .help("Show or hide photo queue")
            }

            if let item = viewModel.selectedItem {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 7) {
                        Text(item.filename)
                            .font(.system(size: 13.5, weight: .semibold))
                            .lineLimit(1)
                            .truncationMode(.middle)

                        if viewModel.activeFilmFilter != .none {
                            HStack(spacing: 4) {
                                Circle()
                                    .fill(viewModel.activeFilmFilter.swatchColors.0)
                                    .frame(width: 6, height: 6)
                                Text(viewModel.activeFilmFilter.displayName)
                                    .font(.system(size: 10, weight: .semibold))
                                    .lineLimit(1)
                            }
                            .fixedSize(horizontal: true, vertical: false)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(StudioTheme.amberGlow.opacity(0.16), in: Capsule())
                        }
                    }

                    Text(headerMetadataLine(for: item))
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
                .layoutPriority(1)
            } else {
                HStack(spacing: 8) {
                    AppLogoView(size: 26)
                    Text("PhotoBatchStamp")
                        .font(.system(size: 14, weight: .semibold))
                }
            }

            Spacer(minLength: 10)

            // Fluid sliding Stamp ↔ Darkroom mode switcher
            FluidSegmentedSwitch(
                options: [
                    (WorkspaceMode.stamp, "Stamp", "photo.artframe"),
                    (WorkspaceMode.darkroom, "Darkroom", "slider.horizontal.below.sun.max")
                ],
                selection: $viewModel.workspaceMode,
                accent: StudioTheme.amberGlow
            )
            .fixedSize(horizontal: true, vertical: false)
            .help("Switch between Stamp layout and focused Darkroom editor (⌘D)")

            // Secondary mode-specific quick switch
            if isDarkroom {
                Toggle(isOn: $viewModel.showStampInDarkroom) {
                    Label("Frame", systemImage: "photo.artframe")
                        .font(.system(size: 11.5, weight: .medium))
                }
                .toggleStyle(.button)
                .controlSize(.small)
                .tint(StudioTheme.amberGlow)
                .fixedSize(horizontal: true, vertical: false)
                .help("Preview border frame & stamp inside Darkroom")
            } else {
                Menu {
                    Button("Polaroid Border") { viewModel.preset.placement = .borderFrame }
                    Button("Blur Mat Frame") { viewModel.preset.placement = .blurMatFrame }
                    Button("35mm Film Strip") { viewModel.preset.placement = .filmStripFrame }
                    Button("Museum Double-Bevel Mat") { viewModel.preset.placement = .museumMatFrame }
                    Divider()
                    Button("Burned-In Optical") { viewModel.preset.placement = .burnedIn }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: placementIcon(for: viewModel.preset.placement))
                            .font(.system(size: 11, weight: .semibold))
                        Text(placementShortName(for: viewModel.preset.placement))
                            .font(.system(size: 11.5, weight: .semibold))
                        Image(systemName: "chevron.down")
                            .font(.system(size: 8.5, weight: .bold))
                            .opacity(0.75)
                    }
                    .foregroundStyle(Color.black.opacity(0.92))
                    .padding(.horizontal, 11)
                    .padding(.vertical, 5.5)
                    .background(
                        LinearGradient(
                            colors: [StudioTheme.cyanPulse, StudioTheme.cyanPulse.opacity(0.84)],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        in: Capsule()
                    )
                    .shadow(color: StudioTheme.cyanPulse.opacity(0.32), radius: 5, x: 0, y: 2)
                }
                .menuStyle(.borderlessButton)
                .fixedSize(horizontal: true, vertical: false)
                .help("Choose frame or burned-in stamp style")
            }

            // Beginner Tool Guide toggle
            Button {
                withAnimation(StudioTheme.quickSpring) {
                    viewModel.showToolHints.toggle()
                }
            } label: {
                Image(systemName: viewModel.showToolHints ? "questionmark.circle.fill" : "questionmark.circle")
                    .font(.system(size: 13.5))
                    .foregroundStyle(viewModel.showToolHints ? StudioTheme.cyanPulse : .secondary)
            }
            .buttonStyle(.plain)
            .help(viewModel.showToolHints ? "Hide inline tool explanations" : "Show plain-English tool explanations")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .background(isDarkroom ? StudioTheme.studioPanelDark : Color(nsColor: .windowBackgroundColor))
    }

    // MARK: - Floating Bottom Glass Action Dock

    private var floatingCanvasDock: some View {
        HStack(spacing: 4) {
            DockActionButton(
                icon: "rectangle.split.2x1",
                label: "Compare",
                isActive: viewModel.isComparingSplit,
                accent: StudioTheme.cyanPulse,
                helpText: "Before / After split slider (\\ or hold Spacebar)"
            ) {
                withAnimation(StudioTheme.quickSpring) {
                    viewModel.isComparingSplit.toggle()
                    if viewModel.isComparingSplit {
                        viewModel.isCropping = false
                        viewModel.isPickingWhiteBalance = false
                    }
                }
            }

            Divider().frame(height: 16).padding(.horizontal, 2)

            DockActionButton(
                icon: "crop",
                label: "Crop",
                isActive: viewModel.selectedPhotoHasCrop,
                accent: StudioTheme.amberGlow,
                helpText: "Interactive manual crop (⌘K)"
            ) {
                viewModel.toggleCropMode()
            }

            DockActionButton(
                icon: "sparkles",
                label: "AI Crop",
                isDisabled: viewModel.isRunningAutoCrop,
                helpText: "Automatically frame subject with Apple Vision AI (⇧⌘A)"
            ) {
                viewModel.runAIAutoCrop()
            }

            if isDarkroom {
                DockActionButton(
                    icon: "eyedropper",
                    label: "WB",
                    isActive: viewModel.isPickingWhiteBalance,
                    accent: StudioTheme.amberGlow,
                    helpText: "Click a neutral spot on the photo to fix color cast (⌥⌘W)"
                ) {
                    viewModel.isPickingWhiteBalance.toggle()
                    if viewModel.isPickingWhiteBalance {
                        viewModel.isComparingSplit = false
                    }
                }

                DockActionButton(
                    icon: "wand.and.stars",
                    label: "Auto",
                    isActive: viewModel.activeTonalAdjustments.autoEnhance,
                    accent: StudioTheme.fujiEmerald,
                    helpText: "One-click automatic tonal enhancement (⌥⌘E)"
                ) {
                    viewModel.toggleAutoEnhance()
                }
            }

            Divider().frame(height: 16).padding(.horizontal, 2)

            // Localized Zoom Controls (Fit / 150% / 200% / 300% / 400%)
            DockActionButton(
                icon: "minus.magnifyingglass",
                label: "",
                isDisabled: viewModel.canvasZoom <= 1.01,
                helpText: "Zoom out (⌘-)"
            ) {
                withAnimation(StudioTheme.quickSpring) {
                    viewModel.zoomOutCanvas()
                }
            }

            DockActionButton(
                icon: viewModel.canvasZoom > 1.01 ? "viewfinder" : "plus.magnifyingglass",
                label: viewModel.canvasZoom > 1.01 ? "\(Int((viewModel.canvasZoom * 100).rounded()))%" : "Zoom",
                isActive: viewModel.canvasZoom > 1.01,
                accent: StudioTheme.amberGlow,
                helpText: "Zoom in to inspect localized clarity, sharpness, grain, and color (⌘+ / double-click photo)"
            ) {
                withAnimation(StudioTheme.quickSpring) {
                    if viewModel.canvasZoom >= 3.9 {
                        viewModel.resetCanvasZoom()
                    } else {
                        viewModel.zoomInCanvas()
                    }
                }
            }

            Divider().frame(height: 16).padding(.horizontal, 2)

            DockActionButton(
                icon: "rotate.left",
                label: "90°",
                helpText: "Rotate photo counter-clockwise (⌘[)"
            ) {
                viewModel.rotateSelectedPhoto(quarterTurnsDelta: -1)
            }

            DockActionButton(
                icon: "rotate.right",
                label: "90°",
                helpText: "Rotate photo clockwise (⌘])"
            ) {
                viewModel.rotateSelectedPhoto(quarterTurnsDelta: 1)
            }

            if viewModel.hasAnyEditsToReset {
                Divider().frame(height: 16).padding(.horizontal, 2)
                DockActionButton(
                    icon: "arrow.counterclockwise",
                    label: "Reset",
                    helpText: "Restore photo to untouched original (⌥⌘R)"
                ) {
                    viewModel.resetSelectedPhotoToOriginal()
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background {
            if isDarkroom {
                Capsule()
                    .fill(StudioTheme.studioCardDark.opacity(0.92))
            } else {
                Capsule()
                    .fill(.ultraThinMaterial)
            }
        }
        .overlay(
            Capsule()
                .stroke(
                    LinearGradient(
                        colors: [
                            isDarkroom ? StudioTheme.amberGlow.opacity(0.32) : Color.white.opacity(0.26),
                            Color.white.opacity(0.06)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 1
                )
        )
        .shadow(color: .black.opacity(isDarkroom ? 0.52 : 0.28), radius: 16, x: 0, y: 6)
    }

    private func headerMetadataLine(for item: PhotoItem) -> String {
        var parts: [String] = [viewModel.selectedExifSummary]
        if let dateText = viewModel.selectedExifDateSummary {
            parts.append(dateText)
        }
        if let size = item.pixelSize {
            parts.append("\(Int(size.width))×\(Int(size.height))")
        }
        return parts.joined(separator: "  •  ")
    }

    private func placementShortName(for placement: StampPlacement) -> String {
        switch placement {
        case .borderFrame: return "Polaroid"
        case .blurMatFrame: return "Blur Mat"
        case .filmStripFrame: return "35mm Strip"
        case .museumMatFrame: return "Museum Mat"
        case .burnedIn: return "Burned-In"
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

    // MARK: - Crop Action Toolbar

    private var cropActionToolbar: some View {
        HStack(spacing: 12) {
            Picker(
                "Aspect",
                selection: Binding(
                    get: { viewModel.cropAspectRatio },
                    set: { viewModel.snapDraftCropToAspectRatio($0) }
                )
            ) {
                ForEach(CropAspectRatio.allCases, id: \.self) { ratio in
                    Text(ratio.displayName).tag(ratio)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(maxWidth: 380)

            Button {
                viewModel.runAIAutoCrop()
            } label: {
                Label("AI Auto-Crop", systemImage: "sparkles")
            }
            .buttonStyle(.bordered)
            .disabled(viewModel.isRunningAutoCrop)

            Spacer()

            Button("Clear Crop") {
                viewModel.draftCropRect = .full
            }
            .disabled(viewModel.draftCropRect.isFullImage)

            Button("Cancel") {
                viewModel.cancelCropMode()
            }

            Button("Apply Crop") {
                viewModel.applyDraftCrop()
            }
            .buttonStyle(.borderedProminent)
            .tint(StudioTheme.amberGlow)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(.bar)
    }

    // MARK: - Guided Futuristic Empty State

    private var emptyDropZone: some View {
        VStack(spacing: 22) {
            ZStack {
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [StudioTheme.amberGlow.opacity(0.20), .clear],
                            center: .center,
                            startRadius: 8,
                            endRadius: 68
                        )
                    )
                    .frame(width: 120, height: 120)

                AppLogoView(size: 76)
            }

            VStack(spacing: 6) {
                Text("Drop Photos or a Folder to Begin")
                    .font(.system(size: 22, weight: .bold))
                Text("Import one photo or an entire shoot—preview film looks, Darkroom tools, and EXIF borders live.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 420)
            }

            // 3-step visual beginner workflow guide
            HStack(spacing: 14) {
                EmptyWorkflowStep(step: "1", icon: "photo.badge.plus", title: "Import", subtitle: "Drop files or folders")
                Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
                EmptyWorkflowStep(step: "2", icon: "slider.horizontal.below.sun.max", title: "Refine", subtitle: "Film looks & Darkroom")
                Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
                EmptyWorkflowStep(step: "3", icon: "square.and.arrow.up", title: "Stamp & Export", subtitle: "Single or batch")
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(Color.primary.opacity(0.08), lineWidth: 1)
            )

            Button {
                viewModel.presentImportPanel()
            } label: {
                Label("Import Photos or Folder…", systemImage: "folder.badge.plus")
                    .font(.system(size: 13.5, weight: .semibold))
                    .padding(.horizontal, 10)
            }
            .buttonStyle(.borderedProminent)
            .tint(StudioTheme.amberGlow)
            .controlSize(.large)
        }
        .padding(32)
    }

    // MARK: - Footer Status & Export Progress

    private var exportFooterBar: some View {
        HStack(spacing: 12) {
            if viewModel.isExporting, let progress = viewModel.exportProgress {
                ProgressView(value: progress.fractionCompleted)
                    .tint(StudioTheme.amberGlow)
                    .frame(maxWidth: 240)
                Text("\(progress.completedCount) / \(progress.totalCount)")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
                if let current = progress.currentURL {
                    Text(current.lastPathComponent)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                Spacer()
                Button("Cancel") {
                    viewModel.cancelExport()
                }
                .controlSize(.small)
            } else {
                if let banner = viewModel.statusBanner {
                    HStack(spacing: 6) {
                        Circle()
                            .fill(StudioTheme.fujiEmerald)
                            .frame(width: 6, height: 6)
                        Text(banner)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer()
                if viewModel.selectedItem != nil && !viewModel.isCropping {
                    Text("Tip: Hold Space to peek Original")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }
                if viewModel.lastExportSummary != nil {
                    Button {
                        viewModel.revealLastExportInFinder()
                    } label: {
                        Label("Reveal in Finder", systemImage: "folder")
                    }
                    .controlSize(.small)
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background {
            if isDarkroom {
                StudioTheme.studioPanelDark
            } else {
                Rectangle().fill(.bar)
            }
        }
    }

    // MARK: - Hold Spacebar for Before/After Original Peek

    private func installSpacebarPeekMonitors() {
        removeSpacebarPeekMonitors()
        keyDownMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if event.keyCode == 53, viewModel.isPickingWhiteBalance {
                viewModel.isPickingWhiteBalance = false
                return nil
            }
            if event.keyCode == 49,
               !(NSApp.keyWindow?.firstResponder is NSTextView),
               viewModel.selectedItem != nil,
               !viewModel.isCropping {
                if !event.isARepeat {
                    viewModel.isPeekingOriginal = true
                }
                return nil
            }
            return event
        }
        keyUpMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyUp) { event in
            if event.keyCode == 49, viewModel.isPeekingOriginal {
                viewModel.isPeekingOriginal = false
                return nil
            }
            return event
        }
    }

    private func removeSpacebarPeekMonitors() {
        if let keyDownMonitor {
            NSEvent.removeMonitor(keyDownMonitor)
            self.keyDownMonitor = nil
        }
        if let keyUpMonitor {
            NSEvent.removeMonitor(keyUpMonitor)
            self.keyUpMonitor = nil
        }
    }
}

private struct EmptyWorkflowStep: View {
    let step: String
    let icon: String
    let title: String
    let subtitle: String

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(StudioTheme.amberGlow)
                .frame(width: 28, height: 28)
                .background(StudioTheme.amberGlow.opacity(0.14), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            VStack(alignment: .leading, spacing: 1) {
                Text("\(step). \(title)")
                    .font(.caption.weight(.semibold))
                Text(subtitle)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

/// Interactive canvas overlay that converts clicks directly onto the fitted photo into
/// normalized top-left `(0...1, 0...1)` coordinates for the White Balance Eyedropper.
private struct WhiteBalancePickerCanvas: View {
    let image: NSImage
    let onSample: (CGPoint) -> Void

    var body: some View {
        GeometryReader { container in
            let imageFrame = fittedFrame(imageSize: image.size, in: container.size)

            ZStack(alignment: .topLeading) {
                Image(nsImage: image)
                    .resizable()
                    .frame(width: imageFrame.width, height: imageFrame.height)
                    .shadow(color: .black.opacity(0.45), radius: 14, x: 0, y: 6)
                    .position(x: imageFrame.midX, y: imageFrame.midY)
                    .onHover { hovering in
                        if hovering {
                            NSCursor.crosshair.push()
                        } else {
                            NSCursor.pop()
                        }
                    }
                    .gesture(
                        DragGesture(minimumDistance: 0)
                            .onEnded { value in
                                guard imageFrame.width > 1, imageFrame.height > 1 else { return }
                                let nx = (value.location.x - imageFrame.minX) / imageFrame.width
                                let ny = (value.location.y - imageFrame.minY) / imageFrame.height
                                guard nx >= 0, nx <= 1, ny >= 0, ny <= 1 else { return }
                                onSample(CGPoint(x: nx, y: ny))
                            }
                    )
            }
        }
    }

    private func fittedFrame(imageSize: CGSize, in containerSize: CGSize) -> CGRect {
        guard imageSize.width > 0, imageSize.height > 0,
              containerSize.width > 0, containerSize.height > 0 else {
            return .zero
        }
        let scale = min(containerSize.width / imageSize.width, containerSize.height / imageSize.height)
        let w = imageSize.width * scale
        let h = imageSize.height * scale
        return CGRect(
            x: (containerSize.width - w) / 2.0,
            y: (containerSize.height - h) / 2.0,
            width: w,
            height: h
        )
    }
}
