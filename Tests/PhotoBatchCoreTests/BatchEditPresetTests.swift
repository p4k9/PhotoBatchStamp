import XCTest
@testable import PhotoBatchCore

final class BatchEditPresetTests: XCTestCase {
    func testCodableRoundTripPreservesAllProperties() throws {
        let original = BatchEditPreset(
            rotation: RotationDelta(quarterTurns: 1, fineDegrees: -2.5, flipHorizontal: true, flipVertical: false),
            crop: NormalizedCropRect(x: 0.1, y: 0.15, width: 0.7, height: 0.65),
            tonalAdjustments: TonalAdjustments(
                exposureEV: 0.45,
                brightness: 0.05,
                contrast: 1.15,
                saturation: 0.9,
                vibrance: 0.25,
                temperatureDelta: 350,
                tintDelta: -12,
                highlights: 0.85,
                shadows: 0.2,
                whites: 0.08,
                blacks: -0.05,
                clarity: 0.4,
                sharpness: 0.3,
                halation: 0.25,
                vignette: 0.2,
                splitToneHighlightHex: "#FFE0AA",
                splitToneHighlightStrength: 0.35,
                splitToneShadowHex: "#2F5E6D",
                splitToneShadowStrength: 0.3,
                autoEnhance: true
            ),
            filmFilter: .fujiClassicChrome,
            filmFilterIntensity: 0.75,
            filmGrainAmount: 0.45,
            fontName: "Menlo-Bold",
            fontSizeRatio: 0.04,
            exifItemSpacing: 1.8,
            lowercaseISO: false,
            showShutterUnit: true,
            showCameraModel: true,
            showFocalLength: true,
            showLensModel: true,
            textColorHex: "#F0E6D2CC",
            showDataStamp: false,
            stampAlignment: .right,
            captionText: "Saigon Morning",
            showCaptureDate: true,
            customDateOverride: ExifReader.parseExifDateString("2026:12:22 12:00:00"),
            dateFormatStyle: .slashMDY,
            placement: .blurMatFrame,
            borderFrame: BorderFrameOptions(
                sideBorderRatio: 0.03,
                topBorderRatio: 0.03,
                bottomBorderRatio: 0.14,
                borderColorHex: "#FAF8F5",
                anchorVerticalBias: 0.05
            ),
            blurMatFrame: BlurMatFrameOptions(
                showOuterMat: false,
                squareCanvas: false,
                outerMarginRatio: 0.08,
                blurBorderRatio: 0.072,
                blurRadiusRatio: 0.022,
                keylineWidthRatio: 0.006,
                outerBorderColorHex: "#FFFFFF",
                keylineColorHex: "#E6E3DC"
            ),
            burnedIn: BurnedInOptions(
                blendMode: .addition,
                opacity: 0.82,
                bottomInsetRatio: 0.05,
                glowRadiusRatio: 0.008,
                glowOpacity: 0.4,
                autoLuminanceThreshold: 0.6
            )
        )

        let data = try JSONEncoder().encode(original)
        let decoded = try JSONDecoder().decode(BatchEditPreset.self, from: data)
        XCTAssertEqual(decoded, original)
    }

    func testRotationDeltaNormalization() {
        XCTAssertEqual(RotationDelta(quarterTurns: 0).normalizedQuarterTurns, 0)
        XCTAssertEqual(RotationDelta(quarterTurns: 4).normalizedQuarterTurns, 0)
        XCTAssertEqual(RotationDelta(quarterTurns: -1).normalizedQuarterTurns, 3)
        XCTAssertEqual(RotationDelta(quarterTurns: -5).normalizedQuarterTurns, 3)
        XCTAssertEqual(RotationDelta(quarterTurns: 6).normalizedQuarterTurns, 2)

        XCTAssertTrue(RotationDelta(quarterTurns: 4, fineDegrees: 0).isIdentity)
        XCTAssertFalse(RotationDelta(quarterTurns: 0, fineDegrees: 1.2).isIdentity)

        let turned = RotationDelta.zero.rotatedClockwise().rotatedClockwise()
        XCTAssertEqual(turned.normalizedQuarterTurns, 2)
        XCTAssertEqual(turned.rotatedCounterClockwise().normalizedQuarterTurns, 1)
    }

