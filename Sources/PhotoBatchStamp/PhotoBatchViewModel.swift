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
    var workspaceMode: WorkspaceMode = .stamp {
        didSet {
            if workspaceMode != oldValue {
                isPickingWhiteBalance = false
                if workspaceMode == .darkroom {
                    schedulePreviewRender(immediate: true)
                }
            }
        }
    }
    var showStampInDarkroom: Bool = false
    var showFilmstripInDarkroom: Bool = false
    var isPickingWhiteBalance: Bool = false
    /// Toggles concise plain-English helper hints under tools so new users understand each control effortlessly.
    var showToolHints: Bool = true
    /// Controls whether Darkroom controls edit the batch preset or only the currently selected photo.
    var darkroomEditScope: DarkroomEditScope = .batch

    /// Smooth canvas zoom (`1.0` = fit to window, up to `4.0` = 400% localized inspection).
    var canvasZoom: CGFloat = 1.0
    var canvasPanOffset: CGSize = .zero

    var items: [PhotoItem] = []
    var filmstripFilter: FilmstripFilter = .all
    var selectedItemID: UUID? {
        didSet {
            if selectedItemID != oldValue {
                isCropping = false
                isPickingWhiteBalance = false
                canvasZoom = 1.0
                canvasPanOffset = .zero
                uncroppedPreviewImage = nil
                originalPreviewImage = nil
                darkroomPhotoImage = nil
                // Automatically show per-photo scope if switching onto a photo that has custom darkroom overrides
                if let item = selectedItem, item.perPhotoDarkroom != nil {
                    darkroomEditScope = .singlePhoto
                } else if darkroomEditScope == .singlePhoto && selectedItem?.perPhotoDarkroom == nil {
                    darkroomEditScope = .batch
                }
                syncDraftCropFromSelected()
                schedulePreviewRender(immediate: true)
            }
        }
    }

    var preset: BatchEditPreset = .polaroidClassic {
        didSet {
            if preset != oldValue {
                if !isApplyingHistory {
                    recordPresetUndoCheckpoint(previousPreset: oldValue)
                }
                schedulePreviewRender(immediate: false)
            }
        }
    }

    var exportOptions: ExportOptions = ExportOptions()
    var contactSheetOptions: ContactSheetOptions = ContactSheetOptions()
    var exportPickedOnly: Bool = false

    // MARK: - Preview & Comparison State
    var previewImage: NSImage?
    var darkroomPhotoImage: NSImage?
    var originalPreviewImage: NSImage?
    var uncroppedPreviewImage: NSImage?
    var previewHistogram: ImageHistogram = .empty
    var previewResolvedBlendMode: OpticalBlendMode?
    var previewOutputDimensions: CGSize?
    var isRenderingPreview: Bool = false
    var isComparingSplit: Bool = false
    var splitPosition: Double = 0.5
    var isPeekingOriginal: Bool = false

    // MARK: - Cropping State
    var isCropping: Bool = false
    var cropAspectRatio: CropAspectRatio = .original
    var draftCropRect: NormalizedCropRect = .full
    var isRunningAutoCrop: Bool = false
    var batchAutoCropProgress: String?

    // MARK: - Saved Presets & Copy/Paste State
    var savedPresets: [SavedPreset] = []
    var copiedEdits: CopiedEdits?

    // MARK: - Undo / Redo State
    var canUndo: Bool { !undoStack.isEmpty }
    var canRedo: Bool { !redoStack.isEmpty }
    private var undoStack: [EditSnapshot] = []
    private var redoStack: [EditSnapshot] = []
    @ObservationIgnored private var isApplyingHistory: Bool = false
    @ObservationIgnored private var lastCoalescedPresetChangeTime: Date = .distantPast
    private let maxUndoSteps = 50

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
    @ObservationIgnored private let histogramCalculator = HistogramCalculator()
    @ObservationIgnored private let autoCropper = AIAutoCropper()
    @ObservationIgnored private let adjustmentPipeline = ImageAdjustmentPipeline()
    @ObservationIgnored private let exporter = BatchExporter()
    @ObservationIgnored private let contactSheetExporter = ContactSheetExporter()
    @ObservationIgnored private let presetStore = PresetStore()
    @ObservationIgnored private let exifReader = ExifReader()
    @ObservationIgnored private let formatter = ExifFormatter()
    @ObservationIgnored private var previewTask: Task<Void, Never>?
    @ObservationIgnored private var autoCropTask: Task<Void, Never>?
    @ObservationIgnored private var exportTask: Task<Void, Never>?
    @ObservationIgnored private var cachedPreviewSource: (url: URL, maxPixelSize: Int, image: CIImage)?

    struct CopiedEdits: Equatable {
        let preset: BatchEditPreset
        let perPhoto: PerPhotoEdits
    }

    private struct EditSnapshot: Equatable {
        let preset: BatchEditPreset
        let perPhotoMap: [UUID: PerPhotoEdits]
    }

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
        self.savedPresets = presetStore.loadAll()
    }

    // MARK: - Computed Helpers & Filtering

    var filteredItems: [PhotoItem] {
        switch filmstripFilter {
        case .all:
            return items
        case .picked:
            return items.filter(\.isPicked)
        case .rated:
            return items.filter { $0.rating > 0 }
        }
    }

    var pickedCount: Int {
        items.filter(\.isPicked).count
    }

    var ratedCount: Int {
        items.filter { $0.rating > 0 }.count
    }

    var itemsToExport: [PhotoItem] {
        if exportPickedOnly && pickedCount > 0 {
            return items.filter(\.isPicked)
        }
        return items
    }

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

    var selectedPhotoPickerDate: Date {
        let effectiveUTC = selectedItem?.perPhotoDateOverride
            ?? preset.customDateOverride
            ?? selectedItem?.exif.captureDate
        if let effectiveUTC {
            return Self.localDate(fromUTCDate: effectiveUTC)
        }
        return Date()
    }

    var effectiveGrainAmount: Double {
        if let explicit = activeFilmGrainAmount {
            return explicit
        }
        return FilmFilterProcessor.defaultGrainAmount(for: activeFilmFilter) * activeFilmFilterIntensity
    }

    // MARK: - Scoped Darkroom Accessors (All Photos vs This Photo Only)

    var selectedPhotoHasDarkroomOverride: Bool {
        selectedItem?.perPhotoDarkroom != nil
    }

    var activeTonalAdjustments: TonalAdjustments {
        get {
            if let override = selectedItem?.perPhotoDarkroom {
                return override.tonalAdjustments
            }
            return preset.tonalAdjustments
        }
        set {
            updateScopedDarkroom { target in
                target.tonalAdjustments = newValue
            }
        }
    }

    var activeFilmFilter: FilmStyleFilter {
        get {
            if let override = selectedItem?.perPhotoDarkroom {
                return override.filmFilter
            }
            return preset.filmFilter
        }
        set {
            updateScopedDarkroom(immediate: true) { target in
                target.filmFilter = newValue
            }
        }
    }

    var activeFilmFilterIntensity: Double {
        get {
            if let override = selectedItem?.perPhotoDarkroom {
                return override.filmFilterIntensity
            }
            return preset.filmFilterIntensity
        }
        set {
            updateScopedDarkroom { target in
                target.filmFilterIntensity = newValue
            }
        }
    }

    var activeFilmGrainAmount: Double? {
        get {
            if let override = selectedItem?.perPhotoDarkroom {
                return override.filmGrainAmount
            }
            return preset.filmGrainAmount
        }
        set {
            updateScopedDarkroom { target in
                target.filmGrainAmount = newValue
            }
        }
    }

    var activeAnalogOverlays: AnalogOverlayOptions {
        get {
            if let override = selectedItem?.perPhotoDarkroom {
                return override.analogOverlays
            }
            return preset.analogOverlays
        }
        set {
            updateScopedDarkroom { target in
                target.analogOverlays = newValue
            }
        }
    }

    var activeQuartzDate: QuartzDateOptions {
        get {
            if let override = selectedItem?.perPhotoDarkroom {
                return override.quartzDate
            }
            return preset.quartzDate
        }
        set {
            updateScopedDarkroom(immediate: true) { target in
                target.quartzDate = newValue
            }
        }
    }

    private func updateScopedDarkroom(immediate: Bool = false, _ mutate: (inout PerPhotoDarkroomOverride) -> Void) {
        if darkroomEditScope == .singlePhoto, let idx = selectedItemIndex {
            let now = Date()
            if !isApplyingHistory && now.timeIntervalSince(lastCoalescedPresetChangeTime) > 0.45 {
                pushUndoCheckpoint()
            }
            lastCoalescedPresetChangeTime = now
            var current = items[idx].perPhotoDarkroom ?? PerPhotoDarkroomOverride(copying: preset)
            mutate(&current)
            items[idx].perPhotoDarkroom = current
            schedulePreviewRender(immediate: immediate)
        } else {
            // Batch scope updates the shared preset (and syncs selected photo override if one was active)
            var current = PerPhotoDarkroomOverride(copying: preset)
            mutate(&current)
            preset.tonalAdjustments = current.tonalAdjustments
            preset.filmFilter = current.filmFilter
            preset.filmFilterIntensity = current.filmFilterIntensity
            preset.filmGrainAmount = current.filmGrainAmount
            preset.analogOverlays = current.analogOverlays
            preset.quartzDate = current.quartzDate
            if let idx = selectedItemIndex, items[idx].perPhotoDarkroom != nil {
                items[idx].perPhotoDarkroom = nil
            }
        }
    }

    func clearSelectedPhotoDarkroomOverride() {
        guard let idx = selectedItemIndex, items[idx].perPhotoDarkroom != nil else { return }
        pushUndoCheckpoint()
        items[idx].perPhotoDarkroom = nil
        darkroomEditScope = .batch
        statusBanner = "Cleared per-photo darkroom override — now using batch look."
        schedulePreviewRender(immediate: true)
    }

    func syncSelectedDarkroomOverrideToBatch() {
        guard let idx = selectedItemIndex, let override = items[idx].perPhotoDarkroom else { return }
        pushUndoCheckpoint()
        isApplyingHistory = true
        preset.tonalAdjustments = override.tonalAdjustments
        preset.filmFilter = override.filmFilter
        preset.filmFilterIntensity = override.filmFilterIntensity
        preset.filmGrainAmount = override.filmGrainAmount
        preset.analogOverlays = override.analogOverlays
        preset.quartzDate = override.quartzDate
        items[idx].perPhotoDarkroom = nil
        isApplyingHistory = false
        darkroomEditScope = .batch
        statusBanner = "Synced this photo's darkroom look to all photos in batch."
        schedulePreviewRender(immediate: true)
    }

    // MARK: - Darkroom Zoom & Pan Controls

    func setCanvasZoom(_ zoom: CGFloat) {
        let clamped = max(1.0, min(4.0, zoom))
        let crossedHiResThreshold = (canvasZoom <= 1.25 && clamped > 1.25)
        canvasZoom = clamped
        if clamped <= 1.01 {
            canvasZoom = 1.0
            canvasPanOffset = .zero
        }
        if crossedHiResThreshold {
            schedulePreviewRender(immediate: true)
        }
    }

    func zoomInCanvas() {
        let steps: [CGFloat] = [1.0, 1.5, 2.0, 3.0, 4.0]
        if let next = steps.first(where: { $0 > canvasZoom + 0.05 }) {
            setCanvasZoom(next)
        } else {
            setCanvasZoom(4.0)
        }
    }

    func zoomOutCanvas() {
        let steps: [CGFloat] = [1.0, 1.5, 2.0, 3.0, 4.0]
        if let prev = steps.last(where: { $0 < canvasZoom - 0.05 }) {
            setCanvasZoom(prev)
        } else {
            setCanvasZoom(1.0)
        }
    }

    func resetCanvasZoom() {
        canvasZoom = 1.0
        canvasPanOffset = .zero
    }

    // MARK: - 1-Click Instant Camera Aspect Locks

    func applyInstantFrameFormat(_ format: InstantFrameFormat) {
        pushUndoCheckpoint()
        isCropping = false
        isApplyingHistory = true
        preset.placement = .borderFrame
        preset.borderFrame = format.borderOptions

        if let idx = selectedItemIndex {
            let item = items[idx]
            let rawSize = item.pixelSize ?? previewOutputDimensions ?? CGSize(width: 3, height: 2)
            let turns = (preset.rotation.normalizedQuarterTurns + item.perPhotoQuarterTurns) % 4
            let orientedSize = (abs(turns) % 2 == 1)
                ? CGSize(width: rawSize.height, height: rawSize.width)
                : rawSize
            items[idx].perPhotoCrop = format.centeredNormalizedCrop(for: orientedSize)
            syncDraftCropFromSelected()
        }
        isApplyingHistory = false
        schedulePreviewRender(immediate: true)
        statusBanner = "Applied \(format.displayName) — \(format.subtitle)."
    }

    var activePreviewImage: NSImage? {
        if workspaceMode == .darkroom && !showStampInDarkroom {
            return darkroomPhotoImage ?? previewImage
        }
        return previewImage
    }

    var activeDarkroomEditCount: Int {
        var count = 0
        let t = activeTonalAdjustments
        if activeFilmFilter != .none { count += 1 }
        if activeFilmGrainAmount != nil { count += 1 }
        if t.autoEnhance { count += 1 }
        if abs(t.exposureEV) > 1e-4 { count += 1 }
        if abs(t.brightness) > 1e-4 { count += 1 }
        if abs(t.contrast - 1.0) > 1e-4 { count += 1 }
        if abs(t.saturation - 1.0) > 1e-4 { count += 1 }
        if abs(t.vibrance) > 1e-4 { count += 1 }
        if abs(t.temperatureDelta) > 1e-4 || abs(t.tintDelta) > 1e-4 { count += 1 }
        if abs(t.highlights - 1.0) > 1e-4 || abs(t.shadows) > 1e-4 { count += 1 }
        if abs(t.whites) > 1e-4 || abs(t.blacks) > 1e-4 { count += 1 }
        if abs(t.clarity) > 1e-4 { count += 1 }
        if t.sharpness > 1e-4 { count += 1 }
        if t.halation > 1e-4 { count += 1 }
        if t.vignette > 1e-4 { count += 1 }
        if t.splitToneHighlightStrength > 1e-4 || t.splitToneShadowStrength > 1e-4 { count += 1 }
        if !t.toneCurves.isIdentity { count += 1 }
        if !t.hslMixer.isIdentity { count += 1 }
        if !activeAnalogOverlays.isIdentity { count += 1 }
        if activeQuartzDate.enabled { count += 1 }
        if !preset.rotation.isIdentity { count += 1 }
        if selectedPhotoHasCrop { count += 1 }
        return count
    }

    /// Applies a beginner-friendly 1-click starting look (fully undoable via ⌘Z).
    func applyQuickRefineLook(_ look: QuickRefineLook) {
        pushUndoCheckpoint()
        isApplyingHistory = true
        var tonal = TonalAdjustments.neutral
        var chosenFilter: FilmStyleFilter = .none
        var chosenIntensity: Double = 1.0

        switch look {
        case .balancedAuto:
            tonal.autoEnhance = true
            tonal.clarity = 0.18
            tonal.sharpness = 0.15

        case .warmAnalog:
            tonal.vibrance = 0.12
            tonal.vignette = 0.22
            chosenFilter = .kodakGold200
            chosenIntensity = 0.88

        case .crispStreet:
            tonal.clarity = 0.36
            tonal.sharpness = 0.28
            tonal.blacks = -0.04
            tonal.vignette = 0.18
            chosenFilter = .fujiClassicChrome
            chosenIntensity = 0.92

        case .moodyBW:
            tonal.clarity = 0.42
            tonal.sharpness = 0.30
            tonal.blacks = -0.06
            tonal.vignette = 0.28
            chosenFilter = .fujiAcros
            chosenIntensity = 1.0

        case .nightGlow:
            tonal.shadows = 0.18
            tonal.clarity = 0.20
            tonal.halation = 0.42
            tonal.vignette = 0.25
            chosenFilter = .cinestill800T
            chosenIntensity = 0.90
        }

        if darkroomEditScope == .singlePhoto, let idx = selectedItemIndex {
            var override = items[idx].perPhotoDarkroom ?? PerPhotoDarkroomOverride(copying: preset)
            override.tonalAdjustments = tonal
            override.filmFilter = chosenFilter
            override.filmFilterIntensity = chosenIntensity
            override.filmGrainAmount = nil
            items[idx].perPhotoDarkroom = override
        } else {
            preset.tonalAdjustments = tonal
            preset.filmFilter = chosenFilter
            preset.filmFilterIntensity = chosenIntensity
            preset.filmGrainAmount = nil
        }

        isApplyingHistory = false
        schedulePreviewRender(immediate: true)
        statusBanner = "Applied \(look.title) — \(look.explanation)."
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
            || preset.filmGrainAmount != nil
            || !preset.analogOverlays.isIdentity
            || preset.quartzDate.enabled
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
                || item.perPhotoDateOverride != nil
                || item.perPhotoDarkroom != nil {
                return true
            }
        }
        return false
    }

    var shouldWarnDarkInkOnLightBlend: Bool {
        guard preset.showDataStamp, preset.placement == .burnedIn else { return false }
        let mode = preset.burnedIn.blendMode
        guard mode == .screen || mode == .addition else { return false }
        let color = ColorHexParser.parse(preset.textColorHex, fallback: .charcoal)
        return color.relativeLuminance < 0.25
    }

    func effectivePreset(for item: PhotoItem) -> BatchEditPreset {
        var effective = preset
        if let darkroom = item.perPhotoDarkroom {
            effective.tonalAdjustments = darkroom.tonalAdjustments
            effective.filmFilter = darkroom.filmFilter
            effective.filmFilterIntensity = darkroom.filmFilterIntensity
            effective.filmGrainAmount = darkroom.filmGrainAmount
            effective.analogOverlays = darkroom.analogOverlays
            effective.quartzDate = darkroom.quartzDate
        }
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
        if let itemIdx = items.firstIndex(where: { $0.id == item.id }) {
            if effective.placement == .filmStripFrame {
                effective.filmStripFrame.frameNumber = max(1, effective.filmStripFrame.frameNumber + itemIdx)
            }
            if !effective.analogOverlays.isIdentity {
                effective.analogOverlays.seed = effective.analogOverlays.seed &+ (itemIdx * 17)
            }
        }
        return effective
    }

    // MARK: - Undo / Redo Engine

    private func currentSnapshot(using overridePreset: BatchEditPreset? = nil) -> EditSnapshot {
        var map: [UUID: PerPhotoEdits] = [:]
        map.reserveCapacity(items.count)
        for item in items {
            map[item.id] = item.perPhotoEdits
        }
        return EditSnapshot(preset: overridePreset ?? preset, perPhotoMap: map)
    }

    private func pushUndoCheckpoint(using overridePreset: BatchEditPreset? = nil) {
        guard !isApplyingHistory else { return }
        let snapshot = currentSnapshot(using: overridePreset)
        if undoStack.last != snapshot {
            undoStack.append(snapshot)
            if undoStack.count > maxUndoSteps {
                undoStack.removeFirst(undoStack.count - maxUndoSteps)
            }
        }
        redoStack.removeAll()
    }

    private func recordPresetUndoCheckpoint(previousPreset: BatchEditPreset) {
        let now = Date()
        if now.timeIntervalSince(lastCoalescedPresetChangeTime) > 0.45 {
            pushUndoCheckpoint(using: previousPreset)
        }
        lastCoalescedPresetChangeTime = now
    }

    func undo() {
        guard let previous = undoStack.popLast() else { return }
        let current = currentSnapshot()
        redoStack.append(current)
        applySnapshot(previous)
        statusBanner = "Undid last edit."
    }

    func redo() {
        guard let next = redoStack.popLast() else { return }
        let current = currentSnapshot()
        undoStack.append(current)
        applySnapshot(next)
        statusBanner = "Redid edit."
    }

    private func applySnapshot(_ snapshot: EditSnapshot) {
        isApplyingHistory = true
        preset = snapshot.preset
        for idx in items.indices {
            if let savedEdits = snapshot.perPhotoMap[items[idx].id] {
                items[idx].perPhotoEdits = savedEdits
            }
        }
        isApplyingHistory = false
        syncDraftCropFromSelected()
        schedulePreviewRender(immediate: true)
    }

    // MARK: - Copy / Paste Edits

    func copyEditsFromSelected() {
        guard let item = selectedItem else { return }
        copiedEdits = CopiedEdits(preset: preset, perPhoto: item.perPhotoEdits)
        statusBanner = "Copied edits from \(item.filename)."
    }

    func pasteEditsToSelected() {
        guard let copied = copiedEdits, let idx = selectedItemIndex else { return }
        pushUndoCheckpoint()
        isApplyingHistory = true
        preset = copied.preset
        items[idx].perPhotoEdits = copied.perPhoto
        isApplyingHistory = false
        syncDraftCropFromSelected()
        schedulePreviewRender(immediate: true)
        statusBanner = "Pasted edits onto \(items[idx].filename)."
    }

    func pasteEditsToAllPhotos() {
        guard let copied = copiedEdits, !items.isEmpty else { return }
        pushUndoCheckpoint()
        isApplyingHistory = true
        preset = copied.preset
        for idx in items.indices {
            items[idx].perPhotoEdits = copied.perPhoto
        }
        isApplyingHistory = false
        syncDraftCropFromSelected()
        schedulePreviewRender(immediate: true)
        statusBanner = "Pasted edits to all \(items.count) photos."
    }

    // MARK: - Pick Flags & Star Ratings

    func togglePick(for itemID: UUID? = nil) {
        let targetID = itemID ?? selectedItemID
        guard let targetID, let idx = items.firstIndex(where: { $0.id == targetID }) else { return }
        items[idx].isPicked.toggle()
        if pickedCount == 0 {
            exportPickedOnly = false
        }
    }

    func setRating(_ rating: Int, for itemID: UUID? = nil) {
        let targetID = itemID ?? selectedItemID
        guard let targetID, let idx = items.firstIndex(where: { $0.id == targetID }) else { return }
        let clamped = max(0, min(5, rating))
        items[idx].rating = (items[idx].rating == clamped && clamped > 0) ? 0 : clamped
    }

    // MARK: - Saved Custom Presets

    func saveCurrentPreset(named rawName: String) {
        let trimmed = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let saved = SavedPreset(name: trimmed, preset: preset)
        do {
            try presetStore.save(saved)
            savedPresets = presetStore.loadAll()
            statusBanner = "Saved preset \"\(trimmed)\"."
        } catch {
            statusBanner = "Failed to save preset: \(error.localizedDescription)"
        }
    }

    func applySavedPreset(_ saved: SavedPreset) {
        pushUndoCheckpoint()
        isApplyingHistory = true
        preset = saved.preset
        isApplyingHistory = false
        syncDraftCropFromSelected()
        schedulePreviewRender(immediate: true)
        statusBanner = "Applied preset \"\(saved.name)\"."
    }

    func deleteSavedPreset(_ saved: SavedPreset) {
        do {
            try presetStore.delete(id: saved.id)
            savedPresets = presetStore.loadAll()
            statusBanner = "Deleted preset \"\(saved.name)\"."
        } catch {
            statusBanner = "Failed to delete preset: \(error.localizedDescription)"
        }
    }

    func exportSavedPreset(_ saved: SavedPreset) {
        let panel = NSSavePanel()
        panel.title = "Export Preset JSON"
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = "\(saved.name).json"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try presetStore.exportPreset(saved, to: url)
            statusBanner = "Exported preset to \(url.lastPathComponent)."
        } catch {
            statusBanner = "Export failed: \(error.localizedDescription)"
        }
    }

    func importPresetFromPanel() {
        let panel = NSOpenPanel()
        panel.title = "Import Preset JSON"
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let imported = try presetStore.importPreset(from: url)
            savedPresets = presetStore.loadAll()
            applySavedPreset(imported)
            statusBanner = "Imported preset \"\(imported.name)\"."
        } catch {
            statusBanner = "Import failed: \(error.localizedDescription)"
        }
    }

    // MARK: - Cropping & AI Auto-Crop (Single + Batch)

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
            isComparingSplit = false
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
        pushUndoCheckpoint()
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
        pushUndoCheckpoint()
        items[idx].perPhotoCrop = nil
        isApplyingHistory = true
        preset.crop = nil
        isApplyingHistory = false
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

        if !isCropping, selectedPhotoHasCrop, let idx = selectedItemIndex {
            pushUndoCheckpoint()
            items[idx].perPhotoCrop = snapped.isFullImage ? nil : snapped
            schedulePreviewRender(immediate: true)
        }
    }

    /// Runs Vision AI Auto-Crop on the currently selected photo.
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
        batchAutoCropProgress = nil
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
                self.pushUndoCheckpoint()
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

    /// Runs Vision AI Auto-Crop across all photos in the batch queue.
    func runAIAutoCropAll() {
        guard !items.isEmpty, !isRunningAutoCrop else { return }
        pushUndoCheckpoint()
        autoCropTask?.cancel()

        let targets: [(id: UUID, url: URL, rotation: RotationDelta)] = items.map { item in
            (
                item.id,
                item.url,
                RotationDelta(
                    quarterTurns: preset.rotation.quarterTurns + item.perPhotoQuarterTurns,
                    fineDegrees: preset.rotation.fineDegrees
                )
            )
        }
        let targetAspect = cropAspectRatio
        let cropper = self.autoCropper
        let total = targets.count

        isRunningAutoCrop = true
        batchAutoCropProgress = "0 / \(total)"
        statusBanner = "AI Auto-Cropping \(total) photos…"

        autoCropTask = Task {
            var completed = 0
            for target in targets {
                guard !Task.isCancelled else { break }
                let result: AutoCropResult? = await Task.detached(priority: .userInitiated) {
                    guard let cg = Self.loadDownscaledCGImage(for: target.url, maxPixelSize: 1200) else {
                        return nil
                    }
                    return cropper.suggestCrop(for: CIImage(cgImage: cg), rotation: target.rotation, aspectRatio: targetAspect)
                }.value

                guard !Task.isCancelled else { break }
                completed += 1
                self.batchAutoCropProgress = "\(completed) / \(total)"
                if let result, let idx = self.items.firstIndex(where: { $0.id == target.id }) {
                    self.items[idx].perPhotoCrop = result.cropRect.isFullImage ? nil : result.cropRect
                }
            }

            self.isRunningAutoCrop = false
            self.batchAutoCropProgress = nil
            self.syncDraftCropFromSelected()
            self.schedulePreviewRender(immediate: true)
            self.statusBanner = "AI Auto-Crop completed for \(completed) photo\(completed == 1 ? "" : "s")."
        }
    }

    // MARK: - Darkroom Tools (Flip, Auto Enhance, White Balance Eyedropper)

    func toggleFlipHorizontal() {
        pushUndoCheckpoint()
        isApplyingHistory = true
        preset.rotation.flipHorizontal.toggle()
        isApplyingHistory = false
        schedulePreviewRender(immediate: true)
    }

    func toggleFlipVertical() {
        pushUndoCheckpoint()
        isApplyingHistory = true
        preset.rotation.flipVertical.toggle()
        isApplyingHistory = false
        schedulePreviewRender(immediate: true)
    }

    func toggleAutoEnhance() {
        pushUndoCheckpoint()
        isApplyingHistory = true
        let next = !activeTonalAdjustments.autoEnhance
        updateScopedDarkroom(immediate: true) { $0.tonalAdjustments.autoEnhance = next }
        isApplyingHistory = false
        statusBanner = next
            ? "Auto Enhance enabled."
            : "Auto Enhance disabled."
    }

    /// Samples a 5×5 neighborhood at normalized top-left `(nx, ny)` on the neutral ungraded photo
    /// and updates White Balance Warmth + Tint to neutralize that pixel.
    func applyWhiteBalanceEyedropper(atNormalizedTopLeft point: CGPoint) {
        guard let sourceImage = originalPreviewImage,
              let cgImage = sourceImage.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            isPickingWhiteBalance = false
            return
        }

        let sampled = Self.sampleAverageColor(in: cgImage, normalizedTopLeft: point, patchRadius: 2)
        let deltas = ImageAdjustmentPipeline.whiteBalanceDelta(forSampledColor: sampled)

        pushUndoCheckpoint()
        isApplyingHistory = true
        updateScopedDarkroom(immediate: true) {
            $0.tonalAdjustments.temperatureDelta = deltas.temperatureDelta
            $0.tonalAdjustments.tintDelta = deltas.tintDelta
        }
        isApplyingHistory = false
        isPickingWhiteBalance = false
        statusBanner = String(
            format: "White balance neutralized (%+.0fK, Tint %+.0f).",
            deltas.temperatureDelta,
            deltas.tintDelta
        )
    }

    // MARK: - Per-Photo Overrides & Reset to Original

    func rotateSelectedPhoto(quarterTurnsDelta: Int) {
        guard let idx = selectedItemIndex else { return }
        pushUndoCheckpoint()
        items[idx].perPhotoQuarterTurns += quarterTurnsDelta
        schedulePreviewRender(immediate: true)
    }

    func setSelectedPhotoCaption(_ caption: String) {
        guard let idx = selectedItemIndex else { return }
        guard items[idx].perPhotoCaption != caption else { return }
        let now = Date()
        if now.timeIntervalSince(lastCoalescedPresetChangeTime) > 0.6 {
            pushUndoCheckpoint()
        }
        lastCoalescedPresetChangeTime = now
        items[idx].perPhotoCaption = caption
        schedulePreviewRender(immediate: false)
    }

    func setSelectedPhotoDateOverride(_ localDate: Date) {
        pushUndoCheckpoint()
        let utcDate = Self.utcDate(fromLocalDate: localDate)
        if let idx = selectedItemIndex {
            items[idx].perPhotoDateOverride = utcDate
            schedulePreviewRender(immediate: true)
        } else {
            isApplyingHistory = true
            preset.customDateOverride = utcDate
            isApplyingHistory = false
            schedulePreviewRender(immediate: true)
        }
    }

    func clearSelectedPhotoDateOverride() {
        pushUndoCheckpoint()
        if let idx = selectedItemIndex {
            items[idx].perPhotoDateOverride = nil
        }
        isApplyingHistory = true
        preset.customDateOverride = nil
        isApplyingHistory = false
        schedulePreviewRender(immediate: true)
    }

    func resetSelectedPhotoToOriginal() {
        pushUndoCheckpoint()
        isCropping = false
        resetCanvasZoom()
        isApplyingHistory = true
        if darkroomEditScope == .singlePhoto, let idx = selectedItemIndex {
            items[idx].perPhotoDarkroom = PerPhotoDarkroomOverride()
            items[idx].perPhotoQuarterTurns = 0
            items[idx].perPhotoCrop = nil
            items[idx].perPhotoCaption = ""
            items[idx].perPhotoDateOverride = nil
            isApplyingHistory = false
            draftCropRect = .full
            statusBanner = "Restored this photo to untouched original."
            schedulePreviewRender(immediate: true)
            return
        }
        preset.rotation = .zero
        preset.crop = nil
        preset.tonalAdjustments = .neutral
        preset.filmFilter = .none
        preset.filmFilterIntensity = 1.0
        preset.filmGrainAmount = nil
        preset.analogOverlays = .none
        preset.quartzDate = .disabled
        preset.customDateOverride = nil
        if let idx = selectedItemIndex {
            items[idx].perPhotoQuarterTurns = 0
            items[idx].perPhotoCrop = nil
            items[idx].perPhotoCaption = ""
            items[idx].perPhotoDateOverride = nil
            items[idx].perPhotoDarkroom = nil
        }
        isApplyingHistory = false
        draftCropRect = .full
        statusBanner = "Restored photo to original."
        schedulePreviewRender(immediate: true)
    }

    // MARK: - Style Presets

    func applyPreset(_ stylePreset: BatchEditPreset) {
        pushUndoCheckpoint()
        var updated = stylePreset
        updated.rotation = preset.rotation
        updated.crop = preset.crop
        updated.tonalAdjustments = preset.tonalAdjustments
        updated.filmFilter = preset.filmFilter
        updated.filmFilterIntensity = preset.filmFilterIntensity
        updated.filmGrainAmount = preset.filmGrainAmount
        updated.analogOverlays = preset.analogOverlays
        updated.quartzDate = preset.quartzDate
        updated.captionText = preset.captionText
        updated.showCaptureDate = preset.showCaptureDate
        updated.customDateOverride = preset.customDateOverride
        updated.dateFormatStyle = preset.dateFormatStyle
        updated.showCameraModel = preset.showCameraModel
        updated.showFocalLength = preset.showFocalLength
        updated.showLensModel = preset.showLensModel
        isApplyingHistory = true
        preset = updated
        isApplyingHistory = false
        schedulePreviewRender(immediate: true)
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

    // MARK: - Importing & Navigation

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

            let importedItems = loaded
            await MainActor.run {
                let wasEmpty = self.items.isEmpty
                self.items.append(contentsOf: importedItems)
                if wasEmpty || self.selectedItemID == nil {
                    self.selectedItemID = self.items.first?.id
                }
                self.statusBanner = "Imported \(importedItems.count) photo\(importedItems.count == 1 ? "" : "s")."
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
                originalPreviewImage = nil
                uncroppedPreviewImage = nil
                previewHistogram = .empty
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
        isComparingSplit = false
        cachedPreviewSource = nil
        previewImage = nil
        originalPreviewImage = nil
        uncroppedPreviewImage = nil
        previewHistogram = .empty
        previewResolvedBlendMode = nil
        previewOutputDimensions = nil
        lastExportSummary = nil
        statusBanner = nil
        undoStack.removeAll()
        redoStack.removeAll()
    }

    func selectNextItem() {
        let list = filteredItems
        guard let currentID = selectedItemID,
              let idx = list.firstIndex(where: { $0.id == currentID }),
              idx + 1 < list.count else { return }
        selectedItemID = list[idx + 1].id
    }

    func selectPreviousItem() {
        let list = filteredItems
        guard let currentID = selectedItemID,
              let idx = list.firstIndex(where: { $0.id == currentID }),
              idx > 0 else { return }
        selectedItemID = list[idx - 1].id
    }

    // MARK: - Live Preview & Histogram Rendering

    func schedulePreviewRender(immediate: Bool) {
        previewTask?.cancel()
        guard let item = selectedItem else {
            previewImage = nil
            originalPreviewImage = nil
            uncroppedPreviewImage = nil
            previewHistogram = .empty
            previewResolvedBlendMode = nil
            previewOutputDimensions = nil
            isRenderingPreview = false
            return
        }

        let effective = effectivePreset(for: item)
        let url = item.url
        let exif = item.exif
        let targetMaxPixelSize = canvasZoom > 1.25 ? 2600 : 1600
        let cachedCI: CIImage? = (cachedPreviewSource?.url == url && (cachedPreviewSource?.maxPixelSize ?? 0) >= targetMaxPixelSize)
            ? cachedPreviewSource?.image
            : nil
        let compositor = self.compositor
        let histogramCalc = self.histogramCalculator
        let pipeline = self.adjustmentPipeline
        let needsUncropped = self.isCropping
        let needsOriginal = self.originalPreviewImage == nil || cachedCI == nil

        isRenderingPreview = true

        previewTask = Task {
            if !immediate {
                try? await Task.sleep(for: .milliseconds(35))
            }
            guard !Task.isCancelled else { return }

            let rendered: (
                sourceCI: CIImage,
                maxPixelSize: Int,
                cgImage: CGImage,
                darkroomCG: CGImage?,
                originalCG: CGImage?,
                uncroppedCG: CGImage?,
                histogram: ImageHistogram,
                resolvedBlend: OpticalBlendMode?,
                canvasSize: CGSize
            )? = await Task.detached(priority: .userInitiated) {
                let sourceCI: CIImage
                if let cachedCI {
                    sourceCI = cachedCI
                } else if let downscaledCG = Self.loadDownscaledCGImage(for: url, maxPixelSize: targetMaxPixelSize) {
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

                let originalCG: CGImage? = needsOriginal ? compositor.renderCIImage(sourceCI) : nil
                let effectiveDate = effective.customDateOverride ?? exif.captureDate

                // Compute adjusted photo once for both live RGB histogram and border-free Darkroom preview.
                let adjustedForDarkroom = pipeline.apply(
                    to: sourceCI,
                    rotation: effective.rotation,
                    crop: effective.crop,
                    tonalAdjustments: effective.tonalAdjustments,
                    filmFilter: effective.filmFilter,
                    filmFilterIntensity: effective.filmFilterIntensity,
                    filmGrainAmount: effective.filmGrainAmount,
                    analogOverlays: effective.analogOverlays,
                    quartzDate: effective.quartzDate,
                    captureDate: effectiveDate
                )
                let histogram = histogramCalc.compute(for: adjustedForDarkroom, binCount: 64)
                let darkroomCG = compositor.renderCIImage(adjustedForDarkroom)

                var uncroppedCG: CGImage?
                if needsUncropped {
                    let uncroppedCI = pipeline.apply(
                        to: sourceCI,
                        rotation: effective.rotation,
                        crop: nil,
                        tonalAdjustments: effective.tonalAdjustments,
                        filmFilter: effective.filmFilter,
                        filmFilterIntensity: effective.filmFilterIntensity,
                        filmGrainAmount: effective.filmGrainAmount,
                        analogOverlays: effective.analogOverlays,
                        quartzDate: effective.quartzDate,
                        captureDate: effectiveDate
                    )
                    uncroppedCG = compositor.renderCIImage(uncroppedCI)
                }

                return (sourceCI, targetMaxPixelSize, cg, darkroomCG, originalCG, uncroppedCG, histogram, compositeResult.resolvedBlendMode, compositeResult.geometry.canvasSize)
            }.value

            guard !Task.isCancelled else { return }
            self.isRenderingPreview = false

            if let rendered {
                self.cachedPreviewSource = (url, rendered.maxPixelSize, rendered.sourceCI)
                self.previewImage = NSImage(
                    cgImage: rendered.cgImage,
                    size: NSSize(width: rendered.cgImage.width, height: rendered.cgImage.height)
                )
                if let darkroomCG = rendered.darkroomCG {
                    self.darkroomPhotoImage = NSImage(
                        cgImage: darkroomCG,
                        size: NSSize(width: darkroomCG.width, height: darkroomCG.height)
                    )
                }
                if let originalCG = rendered.originalCG {
                    self.originalPreviewImage = NSImage(
                        cgImage: originalCG,
                        size: NSSize(width: originalCG.width, height: originalCG.height)
                    )
                }
                if let uncroppedCG = rendered.uncroppedCG {
                    self.uncroppedPreviewImage = NSImage(
                        cgImage: uncroppedCG,
                        size: NSSize(width: uncroppedCG.width, height: uncroppedCG.height)
                    )
                }
                self.previewHistogram = rendered.histogram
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
        let targets = itemsToExport
        guard !targets.isEmpty, !isExporting else { return }

        let panel = NSOpenPanel()
        panel.title = "Choose Export Folder"
        panel.message = "Select a destination folder for \(targets.count) stamped photo\(targets.count == 1 ? "" : "s")."
        panel.prompt = "Export Here"
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false

        guard panel.runModal() == .OK, let outputDirectory = panel.url else { return }
        startBatchExport(items: targets, to: outputDirectory)
    }

    func startBatchExport(items targetItems: [PhotoItem]? = nil, to outputDirectory: URL) {
        let targets = targetItems ?? itemsToExport
        guard !targets.isEmpty else { return }
        exportTask?.cancel()

        let batchInputs: [BatchItemInput] = targets.map { item in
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

    func presentExportContactSheetPanelAndRun() {
        let targets = itemsToExport
        guard !targets.isEmpty, !isExporting else { return }

        let panel = NSOpenPanel()
        panel.title = "Export Contact Sheet"
        panel.message = "Choose a destination folder for your darkroom contact sheet (\(targets.count) photo\(targets.count == 1 ? "" : "s"))."
        panel.prompt = "Export Sheet"
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false

        guard panel.runModal() == .OK, let outputDirectory = panel.url else { return }

        let inputs: [ContactSheetInput] = targets.map { item in
            ContactSheetInput(
                sourceURL: item.url,
                metadata: item.exif,
                preset: effectivePreset(for: item)
            )
        }
        let options = contactSheetOptions
        let sheetExporter = self.contactSheetExporter

        isExporting = true
        lastExportSummary = nil
        exportProgress = BatchExportProgress(completedCount: 0, totalCount: 1, currentURL: targets.first?.url)
        statusBanner = "Rendering contact sheet (\(options.gridLayout.displayName))…"

        exportTask = Task {
            let outcome: Result<[URL], Error> = await Task.detached(priority: .userInitiated) {
                do {
                    let urls = try sheetExporter.exportContactSheets(
                        inputs: inputs,
                        options: options,
                        destinationDirectory: outputDirectory
                    )
                    return .success(urls)
                } catch {
                    return .failure(error)
                }
            }.value

            await MainActor.run {
                self.isExporting = false
                switch outcome {
                case .success(let urls):
                    let results = urls.map {
                        BatchItemResult(id: UUID(), sourceURL: $0, outputURL: $0, errorDescription: nil)
                    }
                    self.lastExportSummary = BatchExportSummary(
                        outputDirectory: outputDirectory,
                        results: results,
                        cancelled: false
                    )
                    self.statusBanner = "Exported \(urls.count) contact sheet\(urls.count == 1 ? "" : "s") to \(outputDirectory.lastPathComponent)."
                case .failure(let error):
                    self.statusBanner = "Contact sheet export failed: \(error.localizedDescription)"
                }
            }
        }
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

    // MARK: - Non-Isolated Helpers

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

    nonisolated private static func sampleAverageColor(
        in cgImage: CGImage,
        normalizedTopLeft point: CGPoint,
        patchRadius: Int
    ) -> RGBAColor {
        let width = cgImage.width
        let height = cgImage.height
        guard width > 0, height > 0 else { return .white }

        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: &bytes,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return .white
        }
        ctx.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))

        let cx = max(0, min(width - 1, Int((Double(point.x) * Double(width)).rounded())))
        let cy = max(0, min(height - 1, Int((Double(point.y) * Double(height)).rounded())))

        var rSum = 0.0
        var gSum = 0.0
        var bSum = 0.0
        var count = 0

        for y in max(0, cy - patchRadius)...min(height - 1, cy + patchRadius) {
            for x in max(0, cx - patchRadius)...min(width - 1, cx + patchRadius) {
                let idx = (y * width + x) * 4
                rSum += Double(bytes[idx]) / 255.0
                gSum += Double(bytes[idx + 1]) / 255.0
                bSum += Double(bytes[idx + 2]) / 255.0
                count += 1
            }
        }

        guard count > 0 else { return .white }
        return RGBAColor(
            red: CGFloat(rSum / Double(count)),
            green: CGFloat(gSum / Double(count)),
            blue: CGFloat(bSum / Double(count)),
            alpha: 1.0
        )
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
