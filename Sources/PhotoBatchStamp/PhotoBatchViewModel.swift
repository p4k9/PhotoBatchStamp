import AppKit
import CoreGraphics
import CoreImage
import Foundation
import ImageIO
import Observation
import PhotoBatchCore
import SwiftUI
import UniformTypeIdentifiers

@MainActor
@Observable
final class PhotoBatchViewModel {
    // MARK: - Core State
    var items: [PhotoItem] = []
    var selectedItemID: UUID? {
        didSet {
            if selectedItemID != oldValue {
                isCropping = false
                uncroppedPreviewImage = nil
                syncDraftCropFromSelected()
                schedulePreviewRender(immediate: true)
            }
        }
    }

    var preset: BatchEditPreset = .polaroidClassic {
        didSet {
            if preset != oldValue {
                schedulePreviewRender(immediate: false)
            }
        }
    }

    var exportOptions: ExportOptions = ExportOptions()

    // MARK: - Preview State
    var previewImage: NSImage?
    var uncroppedPreviewImage: NSImage?
    var previewResolvedBlendMode: OpticalBlendMode?
    var previewOutputDimensions: CGSize?
    var isRenderingPreview: Bool = false

    // MARK: - Cropping State
    var isCropping: Bool = false
    var cropAspectRatio: CropAspectRatio = .original
    var draftCropRect: NormalizedCropRect = .full
    var isRunningAutoCrop: Bool = false

    // MARK: - Export State
    var isExporting: Bool = false
    var exportProgress: BatchExportProgress?
    var lastExportSummary: BatchExportSummary?
    var statusBanner: String?

    // MARK: - Fonts
    let curatedFonts: [String]
    let allSystemFonts: [String]

    // MARK: - Internals
    @ObservationIgnored private let compositor = WatermarkCompositor()
    @ObservationIgnored private let autoCropper = AIAutoCropper()
    @ObservationIgnored private let adjustmentPipeline = ImageAdjustmentPipeline()
    @ObservationIgnored private let exporter = BatchExporter()
    @ObservationIgnored private let exifReader = ExifReader()
    @ObservationIgnored private let formatter = ExifFormatter()
    @ObservationIgnored private var previewTask: Task<Void, Never>?
    @ObservationIgnored private var autoCropTask: Task<Void, Never>?
    @ObservationIgnored private var exportTask: Task<Void, Never>?
    @ObservationIgnored private var cachedPreviewSource: (url: URL, image: CIImage)?

    nonisolated static let supportedExtensions: Set<String> = [
        "jpg", "jpeg", "png", "heic", "heif", "tif", "tiff",
        "webp", "bmp", "gif", "dng", "cr2", "cr3", "nef", "arw", "raf", "orf"
    ]

    init() {
        let preferred = [
            "Menlo-Regular",
            "Menlo-Bold",
            "Noteworthy-Light",
            "Noteworthy-Bold",
            "BradleyHandITCTT-Bold",
            "MarkerFelt-Thin",
            "CourierNewPSMT",
            "AmericanTypewriter",
            "AvenirNext-Regular",
            "AvenirNext-Medium",
            "HelveticaNeue-Light",
            "HelveticaNeue",
            "Futura-Medium",
            "GillSans",
            "Optima-Regular",
            "Georgia",
            "Baskerville",
            "Didot",
            "Palatino-Roman"
        ]
        self.curatedFonts = preferred.filter { NSFont(name: $0, size: 14) != nil }

        let families = NSFontManager.shared.availableFontFamilies.sorted()
        let curatedSet = Set(self.curatedFonts)
        self.allSystemFonts = families.filter { !curatedSet.contains($0) }
    }

    // MARK: - Computed Helpers

    var selectedItem: PhotoItem? {
        guard let selectedItemID else { return nil }
        return items.first { $0.id == selectedItemID }
    }

    var selectedItemIndex: Int? {
        guard let selectedItemID else { return nil }
        return items.firstIndex { $0.id == selectedItemID }
    }