    func testTonalAdjustmentsIdentity() {
        XCTAssertTrue(TonalAdjustments.neutral.isIdentity)
        XCTAssertFalse(TonalAdjustments(exposureEV: 0.1).isIdentity)
        XCTAssertFalse(TonalAdjustments(contrast: 1.05).isIdentity)
        XCTAssertFalse(TonalAdjustments(saturation: 0.95).isIdentity)
        XCTAssertFalse(TonalAdjustments(temperatureDelta: -200).isIdentity)
        XCTAssertFalse(TonalAdjustments(highlights: 0.8).isIdentity)
        XCTAssertFalse(TonalAdjustments(shadows: 0.1).isIdentity)
    }

    func testColorHexParserValidAndFallback() {
        let six = ColorHexParser.parse("#FF8000")
        XCTAssertNotNil(six)
        XCTAssertEqual(Double(six!.red), 1.0, accuracy: 0.01)
        XCTAssertEqual(Double(six!.green), 128.0 / 255.0, accuracy: 0.01)
        XCTAssertEqual(Double(six!.blue), 0.0, accuracy: 0.01)
        XCTAssertEqual(Double(six!.alpha), 1.0, accuracy: 0.01)

        let eight = ColorHexParser.parse("00FF0080")
        XCTAssertNotNil(eight)
        XCTAssertEqual(Double(eight!.green), 1.0, accuracy: 0.01)
        XCTAssertEqual(Double(eight!.alpha), 128.0 / 255.0, accuracy: 0.01)

        let three = ColorHexParser.parse("#0F0")
        XCTAssertNotNil(three)
        XCTAssertEqual(Double(three!.green), 1.0, accuracy: 0.01)

        XCTAssertNil(ColorHexParser.parse("not-a-color"))
        XCTAssertEqual(ColorHexParser.parse("invalid", fallback: .charcoal), .charcoal)
    }

    func testBuiltInPresetsHaveExpectedModesAndMenloDefaultFont() {
        XCTAssertEqual(BatchEditPreset().fontName, "Menlo-Regular")
        XCTAssertEqual(BatchEditPreset().textColorHex, "#000000")
        XCTAssertFalse(BatchEditPreset().lowercaseISO)

        XCTAssertEqual(BatchEditPreset.polaroidClassic.fontName, "Menlo-Regular")
        XCTAssertEqual(BatchEditPreset.polaroidClassic.textColorHex, "#000000")
        XCTAssertFalse(BatchEditPreset.polaroidClassic.lowercaseISO)
        XCTAssertEqual(BatchEditPreset.polaroidClassic.filmFilter, .none)

        XCTAssertEqual(BatchEditPreset.burnedInOptical.fontName, "Menlo-Regular")
        XCTAssertFalse(BatchEditPreset.burnedInOptical.lowercaseISO)
        XCTAssertEqual(BatchEditPreset.burnedInOptical.filmFilter, .none)

        XCTAssertEqual(BatchEditPreset.polaroidClassic.placement, .borderFrame)
        XCTAssertFalse(BatchEditPreset.polaroidClassic.showShutterUnit)
        XCTAssertFalse(BatchEditPreset.polaroidClassic.showCaptureDate)
        XCTAssertGreaterThan(
            BatchEditPreset.polaroidClassic.borderFrame.bottomBorderRatio,
            BatchEditPreset.polaroidClassic.borderFrame.sideBorderRatio
        )

        XCTAssertEqual(BatchEditPreset.burnedInOptical.placement, .burnedIn)
        XCTAssertEqual(BatchEditPreset.burnedInOptical.burnedIn.blendMode, .auto)
        XCTAssertGreaterThan(BatchEditPreset.burnedInOptical.burnedIn.glowOpacity, 0)

        XCTAssertTrue(BatchEditPreset().showDataStamp)
        XCTAssertEqual(BatchEditPreset().stampAlignment, .center)
        XCTAssertEqual(BatchEditPreset.galleryBlurMat.placement, .blurMatFrame)
        XCTAssertFalse(BatchEditPreset.galleryBlurMat.showDataStamp)
        XCTAssertTrue(BatchEditPreset.galleryBlurMat.blurMatFrame.showOuterMat)
        XCTAssertFalse(BatchEditPreset.galleryBlurMat.blurMatFrame.squareCanvas)
    }

