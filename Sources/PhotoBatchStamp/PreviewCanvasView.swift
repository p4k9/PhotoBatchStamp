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
                Color(nsColor: .underPageBackgroundColor)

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
                          let edited = viewModel.previewImage {
                    BeforeAfterComparisonView(
                        originalImage: original,
                        editedImage: edited,
                        splitPosition: $viewModel.splitPosition
                    )
                    .padding(24)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if let previewImage = viewModel.previewImage {
                    Image(nsImage: previewImage)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .shadow(color: .black.opacity(0.32), radius: 14, x: 0, y: 6)
                        .padding(28)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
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

            if viewModel.preset.filmFilter != .none {
                Text(viewModel.preset.filmFilter.displayName)
                    .font(.caption2.weight(.medium))
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(Color.orange.opacity(0.16), in: Capsule())
                    .lineLimit(1)
            }

            if viewModel.preset.placement == .burnedIn,
               let resolved = viewModel.previewResolvedBlendMode {
                let prefix = viewModel.preset.burnedIn.blendMode == .auto ? "Auto → " : "Blend: "
                Text("\(prefix)\(resolved.rawValue.capitalized)")
                    .font(.caption2.weight(.medium))
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(Color.accentColor.opacity(0.14), in: Capsule())
                    .lineLimit(1)
            }

            Picker("Placement", selection: $viewModel.preset.placement) {
                Text("Polaroid").tag(StampPlacement.borderFrame)
                Text("Burned-In").tag(StampPlacement.burnedIn)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .controlSize(.small)
            .frame(width: 148)

            HStack(spacing: 4) {
                Button {
                    viewModel.isComparingSplit.toggle()
                    if viewModel.isComparingSplit {
                        viewModel.isCropping = false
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