    var selectedExifSummary: String {
        guard let item = selectedItem else { return "No photo selected" }
        let tokens = formatter.items(from: item.exif, preset: preset)
        return tokens.isEmpty ? "No EXIF exposure data" : tokens.joined(separator: "   ")
    }

    func exifBadge(for item: PhotoItem) -> String {
        let tokens = formatter.items(from: item.exif, preset: preset)
        return tokens.isEmpty ? "No EXIF" : tokens.joined(separator: " · ")
    }

    var selectedExifDateSummary: String? {
        guard let item = selectedItem,
              let date = item.perPhotoDateOverride ?? preset.customDateOverride ?? item.exif.captureDate else {
            return nil
        }
        return formatter.formatDate(date, style: preset.dateFormatStyle)
    }

    var selectedPhotoHasDateOverride: Bool {
        if let item = selectedItem, item.perPhotoDateOverride != nil {
            return true
        }
        return preset.customDateOverride != nil
    }

    /// Date presented in the SwiftUI `DatePicker` (converted from UTC EXIF wall-clock date to local calendar).
    var selectedPhotoPickerDate: Date {
        let effectiveUTC = selectedItem?.perPhotoDateOverride
            ?? preset.customDateOverride
            ?? selectedItem?.exif.captureDate
        if let effectiveUTC {
            return Self.localDate(fromUTCDate: effectiveUTC)
        }
        return Date()
    }

    var selectedPhotoHasCrop: Bool {
        guard let item = selectedItem else { return false }
        let effectiveCrop = item.perPhotoCrop ?? preset.crop
        return effectiveCrop.map { !$0.isFullImage } ?? false
    }

    var hasAnyEditsToReset: Bool {
        if !preset.rotation.isIdentity
            || !preset.tonalAdjustments.isIdentity
            || preset.filmFilter != .none
            || preset.customDateOverride != nil {
            return true
        }
        if let crop = preset.crop, !crop.isFullImage {
            return true
        }
        if let item = selectedItem {
            if item.perPhotoQuarterTurns % 4 != 0
                || !item.perPhotoCaption.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                || (item.perPhotoCrop.map { !$0.isFullImage } ?? false)
                || item.perPhotoDateOverride != nil {
                return true
            }
        }
        return false
    }

    func effectivePreset(for item: PhotoItem) -> BatchEditPreset {
        var effective = preset
        if item.perPhotoQuarterTurns != 0 {
            effective.rotation.quarterTurns += item.perPhotoQuarterTurns
        }
        if let photoCrop = item.perPhotoCrop {
            effective.crop = photoCrop.isFullImage ? nil : photoCrop
        }
        if let dateOverride = item.perPhotoDateOverride {
            effective.customDateOverride = dateOverride
        }
        let trimmedOverride = item.perPhotoCaption.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedOverride.isEmpty {
            effective.captionText = trimmedOverride
        }
        return effective
    }

    // MARK: - Cropping & AI Auto-Crop

    func syncDraftCropFromSelected() {
        if let item = selectedItem {
            draftCropRect = item.perPhotoCrop ?? preset.crop ?? .full
        } else {
            draftCropRect = .full
        }
    }

    func toggleCropMode() {
        guard selectedItem != nil else { return }
        if isCropping {
            applyDraftCrop()
        } else {
            syncDraftCropFromSelected()
            isCropping = true
            schedulePreviewRender(immediate: true)
        }
    }

    func applyDraftCrop() {
        guard let idx = selectedItemIndex else {
            isCropping = false
            return
        }
        let cleaned = draftCropRect.clamped()
        items[idx].perPhotoCrop = cleaned.isFullImage ? nil : cleaned
        isCropping = false
        schedulePreviewRender(immediate: true)
    }

    func cancelCropMode() {
        syncDraftCropFromSelected()
        isCropping = false
        schedulePreviewRender(immediate: true)
    }