    func testNormalizedCropRectClampingAndCoordinateConversion() {
        XCTAssertTrue(NormalizedCropRect.full.isFullImage)
        let crop = NormalizedCropRect(x: 0.1, y: 0.2, width: 0.5, height: 0.5)
        XCTAssertFalse(crop.isFullImage)

        // Top-left (0.1, 0.2, 0.5, 0.5) on 600x400 -> bottom-left y = (1 - 0.7) * 400 = 120
        let px = crop.pixelRectBottomLeft(for: CGSize(width: 600, height: 400))
        XCTAssertEqual(px, CGRect(x: 60, y: 120, width: 300, height: 200))

        // Round-trip from bottom-left normalized rect
        let roundTripped = NormalizedCropRect.fromBottomLeftNormalized(CGRect(x: 0.1, y: 0.3, width: 0.5, height: 0.5))
        XCTAssertEqual(roundTripped.x, 0.1, accuracy: 0.0001)
        XCTAssertEqual(roundTripped.y, 0.2, accuracy: 0.0001)
        XCTAssertEqual(roundTripped.width, 0.5, accuracy: 0.0001)
        XCTAssertEqual(roundTripped.height, 0.5, accuracy: 0.0001)

        // Clamping out-of-bounds coordinates
        let clamped = NormalizedCropRect(x: -0.5, y: 0.9, width: 2.0, height: 0.5).clamped()
        XCTAssertEqual(clamped.x, 0.0, accuracy: 0.0001)
        XCTAssertEqual(clamped.width, 1.0, accuracy: 0.0001)
        XCTAssertEqual(clamped.y, 0.5, accuracy: 0.0001)
        XCTAssertEqual(clamped.height, 0.5, accuracy: 0.0001)
    }

    func testPresetStoreSaveLoadExportImportAndDelete() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("PresetStoreTests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let storeDir = tempDir.appendingPathComponent("store", isDirectory: true)
        let exportDir = tempDir.appendingPathComponent("exports", isDirectory: true)
        let store = PresetStore(directoryURL: storeDir)
        XCTAssertTrue(store.loadAll().isEmpty)

        var custom = BatchEditPreset.polaroidClassic
        custom.filmFilter = .kodakGold200
        custom.showCameraModel = true
        custom.showFocalLength = true

        let saved = SavedPreset(name: "Street Gold 200", preset: custom)
        try store.save(saved)

        let loaded = store.loadAll()
        XCTAssertEqual(loaded.count, 1)
        XCTAssertEqual(loaded.first?.name, "Street Gold 200")
        XCTAssertEqual(loaded.first?.preset, custom)

        // Export and re-import as a fresh preset
        let sharedURL = exportDir.appendingPathComponent("shared_export.json")
        try store.exportPreset(saved, to: sharedURL)
        let imported = try store.importPreset(from: sharedURL)
        XCTAssertEqual(imported.name, "Street Gold 200")
        XCTAssertEqual(imported.preset, custom)
        XCTAssertNotEqual(imported.id, saved.id)
        XCTAssertEqual(store.loadAll().count, 2)

        // Delete original
        try store.delete(id: saved.id)
        XCTAssertEqual(store.loadAll().count, 1)
    }

    func testBackwardsCompatibleDecodingForV1TonalAndRotationJSON() throws {
        let legacyRotationJSON = Data(#"{"quarterTurns":1,"fineDegrees":2.0}"#.utf8)
        let decodedRotation = try JSONDecoder().decode(RotationDelta.self, from: legacyRotationJSON)
        XCTAssertEqual(decodedRotation.quarterTurns, 1)
        XCTAssertFalse(decodedRotation.flipHorizontal)
        XCTAssertFalse(decodedRotation.flipVertical)

        let legacyTonalJSON = Data(#"{"exposureEV":0.5,"brightness":0,"contrast":1.1,"saturation":1.0,"temperatureDelta":0,"highlights":1.0,"shadows":0}"#.utf8)
        let decodedTonal = try JSONDecoder().decode(TonalAdjustments.self, from: legacyTonalJSON)
        XCTAssertEqual(decodedTonal.exposureEV, 0.5, accuracy: 1e-6)
        XCTAssertEqual(decodedTonal.clarity, 0.0, accuracy: 1e-6)
        XCTAssertEqual(decodedTonal.sharpness, 0.0, accuracy: 1e-6)
        XCTAssertFalse(decodedTonal.autoEnhance)

        // Legacy preset JSON missing showDataStamp, stampAlignment, and blurMatFrame decodes safely
        let legacyPresetJSON = Data(#"{"fontName":"Menlo-Regular","placement":"borderFrame"}"#.utf8)
        let decodedPreset = try JSONDecoder().decode(BatchEditPreset.self, from: legacyPresetJSON)
        XCTAssertTrue(decodedPreset.showDataStamp)
        XCTAssertEqual(decodedPreset.stampAlignment, .center)
        XCTAssertTrue(decodedPreset.blurMatFrame.showOuterMat)
        XCTAssertFalse(decodedPreset.blurMatFrame.squareCanvas)
    }
}
