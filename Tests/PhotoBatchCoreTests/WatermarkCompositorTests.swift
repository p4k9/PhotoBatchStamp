import CoreGraphics
import CoreImage
import XCTest
@testable import PhotoBatchCore

final class WatermarkCompositorTests: XCTestCase {
    private let compositor = WatermarkCompositor()
    private let sampleExif = ExifMetadata(iso: 3200, aperture: 9.0, shutterSpeed: 1.0 / 400.0)

    func testPolaroidBorderFrameDimensionsAndChinPlacement() throws {
        let source = TestImageFactory.makeSolidImage(width: 600, height: 400, red: 0.2, green: 0.35, blue: 0.5)
        let preset = BatchEditPreset.polaroidClassic

        let compositeResult = compositor.composite(
            image: CIImage(cgImage: source),
            metadata: sampleExif,
            preset: preset
        )
        let rendered = try compositor.renderCGImage(from: source, metadata: sampleExif, preset: preset)

        // Thin sides + thicker chin
        let sideMargin = compositeResult.geometry.imageRect.minX
        let bottomChin = compositeResult.geometry.imageRect.minY
        let topMargin = compositeResult.geometry.canvasSize.height - compositeResult.geometry.imageRect.maxY

        XCTAssertGreaterThan(sideMargin, 0)
        XCTAssertGreaterThan(topMargin, 0)
        XCTAssertGreaterThan(bottomChin, sideMargin * 2.5, "Bottom chin should be substantially thicker than side borders")
        XCTAssertGreaterThan(bottomChin, topMargin * 2.5, "Bottom chin should be substantially thicker than top border")
        XCTAssertEqual(rendered.width, Int(compositeResult.geometry.canvasSize.width))
        XCTAssertEqual(rendered.height, Int(compositeResult.geometry.canvasSize.height))
        XCTAssertNil(compositeResult.resolvedBlendMode)

        // Corner border pixel is crisp white
        let corner = TestImageFactory.samplePixelBottomLeft(in: rendered, x: 2, y: 2)
        XCTAssertGreaterThanOrEqual(corner.r, 250)
        XCTAssertGreaterThanOrEqual(corner.g, 250)
        XCTAssertGreaterThanOrEqual(corner.b, 250)

        // Stamp drawn rect sits centered horizontally inside the bottom chin
        let drawnRect = try XCTUnwrap(compositeResult.stampDrawnRect)
        XCTAssertEqual(drawnRect.midX, compositeResult.geometry.canvasSize.width / 2.0, accuracy: 1.5)
        XCTAssertLessThan(drawnRect.maxY, bottomChin + 2.0)

        // Dark ink text actually darkens the white chin in the drawn rect
        let chinLuminance = TestImageFactory.averageLuminance(of: rendered, inBottomLeftRect: drawnRect)
        XCTAssertLessThan(chinLuminance, 0.99, "Stamp ink pixels should be visible inside the white chin")
    }

    func testBurnedInPreservesFullBleedDimensionsAndSharedBottomCenterAnchor() throws {
        let source = TestImageFactory.makeSolidImage(width: 600, height: 400, red: 0.08, green: 0.08, blue: 0.1)

        let borderResult = compositor.composite(
            image: CIImage(cgImage: source),
            metadata: sampleExif,
            preset: .polaroidClassic
        )
        let burnedResult = compositor.composite(
            image: CIImage(cgImage: source),
            metadata: sampleExif,
            preset: .burnedInOptical
        )
        let renderedBurned = try compositor.renderCGImage(
            from: source,
            metadata: sampleExif,
            preset: .burnedInOptical
        )

        // Full-bleed dimensions preserved exactly
        XCTAssertEqual(renderedBurned.width, 600)
        XCTAssertEqual(renderedBurned.height, 400)

        // Shared bottom-center horizontal anchor symmetry in both placement modes
        XCTAssertEqual(borderResult.geometry.anchorPoint.x, borderResult.geometry.canvasSize.width / 2.0, accuracy: 0.5)
        XCTAssertEqual(burnedResult.geometry.anchorPoint.x, burnedResult.geometry.canvasSize.width / 2.0, accuracy: 0.5)

        let borderRect = try XCTUnwrap(borderResult.stampDrawnRect)
        let burnedRect = try XCTUnwrap(burnedResult.stampDrawnRect)
        XCTAssertEqual(borderRect.midX, borderResult.geometry.canvasSize.width / 2.0, accuracy: 1.5)
        XCTAssertEqual(burnedRect.midX, burnedResult.geometry.canvasSize.width / 2.0, accuracy: 1.5)
    }