    func clearSelectedPhotoCrop() {
        guard let idx = selectedItemIndex else { return }
        items[idx].perPhotoCrop = nil
        preset.crop = nil
        draftCropRect = .full
        schedulePreviewRender(immediate: true)
    }

    func snapDraftCropToAspectRatio(_ ratio: CropAspectRatio) {
        cropAspectRatio = ratio
        guard let imageSize = uncroppedPreviewImage?.size ?? selectedItem?.pixelSize,
              let targetRatio = ratio.numericRatio(for: imageSize),
              imageSize.width > 0, imageSize.height > 0 else {
            return
        }

        let current = draftCropRect.clamped()
        let imgW = Double(imageSize.width)
        let imgH = Double(imageSize.height)
        let centerX = (current.x + current.width / 2.0) * imgW
        let centerY = (current.y + current.height / 2.0) * imgH

        var pxW = current.width * imgW
        var pxH = current.height * imgH
        let currentRatio = pxW / max(1, pxH)
        if currentRatio > targetRatio {
            pxW = pxH * targetRatio
        } else {
            pxH = pxW / targetRatio
        }

        let normW = min(1.0, max(0.08, pxW / imgW))
        let normH = min(1.0, max(0.08, pxH / imgH))
        let normX = max(0.0, min(1.0 - normW, centerX / imgW - normW / 2.0))
        let normY = max(0.0, min(1.0 - normH, centerY / imgH - normH / 2.0))
        let snapped = NormalizedCropRect(x: normX, y: normY, width: normW, height: normH).clamped()
        draftCropRect = snapped

        // If the user already has a crop applied outside Crop Mode, update it live so the picker gives immediate feedback.
        if !isCropping, selectedPhotoHasCrop, let idx = selectedItemIndex {
            items[idx].perPhotoCrop = snapped.isFullImage ? nil : snapped
            schedulePreviewRender(immediate: true)
        }
    }

    /// Uses Apple Vision on-device AI saliency & face detection to crop the selected photo to the best framing.
    func runAIAutoCrop() {
        guard let idx = selectedItemIndex else { return }
        let item = items[idx]
        let url = item.url
        let effectiveRotation = RotationDelta(
            quarterTurns: preset.rotation.quarterTurns + item.perPhotoQuarterTurns,
            fineDegrees: preset.rotation.fineDegrees
        )
        let targetAspect = cropAspectRatio
        let cachedCI: CIImage? = (cachedPreviewSource?.url == url) ? cachedPreviewSource?.image : nil
        let cropper = self.autoCropper
        let itemID = item.id

        autoCropTask?.cancel()
        isRunningAutoCrop = true
        statusBanner = "Analyzing composition with Vision AI…"

        autoCropTask = Task {
            let result: AutoCropResult? = await Task.detached(priority: .userInitiated) {
                let sourceCI: CIImage
                if let cachedCI {
                    sourceCI = cachedCI
                } else if let downscaled = Self.loadDownscaledCGImage(for: url, maxPixelSize: 1600) {
                    sourceCI = CIImage(cgImage: downscaled)
                } else if let direct = CIImage(contentsOf: url, options: [.applyOrientationProperty: true]) {
                    sourceCI = direct
                } else {
                    return nil
                }
                guard !Task.isCancelled else { return nil }
                return cropper.suggestCrop(for: sourceCI, rotation: effectiveRotation, aspectRatio: targetAspect)
            }.value

            guard !Task.isCancelled else { return }
            self.isRunningAutoCrop = false

            guard let result,
                  let currentIdx = self.items.firstIndex(where: { $0.id == itemID }) else {
                self.statusBanner = "AI Auto-Crop could not analyze this image."
                return
            }

            self.draftCropRect = result.cropRect
            if !self.isCropping {
                self.items[currentIdx].perPhotoCrop = result.cropRect.isFullImage ? nil : result.cropRect
                self.schedulePreviewRender(immediate: true)
            }

            var detailParts: [String] = []
            if result.detectedFaceCount > 0 {
                detailParts.append("\(result.detectedFaceCount) face\(result.detectedFaceCount == 1 ? "" : "s")")
            }
            if result.salientRegionCount > 0 {
                detailParts.append("\(result.salientRegionCount) subject\(result.salientRegionCount == 1 ? "" : "s")")
            }
            let detail = detailParts.isEmpty ? "balanced framing" : detailParts.joined(separator: ", ")
            self.statusBanner = "AI Auto-Crop applied (\(detail))."
        }
    }

