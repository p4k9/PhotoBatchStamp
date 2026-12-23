import AppKit
import PhotoBatchCore
import SwiftUI
import UniformTypeIdentifiers

struct PreviewCanvasView: View {
    @Bindable var viewModel: PhotoBatchViewModel
    @State private var isDropTargeted = false
    @State private var keyDownMonitor: Any?
    @State private var keyUpMonitor: Any?

    var body: some View {
        VStack(spacing: 0) {
            previewHeaderBar
            Divider()

            ZStack {
                if viewModel.workspaceMode == .darkroom {
                    Color(red: 0.055, green: 0.06, blue: 0.075)
                } else {
                    Color(nsColor: .underPageBackgroundColor)
                }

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
                    ZStack(alignment: .topLeading) {
                        Image(nsImage: original)
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                            .shadow(color: .black.opacity(0.32), radius: 14, x: 0, y: 6)
                            .padding(28)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)

                        Text("Original (Release Space to return)")
                            .font(.caption.weight(.semibold))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(.ultraThinMaterial, in: Capsule())
                            .padding(16)
                    }
                } else if viewModel.isComparingSplit,
                          let original = viewModel.originalPreviewImage,
                          let edited = viewModel.activePreviewImage {
                    BeforeAfterComparisonView(
                        originalImage: original,
                        editedImage: edited,
                        splitPosition: $viewModel.splitPosition
                    )
                    .padding(24)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if let previewImage = viewModel.activePreviewImage {
                    if viewModel.isPickingWhiteBalance {
                        WhiteBalancePickerCanvas(image: previewImage) { normalizedPoint in
                            viewModel.applyWhiteBalanceEyedropper(atNormalizedTopLeft: normalizedPoint)
                        }
                        .padding(28)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .overlay(alignment: .top) {
                            HStack(spacing: 8) {
                                Image(systemName: "eyedropper")
                                    .foregroundStyle(.orange)
                                Text("Click any neutral gray or white surface to set White Balance")
                                    .font(.caption.weight(.medium))
                                Button("Cancel") {
                                    viewModel.isPickingWhiteBalance = false
                                }
                                .buttonStyle(.link)
                                .controlSize(.small)
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(.ultraThinMaterial, in: Capsule())
                            .padding(.top, 12)
                        }
                    } else {
                        Image(nsImage: previewImage)
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                            .shadow(color: .black.opacity(viewModel.workspaceMode == .darkroom ? 0.55 : 0.32), radius: 16, x: 0, y: 6)
                            .padding(28)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                } else if viewModel.selectedItem != nil {
                    ProgressView("Rendering preview…")
                } else {
                    emptyDropZone
                }

                if (viewModel.isRenderingPreview && viewModel.previewImage != nil) || viewModel.isRunningAutoCrop {
                    VStack {
                        HStack {
                            Spacer()
                            HStack(spacing: 6) {
                                ProgressView()
                                    .controlSize(.small)
                                if viewModel.isRunningAutoCrop {
                                    if let batchProg = viewModel.batchAutoCropProgress {
                                        Text("AI Auto-Crop \(batchProg)…")
                                            .font(.caption)
                                    } else {
                                        Text("AI Auto-Crop…")
                                            .font(.caption)
                                    }
                                }
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(.ultraThinMaterial, in: Capsule())
                        }
                        Spacer()
                    }
                    .padding(14)
                }

                if isDropTargeted {
                    RoundedRectangle(cornerRadius: 12)
                        .fill(Color.accentColor.opacity(0.08))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12)
                                .stroke(Color.accentColor, style: StrokeStyle(lineWidth: 2.5, dash: [8]))
                        )
                        .overlay {
                            Label("Drop photos or folders to add to batch", systemImage: "square.and.arrow.down")
                                .font(.title3.weight(.semibold))
                                .padding(.horizontal, 18)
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
                Divider()
                exportFooterBar
            }
        }
        .onAppear { installSpacebarPeekMonitors() }
        .onDisappear { removeSpacebarPeekMonitors() }
    }

    private var previewHeaderBar: some View {
        HStack(spacing: 10) {
            if viewModel.workspaceMode == .darkroom {
                Button {
                    withAnimation(.easeInOut(duration: 0.16)) {
                        viewModel.showFilmstripInDarkroom.toggle()
                    }
                } label: {
                    Image(systemName: "sidebar.leading")
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .tint(viewModel.showFilmstripInDarkroom ? .orange : nil)
                .help("Toggle photo filmstrip")
            }

            if let item = viewModel.selectedItem {
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.filename)
                        .font(.headline)
                        .lineLimit(1)
                    HStack(spacing: 8) {
                        Text(viewModel.selectedExifSummary)
                            .font(.caption.monospaced())
                            .foregroundStyle(.secondary)
                        if let dateText = viewModel.selectedExifDateSummary {
                            Text("•  \(dateText)")
                                .font(.caption.monospaced())
                                .foregroundStyle(.secondary)
                        }
                        if let size = item.pixelSize {
                            Text("•  \(Int(size.width))×\(Int(size.height))")
                                .font(.caption)
                                .foregroundStyle(.tertiary)
                        }
                    }
                }
            } else {
                Text("PhotoBatchStamp")
                    .font(.headline)
            }

            Spacer(minLength: 8)

            // Workspace Mode Switcher: Stamp vs Darkroom
            Picker("Mode", selection: $viewModel.workspaceMode) {
                Label("Stamp", systemImage: "photo.artframe").tag(WorkspaceMode.stamp)
                Label("Darkroom", systemImage: "slider.horizontal.below.sun.max").tag(WorkspaceMode.darkroom)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .controlSize(.small)
            .frame(width: 170)
            .help("Switch between Stamp Mode and Darkroom Editor (⌘D)")

            if viewModel.workspaceMode == .darkroom {
                Toggle("Frame", isOn: $viewModel.showStampInDarkroom)
                    .toggleStyle(.button)
                    .controlSize(.small)
                    .help("Show or hide Polaroid border & stamp while editing in Darkroom")
            } else {
                Picker("Placement", selection: $viewModel.preset.placement) {
                    Text("Polaroid").tag(StampPlacement.borderFrame)
                    Text("Burned-In").tag(StampPlacement.burnedIn)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .controlSize(.small)
                .frame(width: 144)
            }

            HStack(spacing: 4) {
                Button {
                    viewModel.isComparingSplit.toggle()
                    if viewModel.isComparingSplit {
                        viewModel.isCropping = false
                        viewModel.isPickingWhiteBalance = false
                    }
                } label: {
                    Image(systemName: "rectangle.split.2x1")
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .tint(viewModel.isComparingSplit ? .accentColor : nil)
                .disabled(viewModel.selectedItem == nil)
                .help("Before / After split comparison (\\ or hold Spacebar)")

                Button {
                    viewModel.toggleCropMode()
                } label: {
                    Label(viewModel.isCropping ? "Apply" : "Crop", systemImage: "crop")
                        .labelStyle(.iconOnly)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .tint(viewModel.isCropping || viewModel.selectedPhotoHasCrop ? .accentColor : nil)
                .disabled(viewModel.selectedItem == nil)
                .help(viewModel.isCropping ? "Apply crop (⌘K)" : "Crop photo (⌘K)")

                Button {
                    viewModel.runAIAutoCrop()
                } label: {
                    Image(systemName: "sparkles")
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(viewModel.selectedItem == nil || viewModel.isRunningAutoCrop)
                .help("AI Auto-Crop to best framing (⇧⌘A)")

                Button {
                    viewModel.rotateSelectedPhoto(quarterTurnsDelta: -1)
                } label: {
                    Image(systemName: "rotate.left")
                }
                .controlSize(.small)
                .disabled(viewModel.selectedItem == nil)
                .help("Rotate counter-clockwise (⌘[)")

                Button {
                    viewModel.rotateSelectedPhoto(quarterTurnsDelta: 1)
                } label: {
                    Image(systemName: "rotate.right")
                }
                .controlSize(.small)
                .disabled(viewModel.selectedItem == nil)
                .help("Rotate clockwise (⌘])")

                Button {
                    viewModel.resetSelectedPhotoToOriginal()
                } label: {
                    Image(systemName: "arrow.counterclockwise")
                }
                .controlSize(.small)
                .disabled(viewModel.selectedItem == nil || !viewModel.hasAnyEditsToReset)
                .help("Reset photo to original (⌥⌘R)")
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
    }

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
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(.bar)
    }

    private var emptyDropZone: some View {
        VStack(spacing: 14) {
            Image(systemName: "camera.aperture")
                .font(.system(size: 46))
                .foregroundStyle(.secondary)
            Text("Drop Photos or Folders Here")
                .font(.title2.weight(.semibold))
            Text("Apply Polaroid-style EXIF borders or full-bleed optical burned-in stamps across your entire batch.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 380)

            Button {
                viewModel.presentImportPanel()
            } label: {
                Label("Import Photos…", systemImage: "folder.badge.plus")
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .padding(.top, 4)
        }
        .padding(32)
    }

    private var exportFooterBar: some View {
        HStack(spacing: 12) {
            if viewModel.isExporting, let progress = viewModel.exportProgress {
                ProgressView(value: progress.fractionCompleted)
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
                    Text(banner)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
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
        .background(.bar)
    }

    // MARK: - Hold Spacebar for Before/After Original Peek

    private func installSpacebarPeekMonitors() {
        removeSpacebarPeekMonitors()
        keyDownMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            // Escape cancels White Balance Eyedropper mode
            if event.keyCode == 53, viewModel.isPickingWhiteBalance {
                viewModel.isPickingWhiteBalance = false
                return nil
            }
            // Ignore when user is typing in a TextField / NSTextView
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