    func testBurnedInExplicitBlendModesScreenAdditionAndMultiply() throws {
        // Screen & Addition on a dark image should brighten the stamp region
        let darkSource = TestImageFactory.makeSolidImage(width: 600, height: 400, red: 0.1, green: 0.1, blue: 0.12)
        let baseDarkLum = TestImageFactory.averageLuminance(
            of: darkSource,
            inBottomLeftRect: CGRect(x: 0, y: 0, width: 600, height: 400)
        )

        for mode in [OpticalBlendMode.screen, .addition] {
            var preset = BatchEditPreset.burnedInOptical
            preset.textColorHex = "#FFFFFF"
            preset.burnedIn.blendMode = mode
            preset.burnedIn.opacity = 1.0

            let result = compositor.composite(image: CIImage(cgImage: darkSource), metadata: sampleExif, preset: preset)
            let rendered = try compositor.renderCGImage(from: darkSource, metadata: sampleExif, preset: preset)
            let drawnRect = try XCTUnwrap(result.stampDrawnRect)

            XCTAssertEqual(result.resolvedBlendMode, mode)
            let stampLum = TestImageFactory.averageLuminance(of: rendered, inBottomLeftRect: drawnRect)
            XCTAssertGreaterThan(stampLum, baseDarkLum + 0.02, "\(mode) should brighten pixels on dark background")
        }

        // Multiply on a bright image with dark ink should darken the stamp region
        let brightSource = TestImageFactory.makeSolidImage(width: 600, height: 400, red: 0.95, green: 0.95, blue: 0.95)
        let baseBrightLum = TestImageFactory.averageLuminance(
            of: brightSource,
            inBottomLeftRect: CGRect(x: 0, y: 0, width: 600, height: 400)
        )

        var multiplyPreset = BatchEditPreset.burnedInOptical
        multiplyPreset.textColorHex = "#101010"
        multiplyPreset.burnedIn.blendMode = .multiply
        multiplyPreset.burnedIn.opacity = 1.0

        let multResult = compositor.composite(
            image: CIImage(cgImage: brightSource),
            metadata: sampleExif,
            preset: multiplyPreset
        )
        let renderedMult = try compositor.renderCGImage(
            from: brightSource,
            metadata: sampleExif,
            preset: multiplyPreset
        )
        let multRect = try XCTUnwrap(multResult.stampDrawnRect)
        XCTAssertEqual(multResult.resolvedBlendMode, .multiply)
        let multLum = TestImageFactory.averageLuminance(of: renderedMult, inBottomLeftRect: multRect)
        XCTAssertLessThan(multLum, baseBrightLum - 0.02, "multiply should darken pixels on bright background")

        // Pixels well away from the bottom-center stamp must remain untouched by CIMultiplyCompositing
        let topRegionLum = TestImageFactory.averageLuminance(
            of: renderedMult,
            inBottomLeftRect: CGRect(x: 100, y: 250, width: 200, height: 100)
        )
        XCTAssertEqual(topRegionLum, baseBrightLum, accuracy: 0.015, "multiply must preserve background outside stamp")
    }

    func testAutoBlendModeAdaptsToDarkAndBrightBackgrounds() throws {
        let darkSource = TestImageFactory.makeSolidImage(width: 600, height: 400, red: 0.05, green: 0.05, blue: 0.06)
        let brightSource = TestImageFactory.makeSolidImage(width: 600, height: 400, red: 0.96, green: 0.96, blue: 0.96)

        // Start with light text and .auto
        let preset = BatchEditPreset.burnedInOptical

        let darkResult = compositor.composite(image: CIImage(cgImage: darkSource), metadata: sampleExif, preset: preset)
        XCTAssertEqual(darkResult.resolvedBlendMode, .screen)
        let darkRendered = try compositor.renderCGImage(from: darkSource, metadata: sampleExif, preset: preset)
        let darkRect = try XCTUnwrap(darkResult.stampDrawnRect)
        XCTAssertGreaterThan(
            TestImageFactory.averageLuminance(of: darkRendered, inBottomLeftRect: darkRect),
            0.07,
            ".auto on dark image should produce brighter stamp"
        )

        let brightResult = compositor.composite(image: CIImage(cgImage: brightSource), metadata: sampleExif, preset: preset)
        XCTAssertEqual(brightResult.resolvedBlendMode, .multiply)
        let brightRendered = try compositor.renderCGImage(from: brightSource, metadata: sampleExif, preset: preset)
        let brightRect = try XCTUnwrap(brightResult.stampDrawnRect)
        XCTAssertLessThan(
            TestImageFactory.averageLuminance(of: brightRendered, inBottomLeftRect: brightRect),
            0.94,
            ".auto on bright image should adapt ink and darken bright background via multiply"
        )
    }