    // MARK: - Per-Photo Overrides & Reset to Original

    func rotateSelectedPhoto(quarterTurnsDelta: Int) {
        guard let idx = selectedItemIndex else { return }
        items[idx].perPhotoQuarterTurns += quarterTurnsDelta
        schedulePreviewRender(immediate: true)
    }

    func setSelectedPhotoCaption(_ caption: String) {
        guard let idx = selectedItemIndex else { return }
        guard items[idx].perPhotoCaption != caption else { return }
        items[idx].perPhotoCaption = caption
        schedulePreviewRender(immediate: false)
    }

    func setSelectedPhotoDateOverride(_ localDate: Date) {
        let utcDate = Self.utcDate(fromLocalDate: localDate)
        if let idx = selectedItemIndex {
            items[idx].perPhotoDateOverride = utcDate
            schedulePreviewRender(immediate: true)
        } else {
            preset.customDateOverride = utcDate
        }
    }

    func clearSelectedPhotoDateOverride() {
        if let idx = selectedItemIndex {
            items[idx].perPhotoDateOverride = nil
        }
        preset.customDateOverride = nil
        schedulePreviewRender(immediate: true)
    }

    func resetSelectedPhotoOverrides() {
        guard let idx = selectedItemIndex else { return }
        items[idx].perPhotoQuarterTurns = 0
        items[idx].perPhotoCaption = ""
        items[idx].perPhotoCrop = nil
        items[idx].perPhotoDateOverride = nil
        draftCropRect = .full
        schedulePreviewRender(immediate: true)
    }

    /// Restores the currently selected photo back to its original uncropped, unrotated, unadjusted state.
    func resetSelectedPhotoToOriginal() {
        isCropping = false
        preset.rotation = .zero
        preset.crop = nil
        preset.tonalAdjustments = .neutral
        preset.filmFilter = .none
        preset.filmFilterIntensity = 1.0
        preset.customDateOverride = nil
        if let idx = selectedItemIndex {
            items[idx].perPhotoQuarterTurns = 0
            items[idx].perPhotoCrop = nil
            items[idx].perPhotoCaption = ""
            items[idx].perPhotoDateOverride = nil
        }
        draftCropRect = .full
        statusBanner = "Restored photo to original."
        schedulePreviewRender(immediate: true)
    }

    // MARK: - Presets & Resets

    /// Applies the visual stamp style of a built-in preset while preserving the user's
    /// current crop, rotation, tonal adjustments, film filter, caption, and EXIF date settings.
    func applyPreset(_ stylePreset: BatchEditPreset) {
        var updated = stylePreset
        updated.rotation = preset.rotation
        updated.crop = preset.crop
        updated.tonalAdjustments = preset.tonalAdjustments
        updated.filmFilter = preset.filmFilter
        updated.filmFilterIntensity = preset.filmFilterIntensity
        updated.captionText = preset.captionText
        updated.showCaptureDate = preset.showCaptureDate
        updated.customDateOverride = preset.customDateOverride
        updated.dateFormatStyle = preset.dateFormatStyle
        preset = updated
    }

    var shouldWarnDarkInkOnLightBlend: Bool {
        guard preset.placement == .burnedIn else { return false }
        let mode = preset.burnedIn.blendMode
        guard mode == .screen || mode == .addition else { return false }
        let color = ColorHexParser.parse(preset.textColorHex, fallback: .charcoal)
        return color.relativeLuminance < 0.25
    }

