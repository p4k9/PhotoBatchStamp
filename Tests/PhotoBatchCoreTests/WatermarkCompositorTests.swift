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

    func testFujifilmCaffenolCineStillIlfordAndDarkroomToolkit() throws {
        // 1. All 19 film stocks (including 10 Fujifilm + CineStill 800T + Ilford HP5 + Caffenol) render cleanly
        XCTAssertEqual(FilmStyleFilter.stocks(in: .fujifilm).count, 10)
        XCTAssertTrue(FilmStyleFilter.allCases.contains(.caffenol))
        XCTAssertTrue(FilmStyleFilter.allCases.contains(.cinestill800T))
        XCTAssertTrue(FilmStyleFilter.allCases.contains(.ilfordHP5))

        // Caffenol produces warm sepia-tinted coffee monochrome (R > G > B) on a neutral mid-gray image
        let gray = TestImageFactory.makeSolidImage(width: 200, height: 160, red: 0.5, green: 0.5, blue: 0.5)
        var caffenolPreset = BatchEditPreset.burnedInOptical
        caffenolPreset.filmFilter = .caffenol
        caffenolPreset.filmGrainAmount = 0.0
        let caffenolRendered = try compositor.renderCGImage(from: gray, metadata: .empty, preset: caffenolPreset)
        let cafPx = TestImageFactory.samplePixelBottomLeft(in: caffenolRendered, x: 100, y: 80)
        XCTAssertGreaterThan(cafPx.r, cafPx.g, "Caffenol should have warm sepia red/amber dominance")
        XCTAssertGreaterThan(cafPx.g, cafPx.b, "Caffenol should suppress blue for coffee-stained warmth")

        // ACROS & Ilford HP5 render colorful inputs into true monochrome (R ≈ G ≈ B)
        let colorful = TestImageFactory.makeSolidImage(width: 200, height: 160, red: 0.85, green: 0.30, blue: 0.15)
        for bwStock in [FilmStyleFilter.fujiAcros, .ilfordHP5] {
            var preset = BatchEditPreset.burnedInOptical
            preset.filmFilter = bwStock
            preset.filmGrainAmount = 0.0
            let rendered = try compositor.renderCGImage(from: colorful, metadata: .empty, preset: preset)
            let px = TestImageFactory.samplePixelBottomLeft(in: rendered, x: 100, y: 80)
            XCTAssertLessThanOrEqual(abs(Int(px.r) - Int(px.g)), 3, "\(bwStock) should be monochrome")
            XCTAssertLessThanOrEqual(abs(Int(px.g) - Int(px.b)), 3, "\(bwStock) should be monochrome")
        }

        // 2. Flip Horizontal mirrors left and right halves accurately
        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
        let ctx = CGContext(
            data: nil, width: 200, height: 100, bitsPerComponent: 8, bytesPerRow: 200 * 4,
            space: colorSpace, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        ctx.setFillColor(red: 0.9, green: 0.1, blue: 0.1, alpha: 1.0)
        ctx.fill(CGRect(x: 0, y: 0, width: 100, height: 100)) // Left half red
        ctx.setFillColor(red: 0.1, green: 0.1, blue: 0.9, alpha: 1.0)
        ctx.fill(CGRect(x: 100, y: 0, width: 100, height: 100)) // Right half blue
        let splitImg = ctx.makeImage()!

        var flipPreset = BatchEditPreset.burnedInOptical
        flipPreset.rotation = RotationDelta(flipHorizontal: true)
        let flipped = try compositor.renderCGImage(from: splitImg, metadata: .empty, preset: flipPreset)
        let flippedLeft = TestImageFactory.samplePixelBottomLeft(in: flipped, x: 25, y: 50)
        let flippedRight = TestImageFactory.samplePixelBottomLeft(in: flipped, x: 175, y: 50)
        XCTAssertGreaterThan(flippedLeft.b, 180, "Horizontal flip should move blue half to the left")
        XCTAssertGreaterThan(flippedRight.r, 180, "Horizontal flip should move red half to the right")

        // 3. White Balance Eyedropper solver cools warm casts and adds magenta for green casts
        let warmSample = RGBAColor(red: 0.85, green: 0.72, blue: 0.55)
        let warmDeltas = ImageAdjustmentPipeline.whiteBalanceDelta(forSampledColor: warmSample)
        XCTAssertLessThan(warmDeltas.temperatureDelta, 0, "Warm sample should suggest cooling temperature delta")

        let greenSample = RGBAColor(red: 0.50, green: 0.75, blue: 0.50)
        let greenDeltas = ImageAdjustmentPipeline.whiteBalanceDelta(forSampledColor: greenSample)
        XCTAssertGreaterThan(greenDeltas.tintDelta, 0, "Green sample should suggest positive magenta tint delta")

        // 4. Snapseed-style Clarity, Sharpening, Split Toning, Halation, Vignette & Auto Enhance run cleanly
        var darkroomPreset = BatchEditPreset.burnedInOptical
        darkroomPreset.tonalAdjustments = TonalAdjustments(
            vibrance: 0.25,
            tintDelta: 8,
            whites: 0.08,
            blacks: -0.05,
            clarity: 0.65,
            sharpness: 0.5,
            halation: 0.45,
            vignette: 0.4,
            splitToneHighlightHex: "#FFD199",
            splitToneHighlightStrength: 0.35,
            splitToneShadowHex: "#4A7C89",
            splitToneShadowStrength: 0.35,
            autoEnhance: true
        )
        let darkroomOut = try compositor.renderCGImage(from: splitImg, metadata: .empty, preset: darkroomPreset)
        XCTAssertEqual(darkroomOut.width, 200)
        XCTAssertEqual(darkroomOut.height, 100)
        XCTAssertGreaterThan(TestImageFactory.countDifferingPixels(between: splitImg, and: darkroomOut), 500)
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

    func testBlurMatFrameProducesUniformOuterMatOptionalToggleBlurredSurroundAndKeyline() throws {
        let source = TestImageFactory.makeSolidImage(width: 600, height: 400, red: 0.22, green: 0.34, blue: 0.48)
        let preset = BatchEditPreset.galleryBlurMat

        // 1. With outer white mat enabled: all 4 outer white mat dimensions are identical!
        let result = compositor.composite(image: CIImage(cgImage: source), metadata: sampleExif, preset: preset)
        let rendered = try compositor.renderCGImage(from: result)

        XCTAssertNil(result.stampDrawnRect, "galleryBlurMat defaults to hidden data stamp")
        let matRect = try XCTUnwrap(result.geometry.blurMatRect)
        let outerLeft = matRect.minX
        let outerRight = result.geometry.canvasSize.width - matRect.maxX
        let outerBottom = matRect.minY
        let outerTop = result.geometry.canvasSize.height - matRect.maxY

        XCTAssertGreaterThan(outerLeft, 0)
        XCTAssertEqual(outerLeft, outerRight, accuracy: 0.5, "Left and right outer white mat widths must match")
        XCTAssertEqual(outerLeft, outerTop, accuracy: 0.5, "Top outer white mat width must match side width")
        XCTAssertEqual(outerLeft, outerBottom, accuracy: 0.5, "Bottom outer white mat width must match side width")
        XCTAssertTrue(matRect.contains(result.geometry.imageRect))
        XCTAssertGreaterThan(matRect.width, result.geometry.imageRect.width)

        // Outer corner is crisp white
        let corner = TestImageFactory.samplePixelBottomLeft(in: rendered, x: 4, y: 4)
        XCTAssertGreaterThanOrEqual(corner.r, 250)
        XCTAssertGreaterThanOrEqual(corner.g, 250)
        XCTAssertGreaterThanOrEqual(corner.b, 250)

        // Blurred photo mat surround carries the photo's blue-slate hue (not white!)
        let matSampleX = Int(matRect.minX + 6)
        let matSampleY = Int(matRect.midY)
        let matPixel = TestImageFactory.samplePixelBottomLeft(in: rendered, x: matSampleX, y: matSampleY)
        XCTAssertGreaterThan(matPixel.b, matPixel.r, "Blurred photo mat should carry the photo's color")
        XCTAssertLessThan(matPixel.r, 140)

        // Inner keyline sits immediately outside imageRect with warm off-white color (#E6E3DC)
        let keylineX = Int(result.geometry.imageRect.minX - 2)
        let keylineY = Int(result.geometry.imageRect.midY)
        let keylinePx = TestImageFactory.samplePixelBottomLeft(in: rendered, x: keylineX, y: keylineY)
        XCTAssertGreaterThan(keylinePx.r, 200, "Inner keyline should be bright off-white separating sharp photo from blurred mat")

        // 2. With outer white mat disabled: zero white outer border, blurred photo mat reaches all 4 edges!
        var noOuterMat = preset
        noOuterMat.blurMatFrame.showOuterMat = false
        let noOuterResult = compositor.composite(image: CIImage(cgImage: source), metadata: sampleExif, preset: noOuterMat)
        let noOuterRendered = try compositor.renderCGImage(from: noOuterResult)
        let noOuterMatRect = try XCTUnwrap(noOuterResult.geometry.blurMatRect)

        XCTAssertEqual(noOuterMatRect.origin, .zero)
        XCTAssertEqual(noOuterMatRect.size, noOuterResult.geometry.canvasSize)
        let edgeCorner = TestImageFactory.samplePixelBottomLeft(in: noOuterRendered, x: 4, y: 4)
        XCTAssertGreaterThan(edgeCorner.b, edgeCorner.r, "Without outer mat, corner pixel should be blurred photo mat color")
        XCTAssertLessThan(edgeCorner.r, 140)
    }

    func testStampAlignmentLeftCenterAndRight() throws {
        let source = TestImageFactory.makeSolidImage(width: 900, height: 600, red: 0.2, green: 0.25, blue: 0.3)

        var leftPreset = BatchEditPreset.polaroidClassic
        leftPreset.stampAlignment = .left
        let leftResult = compositor.composite(image: CIImage(cgImage: source), metadata: sampleExif, preset: leftPreset)
        let leftExif = try XCTUnwrap(leftResult.exifDrawnRect)

        var centerPreset = BatchEditPreset.polaroidClassic
        centerPreset.stampAlignment = .center
        let centerResult = compositor.composite(image: CIImage(cgImage: source), metadata: sampleExif, preset: centerPreset)
        let centerExif = try XCTUnwrap(centerResult.exifDrawnRect)

        var rightPreset = BatchEditPreset.polaroidClassic
        rightPreset.stampAlignment = .right
        let rightResult = compositor.composite(image: CIImage(cgImage: source), metadata: sampleExif, preset: rightPreset)
        let rightExif = try XCTUnwrap(rightResult.exifDrawnRect)

        XCTAssertEqual(leftExif.minX, leftResult.geometry.anchorBandRect.minX, accuracy: 2.0, "Left alignment should anchor flush left")
        XCTAssertEqual(centerExif.midX, centerResult.geometry.anchorPoint.x, accuracy: 2.0, "Center alignment should anchor on horizontal midpoint")
        XCTAssertEqual(rightExif.maxX, rightResult.geometry.anchorBandRect.maxX, accuracy: 2.0, "Right alignment should anchor flush right")
        XCTAssertLessThan(leftExif.minX, centerExif.minX)
        XCTAssertLessThan(centerExif.minX, rightExif.minX)

        // Also verify alignment works inside Blur Mat Frame when data stamp is enabled
        var blurRight = BatchEditPreset.galleryBlurMat
        blurRight.showDataStamp = true
        blurRight.stampAlignment = .right
        let blurRightResult = compositor.composite(image: CIImage(cgImage: source), metadata: sampleExif, preset: blurRight)
        let blurRightRect = try XCTUnwrap(blurRightResult.exifDrawnRect)
        XCTAssertEqual(blurRightRect.maxX, blurRightResult.geometry.anchorBandRect.maxX, accuracy: 2.0)
    }

    func testHideDataStampKeepsEditsAndBordersWithoutDrawingText() throws {
        let source = TestImageFactory.makeSolidImage(width: 600, height: 400, red: 0.25, green: 0.35, blue: 0.45)

        // 1. Polaroid border with hidden data stamp: white chin stays 100% pure white while exposure edit applies
        var polaroidHidden = BatchEditPreset.polaroidClassic
        polaroidHidden.showDataStamp = false
        polaroidHidden.captionText = "Should Not Appear"
        polaroidHidden.showCaptureDate = true
        polaroidHidden.tonalAdjustments.exposureEV = 0.8

        let polaroidResult = compositor.composite(image: CIImage(cgImage: source), metadata: sampleExif, preset: polaroidHidden)
        XCTAssertNil(polaroidResult.stampDrawnRect)
        XCTAssertTrue(polaroidResult.renderedExifItems.isEmpty)
        XCTAssertNil(polaroidResult.renderedCaption)
        XCTAssertNil(polaroidResult.renderedDate)

        let renderedPolaroid = try compositor.renderCGImage(from: polaroidResult)
        let chinLum = TestImageFactory.averageLuminance(
            of: renderedPolaroid,
            inBottomLeftRect: polaroidResult.geometry.anchorBandRect
        )
        XCTAssertGreaterThan(chinLum, 0.995, "Hidden data stamp should leave Polaroid chin completely blank white")

        // Verify tonal edit was still applied to the photo area
        let photoLum = TestImageFactory.averageLuminance(
            of: renderedPolaroid,
            inBottomLeftRect: polaroidResult.geometry.imageRect.insetBy(dx: 40, dy: 40)
        )
        let originalLum = TestImageFactory.averageLuminance(
            of: source,
            inBottomLeftRect: CGRect(x: 40, y: 40, width: 520, height: 320)
        )
        XCTAssertGreaterThan(photoLum, originalLum + 0.08, "Photo tonal edits must still apply when data stamp is hidden")

        // 2. Burned-in with hidden data stamp and neutral edits leaves pixels untouched
        var burnedHidden = BatchEditPreset.burnedInOptical
        burnedHidden.showDataStamp = false
        let burnedResult = compositor.composite(image: CIImage(cgImage: source), metadata: sampleExif, preset: burnedHidden)
        XCTAssertNil(burnedResult.stampDrawnRect)
        let renderedBurned = try compositor.renderCGImage(from: burnedResult)
        XCTAssertEqual(TestImageFactory.countDifferingPixels(between: source, and: renderedBurned), 0)
    }

    func testFilmStrip35mmSprocketsAndEdgeMarkings() throws {
        let source = TestImageFactory.makeSolidImage(width: 900, height: 600, red: 0.25, green: 0.35, blue: 0.45)
        var preset = BatchEditPreset.filmStrip35mm
        preset.filmFilter = .portra400
        preset.filmStripFrame.frameNumber = 24
        preset.filmStripFrame.orientation = .horizontal
        preset.filmStripFrame.showDXBarcode = true
        preset.filmStripFrame.showNeighborFramePeek = true

        let result = compositor.composite(image: CIImage(cgImage: source), metadata: sampleExif, preset: preset)
        let rendered = try compositor.renderCGImage(from: result)

        XCTAssertGreaterThan(rendered.height, 600, "Horizontal 35mm Film Strip adds top & bottom celluloid rails")
        XCTAssertGreaterThan(rendered.width, 900, "Horizontal 35mm Film Strip adds side inter-frame rebates")

        // Corner celluloid base is rich dark film black
        let corner = TestImageFactory.samplePixelBottomLeft(in: rendered, x: 2, y: 2)
        XCTAssertLessThan(corner.r, 50)
        XCTAssertLessThan(corner.g, 50)
        XCTAssertLessThan(corner.b, 55)

        // Top rail contains backlit KS-1870 sprocket perforations + bloom + amber edge markings
        let topRailLum = TestImageFactory.averageLuminance(
            of: rendered,
            inBottomLeftRect: CGRect(x: 0, y: result.geometry.imageRect.maxY, width: CGFloat(rendered.width), height: CGFloat(rendered.height) - result.geometry.imageRect.maxY)
        )
        XCTAssertGreaterThan(topRailLum, 0.14, "Backlit sprocket perforations and markings should brighten the dark celluloid rail")

        // Dark Flatbed backing produces significantly darker sprocket rail luminance than Backlit Light Table
        var darkFlatbed = preset
        darkFlatbed.filmStripFrame.sprocketBacking = .darkFlatbed
        let darkFlatbedResult = compositor.composite(image: CIImage(cgImage: source), metadata: sampleExif, preset: darkFlatbed)
        let darkFlatbedCG = try compositor.renderCGImage(from: darkFlatbedResult)
        let darkFlatbedRailLum = TestImageFactory.averageLuminance(
            of: darkFlatbedCG,
            inBottomLeftRect: CGRect(x: 0, y: darkFlatbedResult.geometry.imageRect.maxY, width: CGFloat(darkFlatbedCG.width), height: CGFloat(darkFlatbedCG.height) - darkFlatbedResult.geometry.imageRect.maxY)
        )
        XCTAssertLessThan(darkFlatbedRailLum, topRailLum - 0.08, "Dark Flatbed backing should render darker sprocket cutouts than Scanner Backlight")

        // Vertical orientation + Filed Darkroom Gate puts wider sprocket rails on left & right
        var verticalPreset = preset
        verticalPreset.filmStripFrame.orientation = .vertical
        verticalPreset.filmStripFrame.baseStyle = .bwSilver
        verticalPreset.filmStripFrame.gateStyle = .filedDarkroom
        let vertResult = compositor.composite(image: CIImage(cgImage: source), metadata: sampleExif, preset: verticalPreset)
        let vertCG = try compositor.renderCGImage(from: vertResult)
        XCTAssertGreaterThan(vertResult.geometry.imageRect.minX, vertResult.geometry.imageRect.minY, "Vertical strip puts wider sprocket rails on left & right")
        XCTAssertEqual(vertCG.width, Int(vertResult.geometry.canvasSize.width))
        XCTAssertEqual(vertCG.height, Int(vertResult.geometry.canvasSize.height))
    }

    func testMuseumDoubleBevelMatAndRecessedShadow() throws {
        let source = TestImageFactory.makeSolidImage(width: 600, height: 400, red: 0.78, green: 0.78, blue: 0.78)
        let preset = BatchEditPreset.museumArchival

        let result = compositor.composite(image: CIImage(cgImage: source), metadata: sampleExif, preset: preset)
        let rendered = try compositor.renderCGImage(from: result)

        // Generous archival rag white outer mat
        XCTAssertGreaterThan(rendered.width, 700)
        XCTAssertGreaterThan(rendered.height, 500)
        let corner = TestImageFactory.samplePixelBottomLeft(in: rendered, x: 5, y: 5)
        XCTAssertGreaterThan(corner.r, 235)
        XCTAssertGreaterThan(corner.g, 230)

        // Recessed inner shadow darkens the top inner edge of the bright mounted print vs center
        let imgRect = result.geometry.imageRect
        let topEdgeLum = TestImageFactory.averageLuminance(
            of: rendered,
            inBottomLeftRect: CGRect(x: imgRect.minX + 40, y: imgRect.maxY - 4, width: 200, height: 3)
        )
        let centerLum = TestImageFactory.averageLuminance(
            of: rendered,
            inBottomLeftRect: CGRect(x: imgRect.midX - 40, y: imgRect.midY - 20, width: 80, height: 40)
        )
        XCTAssertLessThan(topEdgeLum, centerLum - 0.05, "Recessed museum mat shadow should gently darken the top print edge")
    }

    func testInstantCameraAspectLocksComputeAuthenticCenteredCrops() {
        let landscapeSize = CGSize(width: 1800, height: 1200)

        for format in InstantFrameFormat.allCases {
            let crop = format.centeredNormalizedCrop(for: landscapeSize)
            let pxRect = crop.pixelRectBottomLeft(for: landscapeSize)
            let actualAspect = Double(pxRect.width / pxRect.height)
            XCTAssertEqual(actualAspect, format.photoAspectRatio, accuracy: 0.02, "\(format.displayName) should lock to its authentic aspect ratio")
            XCTAssertGreaterThan(format.borderOptions.bottomBorderRatio, format.borderOptions.sideBorderRatio)
        }
    }

    func testToneCurvesAndHSLSelectiveColorEngine() throws {
        let engine = DarkroomColorEngine()

        // 1. Matte Fade curve lifts pure black floor upward
        let darkImg = TestImageFactory.makeSolidImage(width: 120, height: 120, red: 0.02, green: 0.02, blue: 0.02)
        let matteCurves = ToneCurveChannels(master: .matteFade)
        let curvedCI = engine.apply(toneCurves: matteCurves, hslMixer: .neutral, to: CIImage(cgImage: darkImg))
        let curvedCG = try XCTUnwrap(compositor.renderCIImage(curvedCI))
        let matteLum = TestImageFactory.averageLuminance(of: curvedCG, inBottomLeftRect: CGRect(x: 10, y: 10, width: 100, height: 100))
        XCTAssertGreaterThan(matteLum, 0.07, "Matte fade tone curve should lift near-black shadows")

        // 2. HSL Selective Color shifts Blue band without tinting neutral gray
        let blueImg = TestImageFactory.makeSolidImage(width: 120, height: 120, red: 0.15, green: 0.42, blue: 0.85)
        let grayImg = TestImageFactory.makeSolidImage(width: 120, height: 120, red: 0.50, green: 0.50, blue: 0.50)

        var mixer = HSLColorMixer.neutral
        mixer.blue = HSLAdjustment(hue: 0.0, saturation: -0.8, luminance: -0.6)

        let mutedBlueCI = engine.apply(toneCurves: .linear, hslMixer: mixer, to: CIImage(cgImage: blueImg))
        let mutedBlueCG = try XCTUnwrap(compositor.renderCIImage(mutedBlueCI))
        let blueBefore = TestImageFactory.samplePixelBottomLeft(in: blueImg, x: 60, y: 60)
        let blueAfter = TestImageFactory.samplePixelBottomLeft(in: mutedBlueCG, x: 60, y: 60)
        XCTAssertLessThan(blueAfter.b, blueBefore.b - 25, "Desaturating & darkening Blue HSL band should visibly darken/mute blue pixels")

        let grayAfterCI = engine.apply(toneCurves: .linear, hslMixer: mixer, to: CIImage(cgImage: grayImg))
        let grayAfterCG = try XCTUnwrap(compositor.renderCIImage(grayAfterCI))
        let grayPx = TestImageFactory.samplePixelBottomLeft(in: grayAfterCG, x: 60, y: 60)
        XCTAssertEqual(Int(grayPx.r), Int(grayPx.b), accuracy: 3, "Selective HSL must protect neutral gray pixels")
    }

    func testLightLeaksDustAndQuartzLEDDateOverlay() throws {
        let darkSource = TestImageFactory.makeSolidImage(width: 600, height: 400, red: 0.08, green: 0.09, blue: 0.10)
        let captureDate = try XCTUnwrap(ExifReader.parseExifDateString("2026:12:26 17:16:00"))
        let exifWithDate = ExifMetadata(iso: 400, aperture: 2.8, shutterSpeed: 1.0 / 125.0, captureDate: captureDate)

        var preset = BatchEditPreset.burnedInOptical
        preset.showDataStamp = false
        preset.analogOverlays = AnalogOverlayOptions(
            lightLeakStyle: .warmEdge,
            lightLeakIntensity: 0.75,
            dustIntensity: 0.55,
            seed: 42
        )
        preset.quartzDate = QuartzDateOptions(
            enabled: true,
            color: .amberOrange,
            format: .yyMMdd,
            opacity: 0.95,
            glowIntensity: 0.75
        )

        let rendered = try compositor.renderCGImage(from: darkSource, metadata: exifWithDate, preset: preset)
        XCTAssertEqual(rendered.width, 600)
        XCTAssertEqual(rendered.height, 400)

        // Bottom-right corner should glow brightly with the warm orange 7-segment LED date
        let ledRegionLum = TestImageFactory.averageLuminance(
            of: rendered,
            inBottomLeftRect: CGRect(x: 420, y: 10, width: 165, height: 40)
        )
        XCTAssertGreaterThan(ledRegionLum, 0.14, "90s Quartz LED date should glow visibly in bottom-right corner")

        // Right edge should carry warm amber light leak boost
        let edgeLum = TestImageFactory.averageLuminance(
            of: rendered,
            inBottomLeftRect: CGRect(x: 560, y: 120, width: 38, height: 180)
        )
        XCTAssertGreaterThan(edgeLum, 0.18, "Warm edge light leak should noticeably illuminate the right film edge")

        // Quartz date formatter check
        let renderer = AnalogOverlayRenderer()
        XCTAssertEqual(renderer.formatQuartzDate(captureDate, format: .yyMMdd), "'26 12 26")
        XCTAssertEqual(renderer.formatQuartzDate(captureDate, format: .mmDDyy), "12 26 '26")
    }

    func testContactSheetExporterGeneratesPaginatedProofSheets() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("ContactSheetTests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)

        // Write 7 tiny synthetic JPEG photos so a 2x3 grid (6 per sheet) paginates into 2 sheets
        var inputs: [ContactSheetInput] = []
        for i in 1...7 {
            let fileURL = tempDir.appendingPathComponent("frame_\(i).jpg")
            let data = TestImageFactory.makeJPEGData(width: 300, height: 200)
            try data.write(to: fileURL)
            inputs.append(ContactSheetInput(sourceURL: fileURL, metadata: sampleExif, preset: .polaroidClassic))
        }

        let outDir = tempDir.appendingPathComponent("out", isDirectory: true)
        let exporter = ContactSheetExporter()
        let options = ContactSheetOptions(
            gridLayout: .grid2x3,
            background: .darkroomBlack,
            sheetTitle: "ROLL 01 PROOF",
            showFrameNumbers: true,
            showExifCaptions: true,
            outputWidthPixels: 1200,
            quality: 0.88
        )

        let urls = try exporter.exportContactSheets(inputs: inputs, options: options, destinationDirectory: outDir)
        XCTAssertEqual(urls.count, 2, "7 photos on a 2x3 sheet should paginate into 2 contact sheets")
        for url in urls {
            XCTAssertTrue(FileManager.default.fileExists(atPath: url.path))
            let attrs = try FileManager.default.attributesOfItem(atPath: url.path)
            XCTAssertGreaterThan((attrs[.size] as? Int) ?? 0, 10_000)
        }
    }
}