    func testSubtleGlowExpandsOpticalHalo() throws {
        let darkSource = TestImageFactory.makeSolidImage(width: 600, height: 400, red: 0.05, green: 0.05, blue: 0.05)

        var noGlow = BatchEditPreset.burnedInOptical
        noGlow.burnedIn.blendMode = .addition
        noGlow.burnedIn.glowRadiusRatio = 0
        noGlow.burnedIn.glowOpacity = 0

        var withGlow = noGlow
        withGlow.burnedIn.glowRadiusRatio = 0.015
        withGlow.burnedIn.glowOpacity = 0.6

        let renderedNoGlow = try compositor.renderCGImage(from: darkSource, metadata: sampleExif, preset: noGlow)
        let renderedWithGlow = try compositor.renderCGImage(from: darkSource, metadata: sampleExif, preset: withGlow)

        let changedWithoutGlow = TestImageFactory.countDifferingPixels(between: darkSource, and: renderedNoGlow)
        let changedWithGlow = TestImageFactory.countDifferingPixels(between: darkSource, and: renderedWithGlow)

        XCTAssertGreaterThan(changedWithoutGlow, 50)
        XCTAssertGreaterThan(
            changedWithGlow,
            changedWithoutGlow,
            "Enabling subtle optical glow should affect additional halo pixels around glyphs"
        )
    }

    func testCaptionRenderingAndCaptionOnlyWhenExifEmpty() throws {
        let source = TestImageFactory.makeSolidImage(width: 600, height: 400, red: 0.2, green: 0.2, blue: 0.2)

        var preset = BatchEditPreset.polaroidClassic
        preset.captionText = "  Hanoi Dusk  "

        let withBoth = compositor.composite(image: CIImage(cgImage: source), metadata: sampleExif, preset: preset)
        XCTAssertEqual(withBoth.renderedCaption, "Hanoi Dusk")
        XCTAssertEqual(withBoth.renderedExifItems, ["ISO 3200", "f/9", "1/400"])
        XCTAssertNotNil(withBoth.stampDrawnRect)

        let captionOnly = compositor.composite(image: CIImage(cgImage: source), metadata: .empty, preset: preset)
        XCTAssertEqual(captionOnly.renderedCaption, "Hanoi Dusk")
        XCTAssertTrue(captionOnly.renderedExifItems.isEmpty)
        let captionRect = try XCTUnwrap(captionOnly.stampDrawnRect)
        let rendered = try compositor.renderCGImage(from: source, metadata: .empty, preset: preset)
        XCTAssertLessThan(
            TestImageFactory.averageLuminance(of: rendered, inBottomLeftRect: captionRect),
            0.99,
            "Caption-only stamp should still render visibly when EXIF is empty"
        )
    }