    func resetTonalAndRotation() {
        preset.rotation = .zero
        preset.crop = nil
        preset.tonalAdjustments = .neutral
        preset.filmFilter = .none
        preset.filmFilterIntensity = 1.0
    }

    // MARK: - Color <-> Hex Bindings

    func color(from hex: String, fallback: RGBAColor) -> Color {
        let rgba = ColorHexParser.parse(hex, fallback: fallback)
        return Color(.sRGB, red: Double(rgba.red), green: Double(rgba.green), blue: Double(rgba.blue), opacity: Double(rgba.alpha))
    }

    func hexString(from color: Color, includeAlpha: Bool = false) -> String {
        let nsColor = NSColor(color).usingColorSpace(.sRGB) ?? NSColor.white
        let r = Int((max(0, min(1, nsColor.redComponent)) * 255).rounded())
        let g = Int((max(0, min(1, nsColor.greenComponent)) * 255).rounded())
        let b = Int((max(0, min(1, nsColor.blueComponent)) * 255).rounded())
        let a = Int((max(0, min(1, nsColor.alphaComponent)) * 255).rounded())
        if includeAlpha && a < 255 {
            return String(format: "#%02X%02X%02X%02X", r, g, b, a)
        }
        return String(format: "#%02X%02X%02X", r, g, b)
    }

    // MARK: - Importing Photos

    func presentImportPanel() {
        let panel = NSOpenPanel()
        panel.title = "Import Photos or Folders"
        panel.message = "Select images or folders to add to the batch queue."
        panel.canChooseFiles = true
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = true
        panel.allowedContentTypes = [.image, .folder]

        guard panel.runModal() == .OK else { return }
        importURLs(panel.urls)
    }

    func importURLs(_ urls: [URL]) {
        let existingPaths = Set(items.map { $0.url.standardizedFileURL.path })
        let reader = exifReader

        Task.detached(priority: .userInitiated) {
            let discovered = Self.collectImageURLs(from: urls)
            let freshURLs = discovered.filter { !existingPaths.contains($0.standardizedFileURL.path) }
            guard !freshURLs.isEmpty else { return }

            var loaded: [PhotoItem] = []
            loaded.reserveCapacity(freshURLs.count)

            for url in freshURLs {
                let exif = reader.read(from: url)
                let (pixelSize, thumbCG) = Self.loadMetadataAndThumbnail(for: url, maxPixelSize: 160)
                let thumbNS = thumbCG.map { NSImage(cgImage: $0, size: NSSize(width: $0.width, height: $0.height)) }
                loaded.append(
                    PhotoItem(
                        url: url,
                        exif: exif,
                        pixelSize: pixelSize,
                        thumbnail: thumbNS
                    )
                )
            }

            await MainActor.run {
                let wasEmpty = self.items.isEmpty
                self.items.append(contentsOf: loaded)
                if wasEmpty || self.selectedItemID == nil {
                    self.selectedItemID = self.items.first?.id
                }
                self.statusBanner = "Imported \(loaded.count) photo\(loaded.count == 1 ? "" : "s")."
            }
        }
    }

    func removeItem(_ item: PhotoItem) {
        guard let idx = items.firstIndex(where: { $0.id == item.id }) else { return }
        items.remove(at: idx)
        if cachedPreviewSource?.url == item.url {
            cachedPreviewSource = nil
        }
        if selectedItemID == item.id {
            if items.isEmpty {
                selectedItemID = nil
                previewImage = nil
                uncroppedPreviewImage = nil
                previewResolvedBlendMode = nil
                previewOutputDimensions = nil
            } else {
                let nextIdx = min(idx, items.count - 1)
                selectedItemID = items[nextIdx].id
            }
        }
    }

    func clearAllItems() {
        items.removeAll()
        selectedItemID = nil
        isCropping = false
        cachedPreviewSource = nil
        previewImage = nil
        uncroppedPreviewImage = nil
        previewResolvedBlendMode = nil
        previewOutputDimensions = nil
        lastExportSummary = nil
        statusBanner = nil
    }

    func selectNextItem() {
        guard let idx = selectedItemIndex, idx + 1 < items.count else { return }
        selectedItemID = items[idx + 1].id
    }

    func selectPreviousItem() {
        guard let idx = selectedItemIndex, idx > 0 else { return }
        selectedItemID = items[idx - 1].id
    }

    // MARK: - Live Preview Rendering

    func schedulePreviewRender(immediate: Bool) {
        previewTask?.cancel()
        guard let item = selectedItem else {
            previewImage = nil
            uncroppedPreviewImage = nil
            previewResolvedBlendMode = nil
            previewOutputDimensions = nil
            isRenderingPreview = false
            return
        }

        let effective = effectivePreset(for: item)
        let url = item.url
        let exif = item.exif
        let cachedCI: CIImage? = (cachedPreviewSource?.url == url) ? cachedPreviewSource?.image : nil
        let compositor = self.compositor
        let pipeline = self.adjustmentPipeline
        let needsUncropped = self.isCropping

        isRenderingPreview = true

        previewTask = Task {
            if !immediate {
                try? await Task.sleep(for: .milliseconds(35))
            }
            guard !Task.isCancelled else { return }

            let rendered: (
                sourceCI: CIImage,
                cgImage: CGImage,
                uncroppedCG: CGImage?,
                resolvedBlend: OpticalBlendMode?,
                canvasSize: CGSize
            )? = await Task.detached(priority: .userInitiated) {
                let sourceCI: CIImage
                if let cachedCI {
                    sourceCI = cachedCI
                } else if let downscaledCG = Self.loadDownscaledCGImage(for: url, maxPixelSize: 1600) {
                    sourceCI = CIImage(cgImage: downscaledCG)
                } else if let direct = CIImage(contentsOf: url, options: [.applyOrientationProperty: true]) {
                    sourceCI = direct
                } else {
                    return nil
                }

                guard !Task.isCancelled else { return nil }
                let compositeResult = compositor.composite(image: sourceCI, metadata: exif, preset: effective)
                guard let cg = try? compositor.renderCGImage(from: compositeResult) else {
                    return nil
                }

                var uncroppedCG: CGImage?
                if needsUncropped {
                    let uncroppedCI = pipeline.apply(
                        to: sourceCI,
                        rotation: effective.rotation,
                        crop: nil,
                        tonalAdjustments: effective.tonalAdjustments,
                        filmFilter: effective.filmFilter,
                        filmFilterIntensity: effective.filmFilterIntensity
                    )
                    uncroppedCG = compositor.renderCIImage(uncroppedCI)
                }

                return (sourceCI, cg, uncroppedCG, compositeResult.resolvedBlendMode, compositeResult.geometry.canvasSize)
            }.value

            guard !Task.isCancelled else { return }
            self.isRenderingPreview = false

            if let rendered {
                self.cachedPreviewSource = (url, rendered.sourceCI)
                self.previewImage = NSImage(
                    cgImage: rendered.cgImage,
                    size: NSSize(width: rendered.cgImage.width, height: rendered.cgImage.height)
                )
                if let uncroppedCG = rendered.uncroppedCG {
                    self.uncroppedPreviewImage = NSImage(
                        cgImage: uncroppedCG,
                        size: NSSize(width: uncroppedCG.width, height: uncroppedCG.height)
                    )
                }
                self.previewResolvedBlendMode = rendered.resolvedBlend
                self.previewOutputDimensions = rendered.canvasSize
            }
        }
    }

    // MARK: - Single-Photo & Batch Export

    func presentExportSinglePhotoPanelAndRun(for targetItem: PhotoItem? = nil) {
        guard !isExporting, let item = targetItem ?? selectedItem else { return }

        let baseName = item.url.deletingPathExtension().lastPathComponent
        let sanitizedSuffix = exportOptions.filenameSuffix
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: ":", with: "-")
        let suggestedFilename = "\(baseName)\(sanitizedSuffix).\(exportOptions.format.fileExtension)"