    func testSingleLineCaptionLeftExifRightAndCenteredDate() throws {
        let source = TestImageFactory.makeSolidImage(width: 900, height: 600, red: 0.2, green: 0.25, blue: 0.3)
        let captureDate = try XCTUnwrap(ExifReader.parseExifDateString("2026:12:19 17:38:53"))
        let exifWithDate = ExifMetadata(iso: 3200, aperture: 9.0, shutterSpeed: 1.0 / 400.0, captureDate: captureDate)

        // 1. Caption + EXIF (no date): single line, caption on left, EXIF pushed right, space in middle
        var captionPreset = BatchEditPreset.polaroidClassic
        captionPreset.captionText = "Saigon Dusk"
        captionPreset.showCaptureDate = false

        let captionAndExif = compositor.composite(
            image: CIImage(cgImage: source),
            metadata: exifWithDate,
            preset: captionPreset
        )
        let capRect1 = try XCTUnwrap(captionAndExif.captionDrawnRect)
        let exifRect1 = try XCTUnwrap(captionAndExif.exifDrawnRect)
        XCTAssertNil(captionAndExif.dateDrawnRect)
        XCTAssertEqual(capRect1.midY, exifRect1.midY, accuracy: 1.0, "Caption and EXIF must share a single horizontal line")
        XCTAssertEqual(capRect1.minX, captionAndExif.geometry.anchorBandRect.minX, accuracy: 1.5)
        XCTAssertEqual(exifRect1.maxX, captionAndExif.geometry.anchorBandRect.maxX, accuracy: 2.0)
        XCTAssertGreaterThan(exifRect1.minX - capRect1.maxX, 30.0, "Should leave breathing space in the middle")

        // 2. Caption + EXIF Date + EXIF photo data: left / center / right on one line without overlap
        var withDatePreset = captionPreset
        withDatePreset.showCaptureDate = true
        withDatePreset.dateFormatStyle = .isoDate

        let allThree = compositor.composite(
            image: CIImage(cgImage: source),
            metadata: exifWithDate,
            preset: withDatePreset
        )
        XCTAssertEqual(allThree.renderedDate, "2026-12-19")
        let capRect2 = try XCTUnwrap(allThree.captionDrawnRect)
        let dateRect2 = try XCTUnwrap(allThree.dateDrawnRect)
        let exifRect2 = try XCTUnwrap(allThree.exifDrawnRect)

        XCTAssertEqual(capRect2.midY, dateRect2.midY, accuracy: 1.0)
        XCTAssertEqual(dateRect2.midY, exifRect2.midY, accuracy: 1.0)
        XCTAssertLessThan(capRect2.maxX, dateRect2.minX, "Caption must stay left of centered EXIF date")
        XCTAssertLessThan(dateRect2.maxX, exifRect2.minX, "EXIF date must stay left of right-aligned photo data")

        // 3. Narrow portrait photo with a long caption + date + EXIF scales cleanly without overlap
        let narrowPortrait = TestImageFactory.makeSolidImage(width: 360, height: 640, red: 0.2, green: 0.25, blue: 0.3)
        var longCaptionPreset = withDatePreset
        longCaptionPreset.captionText = "Evening Street Market In District 5"
        let narrowResult = compositor.composite(
            image: CIImage(cgImage: narrowPortrait),
            metadata: exifWithDate,
            preset: longCaptionPreset
        )
        let narrowCap = try XCTUnwrap(narrowResult.captionDrawnRect)
        let narrowDate = try XCTUnwrap(narrowResult.dateDrawnRect)
        let narrowExif = try XCTUnwrap(narrowResult.exifDrawnRect)
        XCTAssertLessThan(narrowCap.maxX, narrowDate.minX, "Long caption should scale down rather than overlap date")
        XCTAssertLessThan(narrowDate.maxX, narrowExif.minX, "Date should stay cleanly separated from EXIF on narrow portrait")

        // 4. Direct renderCGImage(from: CompositeResult) produces identical dimensions using reused CIContext
        let directCG = try compositor.renderCGImage(from: narrowResult)
        XCTAssertEqual(directCG.width, Int(narrowResult.geometry.canvasSize.width))
        XCTAssertEqual(directCG.height, Int(narrowResult.geometry.canvasSize.height))
    }

    func testCropIntegrationAndAIAutoCropper() throws {
        let source = TestImageFactory.makeSolidImage(width: 600, height: 400, red: 0.15, green: 0.2, blue: 0.25)

        var croppedPreset = BatchEditPreset.burnedInOptical
        croppedPreset.crop = NormalizedCropRect(x: 0.1, y: 0.2, width: 0.5, height: 0.5)

        let renderedCropped = try compositor.renderCGImage(
            from: source,
            metadata: sampleExif,
            preset: croppedPreset
        )
        XCTAssertEqual(renderedCropped.width, 300)
        XCTAssertEqual(renderedCropped.height, 200)

        // Build a synthetic photo with a bright high-contrast subject on the right side for Vision AI auto-crop
        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
        let ctx = CGContext(
            data: nil,
            width: 600,
            height: 400,
            bitsPerComponent: 8,
            bytesPerRow: 600 * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        ctx.setFillColor(red: 0.12, green: 0.14, blue: 0.16, alpha: 1.0)
        ctx.fill(CGRect(x: 0, y: 0, width: 600, height: 400))
        ctx.setFillColor(red: 0.95, green: 0.72, blue: 0.22, alpha: 1.0)
        ctx.fillEllipse(in: CGRect(x: 340, y: 110, width: 160, height: 180))
        let subjectImage = ctx.makeImage()!

        let cropper = AIAutoCropper()
        let squareResult = cropper.suggestCrop(for: subjectImage, aspectRatio: .square1x1)
        let cropPx = squareResult.cropRect.pixelRectBottomLeft(for: CGSize(width: 600, height: 400))
        XCTAssertGreaterThan(cropPx.width, 100)
        XCTAssertEqual(Double(cropPx.width / cropPx.height), 1.0, accuracy: 0.05)
    }

    func testFilmStyleFiltersProduceDistinctColorGradesAndRespectIntensity() throws {
        // 1. Tri-X 400 renders a saturated colorful image into monochrome (R ≈ G ≈ B)
        let colorful = TestImageFactory.makeSolidImage(width: 200, height: 160, red: 0.85, green: 0.25, blue: 0.15)
        var triXPreset = BatchEditPreset.burnedInOptical
        triXPreset.filmFilter = .triX400
        triXPreset.filmFilterIntensity = 1.0
        let triXRendered = try compositor.renderCGImage(from: colorful, metadata: .empty, preset: triXPreset)
        let triXPixel = TestImageFactory.samplePixelBottomLeft(in: triXRendered, x: 100, y: 100)
        XCTAssertLessThanOrEqual(abs(Int(triXPixel.r) - Int(triXPixel.g)), 2, "Tri-X 400 should be monochrome")
        XCTAssertLessThanOrEqual(abs(Int(triXPixel.g) - Int(triXPixel.b)), 2, "Tri-X 400 should be monochrome")

        // 2. Neutral mid-gray warms on Kodak Gold 200 (R > B) and cools on Ektachrome E100 (B > R)
        let gray = TestImageFactory.makeSolidImage(width: 200, height: 160, red: 0.5, green: 0.5, blue: 0.5)

        var goldPreset = BatchEditPreset.burnedInOptical
        goldPreset.filmFilter = .kodakGold200
        let goldRendered = try compositor.renderCGImage(from: gray, metadata: .empty, preset: goldPreset)
        let goldPixel = TestImageFactory.samplePixelBottomLeft(in: goldRendered, x: 100, y: 100)
        XCTAssertGreaterThan(goldPixel.r, goldPixel.b, "Kodak Gold 200 should introduce warm golden balance")

        var ektaPreset = BatchEditPreset.burnedInOptical
        ektaPreset.filmFilter = .ektachromeE100
        let ektaRendered = try compositor.renderCGImage(from: gray, metadata: .empty, preset: ektaPreset)
        let ektaPixel = TestImageFactory.samplePixelBottomLeft(in: ektaRendered, x: 100, y: 100)
        XCTAssertGreaterThan(ektaPixel.b, ektaPixel.r, "Ektachrome E100 should introduce cool daylight slide balance")

        // 3. Portra 400 lifts deep shadows gently
        let darkShadow = TestImageFactory.makeSolidImage(width: 200, height: 160, red: 0.02, green: 0.02, blue: 0.02)
        var portraPreset = BatchEditPreset.burnedInOptical
        portraPreset.filmFilter = .portra400
        let portraRendered = try compositor.renderCGImage(from: darkShadow, metadata: .empty, preset: portraPreset)
        let shadowLum = TestImageFactory.averageLuminance(
            of: portraRendered,
            inBottomLeftRect: CGRect(x: 40, y: 40, width: 120, height: 80)
        )
        XCTAssertGreaterThan(shadowLum, 0.04, "Portra 400 should gently lift deep blacks")

        // 4. All 6 stocks render cleanly and zero intensity leaves image unchanged
        for stock in FilmStyleFilter.allCases where stock != .none {
            var preset = BatchEditPreset.burnedInOptical
            preset.filmFilter = stock
            preset.filmFilterIntensity = 1.0
            let graded = try compositor.renderCGImage(from: colorful, metadata: .empty, preset: preset)
            XCTAssertGreaterThan(TestImageFactory.countDifferingPixels(between: colorful, and: graded), 100, "\(stock) should visibly grade image")

            preset.filmFilterIntensity = 0.0
            let zeroStrength = try compositor.renderCGImage(from: colorful, metadata: .empty, preset: preset)
            XCTAssertEqual(TestImageFactory.countDifferingPixels(between: colorful, and: zeroStrength), 0, "\(stock) at 0% intensity should leave image untouched")
        }
    }

    func testIndependentFilmGrainOverrideAndHistogramCalculator() throws {
        let gray = TestImageFactory.makeSolidImage(width: 200, height: 160, red: 0.5, green: 0.5, blue: 0.5)

        // Independent grain works even when filmFilter == .none
        var grainOnly = BatchEditPreset.burnedInOptical
        grainOnly.filmFilter = .none
        grainOnly.filmGrainAmount = 0.85
        let grainyImage = try compositor.renderCGImage(from: gray, metadata: .empty, preset: grainOnly)
        XCTAssertGreaterThan(
            TestImageFactory.countDifferingPixels(between: gray, and: grainyImage, channelThreshold: 1),
            100,
            "Explicit filmGrainAmount should add visible analog grain even with .none filter"
        )

        // HistogramCalculator produces 64-bin normalized RGB + luminance histogram
        let redImg = TestImageFactory.makeSolidImage(width: 120, height: 120, red: 0.9, green: 0.1, blue: 0.1)
        let histogram = HistogramCalculator().compute(for: CIImage(cgImage: redImg), binCount: 64)
        XCTAssertEqual(histogram.binCount, 64)
        XCTAssertEqual(histogram.red.count, 64)
        XCTAssertEqual(histogram.green.count, 64)
        XCTAssertEqual(histogram.blue.count, 64)

        let upperRedSum = histogram.red[48..<64].reduce(0, +)
        let lowerBlueSum = histogram.blue[0..<16].reduce(0, +)
        XCTAssertGreaterThan(upperRedSum, 0.5, "Bright red image should concentrate red histogram energy in upper bins")
        XCTAssertGreaterThan(lowerBlueSum, 0.5, "Low blue channel should concentrate blue histogram energy in lower bins")
    }

    func testRotationDeltasTonalAdjustmentsAndFontFallback() throws {
        let source = TestImageFactory.makeSolidImage(width: 600, height: 400, red: 0.3, green: 0.3, blue: 0.3)

        var preset = BatchEditPreset.burnedInOptical
        preset.rotation = RotationDelta(quarterTurns: 1, fineDegrees: 0)
        preset.tonalAdjustments = TonalAdjustments(exposureEV: 1.2)
        preset.fontName = "NonExistent-Font-Name-XYZ"

        let rendered = try compositor.renderCGImage(from: source, metadata: sampleExif, preset: preset)

        // 90-degree rotation swaps 600x400 -> 400x600
        XCTAssertEqual(rendered.width, 400)
        XCTAssertEqual(rendered.height, 600)

        // Positive exposure EV noticeably raises mid-image luminance above 0.3
        let centerLuminance = TestImageFactory.averageLuminance(
            of: rendered,
            inBottomLeftRect: CGRect(x: 150, y: 250, width: 100, height: 100)
        )
        XCTAssertGreaterThan(centerLuminance, 0.45)
    }

    func testStraighteningTrimsWithinOriginalBoundsWithZeroEmptyCorners() throws {
        let source = TestImageFactory.makeSolidImage(width: 600, height: 400, red: 0.32, green: 0.56, blue: 0.78)

        for angle in [6.5, -11.0, 15.0] {
            var preset = BatchEditPreset.burnedInOptical
            preset.rotation = RotationDelta(quarterTurns: 0, fineDegrees: angle)

            let rendered = try compositor.renderCGImage(from: source, metadata: .empty, preset: preset)

            // Trimmed strictly within original 600x400 size and preserves original 3:2 aspect ratio
            XCTAssertLessThan(rendered.width, 600, "Straightening by \(angle)° should trim width inside original 600px")
            XCTAssertLessThan(rendered.height, 400, "Straightening by \(angle)° should trim height inside original 400px")
            XCTAssertGreaterThan(rendered.width, 350)
            XCTAssertGreaterThan(rendered.height, 230)
            let ratio = Double(rendered.width) / Double(rendered.height)
            XCTAssertEqual(ratio, 1.5, accuracy: 0.02, "Straightening should preserve original aspect ratio")

            // Verify all four outer corners contain solid opaque photo pixels (no black/transparent wedges)
            let corners = [
                (1, 1),
                (rendered.width - 2, 1),
                (1, rendered.height - 2),
                (rendered.width - 2, rendered.height - 2)
            ]
            for (x, y) in corners {
                let px = TestImageFactory.samplePixelBottomLeft(in: rendered, x: x, y: y)
                XCTAssertEqual(px.a, 255, "Corner (\(x),\(y)) at \(angle)° must be opaque")
                XCTAssertGreaterThan(px.b, 180, "Corner (\(x),\(y)) at \(angle)° must contain real photo pixels, not empty wedge")
            }
        }
    }
}