        let panel = NSSavePanel()
        panel.title = "Export Photo"
        panel.message = "Save stamped copy of \(item.filename)."
        panel.prompt = "Export"
        panel.canCreateDirectories = true
        panel.allowedContentTypes = [exportOptions.format.utType]
        panel.nameFieldStringValue = suggestedFilename

        guard panel.runModal() == .OK, let destinationURL = panel.url else { return }
        exportSinglePhoto(item, to: destinationURL)
    }

    func exportSinglePhoto(_ item: PhotoItem, to destinationURL: URL) {
        exportTask?.cancel()

        let effective = effectivePreset(for: item)
        let options = exportOptions
        let exporter = self.exporter
        let sourceURL = item.url
        let itemID = item.id

        isExporting = true
        lastExportSummary = nil
        exportProgress = BatchExportProgress(completedCount: 0, totalCount: 1, currentURL: sourceURL)
        statusBanner = "Exporting \(item.filename)…"

        exportTask = Task {
            let result: BatchItemResult = await Task.detached(priority: .userInitiated) {
                do {
                    let writtenURL = try exporter.exportSingle(
                        sourceURL: sourceURL,
                        destinationURL: destinationURL,
                        preset: effective,
                        options: options
                    )
                    return BatchItemResult(id: itemID, sourceURL: sourceURL, outputURL: writtenURL, errorDescription: nil)
                } catch {
                    return BatchItemResult(id: itemID, sourceURL: sourceURL, outputURL: nil, errorDescription: error.localizedDescription)
                }
            }.value

            await MainActor.run {
                self.exportProgress = BatchExportProgress(completedCount: 1, totalCount: 1, currentURL: sourceURL)
                self.isExporting = false
                let summary = BatchExportSummary(
                    outputDirectory: destinationURL.deletingLastPathComponent(),
                    results: [result],
                    cancelled: false
                )
                self.lastExportSummary = summary
                if result.succeeded {
                    self.statusBanner = "Exported \(destinationURL.lastPathComponent)."
                } else {
                    self.statusBanner = "Export failed: \(result.errorDescription ?? "Unknown error")"
                }
            }
        }
    }

    func presentExportPanelAndRun() {
        guard !items.isEmpty, !isExporting else { return }

        let panel = NSOpenPanel()
        panel.title = "Choose Export Folder"
        panel.message = "Select a destination folder for \(items.count) stamped photo\(items.count == 1 ? "" : "s")."
        panel.prompt = "Export Here"
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false

        guard panel.runModal() == .OK, let outputDirectory = panel.url else { return }
        startBatchExport(to: outputDirectory)
    }

    func startBatchExport(to outputDirectory: URL) {
        guard !items.isEmpty else { return }
        exportTask?.cancel()

        let batchInputs: [BatchItemInput] = items.map { item in
            BatchItemInput(
                id: item.id,
                sourceURL: item.url,
                presetOverride: effectivePreset(for: item)
            )
        }
        let defaultPreset = preset
        let options = exportOptions
        let exporter = self.exporter

        isExporting = true
        lastExportSummary = nil
        exportProgress = BatchExportProgress(completedCount: 0, totalCount: batchInputs.count, currentURL: batchInputs.first?.sourceURL)
        statusBanner = "Exporting \(batchInputs.count) photo\(batchInputs.count == 1 ? "" : "s")…"

        exportTask = Task {
            let summary = await exporter.exportBatch(
                items: batchInputs,
                outputDirectory: outputDirectory,
                defaultPreset: defaultPreset,
                options: options
            ) { progress in
                Task { @MainActor in
                    self.exportProgress = progress
                }
            }

            await MainActor.run {
                self.isExporting = false
                self.lastExportSummary = summary
                if summary.cancelled {
                    self.statusBanner = "Export cancelled (\(summary.succeededCount) completed)."
                } else if summary.failedCount == 0 {
                    self.statusBanner = "Exported \(summary.succeededCount) photo\(summary.succeededCount == 1 ? "" : "s") to \(outputDirectory.lastPathComponent)."
                } else {
                    self.statusBanner = "Exported \(summary.succeededCount) photo(s), \(summary.failedCount) failed."
                }
            }
        }
    }

    func cancelExport() {
        exportTask?.cancel()
    }

    func revealLastExportInFinder() {
        guard let summary = lastExportSummary else { return }
        let urls = summary.outputURLs
        if !urls.isEmpty {
            NSWorkspace.shared.activateFileViewerSelecting(urls)
        } else {
            NSWorkspace.shared.open(summary.outputDirectory)
        }
    }

    // MARK: - Non-Isolated ImageIO Helpers

    nonisolated private static func collectImageURLs(from inputURLs: [URL]) -> [URL] {
        var collected: [URL] = []
        let fm = FileManager.default

        for url in inputURLs {
            var isDir: ObjCBool = false
            guard fm.fileExists(atPath: url.path, isDirectory: &isDir) else { continue }
            if isDir.boolValue {
                if let enumerator = fm.enumerator(
                    at: url,
                    includingPropertiesForKeys: [.isRegularFileKey],
                    options: [.skipsHiddenFiles]
                ) {
                    for case let fileURL as URL in enumerator {
                        if supportedExtensions.contains(fileURL.pathExtension.lowercased()) {
                            collected.append(fileURL)
                        }
                    }
                }
            } else if supportedExtensions.contains(url.pathExtension.lowercased()) {
                collected.append(url)
            }
        }

        return collected.sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
    }

    nonisolated private static func loadMetadataAndThumbnail(
        for url: URL,
        maxPixelSize: Int
    ) -> (CGSize?, CGImage?) {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else {
            return (nil, nil)
        }
        var pixelSize: CGSize?
        if let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
           let w = props[kCGImagePropertyPixelWidth] as? CGFloat,
           let h = props[kCGImagePropertyPixelHeight] as? CGFloat {
            let orientation = (props[kCGImagePropertyOrientation] as? Int) ?? 1
            if orientation >= 5 && orientation <= 8 {
                pixelSize = CGSize(width: h, height: w)
            } else {
                pixelSize = CGSize(width: w, height: h)
            }
        }

        let thumb = loadDownscaledCGImage(from: source, maxPixelSize: maxPixelSize)
        return (pixelSize, thumb)
    }

    nonisolated private static func loadDownscaledCGImage(for url: URL, maxPixelSize: Int) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else {
            return nil
        }
        return loadDownscaledCGImage(from: source, maxPixelSize: maxPixelSize)
    }

    nonisolated private static func localDate(fromUTCDate utcDate: Date) -> Date {
        var utcCal = Calendar(identifier: .gregorian)
        utcCal.timeZone = TimeZone(secondsFromGMT: 0)!
        let comps = utcCal.dateComponents([.year, .month, .day], from: utcDate)

        var localCal = Calendar(identifier: .gregorian)
        localCal.timeZone = TimeZone.current
        var localComps = DateComponents()
        localComps.year = comps.year
        localComps.month = comps.month
        localComps.day = comps.day
        localComps.hour = 12
        return localCal.date(from: localComps) ?? utcDate
    }

    nonisolated private static func utcDate(fromLocalDate localDate: Date) -> Date {
        var localCal = Calendar(identifier: .gregorian)
        localCal.timeZone = TimeZone.current
        let comps = localCal.dateComponents([.year, .month, .day], from: localDate)

        var utcCal = Calendar(identifier: .gregorian)
        utcCal.timeZone = TimeZone(secondsFromGMT: 0)!
        var utcComps = DateComponents()
        utcComps.year = comps.year
        utcComps.month = comps.month
        utcComps.day = comps.day
        utcComps.hour = 12
        return utcCal.date(from: utcComps) ?? localDate
    }

    nonisolated private static func loadDownscaledCGImage(from source: CGImageSource, maxPixelSize: Int) -> CGImage? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }
}
