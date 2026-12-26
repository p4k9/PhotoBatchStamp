import CoreGraphics
import CoreImage
import CoreText
import Foundation

/// Errors thrown during image loading or rendering.
public enum WatermarkCompositorError: Error, LocalizedError, Equatable, Sendable {
    case unreadableImage(URL)
    case renderFailed

    public var errorDescription: String? {
        switch self {
        case .unreadableImage(let url):
            return "Unable to load image at \(url.path)."
        case .renderFailed:
            return "Failed to render composited image into a CGImage."
        }
    }
}

/// Output bundle returned by `WatermarkCompositor.composite`.
public struct CompositeResult {
    /// Final composited `CIImage` with extent `(0, 0, canvasSize.width, canvasSize.height)`.
    public let image: CIImage
    /// Shared bottom-center anchor geometry used during compositing.
    public let geometry: StampAnchorGeometry
    /// Effective optical blend mode for `.burnedIn` (`nil` for `.borderFrame`).
    public let resolvedBlendMode: OpticalBlendMode?
    /// Formatted EXIF items rendered in the stamp.
    public let renderedExifItems: [String]
    /// Trimmed caption rendered on the left of the stamp line, if any.
    public let renderedCaption: String?
    /// Formatted EXIF capture date rendered in the center of the stamp line, if any.
    public let renderedDate: String?
    /// Exact pixel bounding rect where the stamp text was drawn, or `nil` if no stamp content existed.
    public let stampDrawnRect: CGRect?
    /// Exact pixel bounding rect of the caption slot, if drawn.
    public let captionDrawnRect: CGRect?
    /// Exact pixel bounding rect of the EXIF date slot, if drawn.
    public let dateDrawnRect: CGRect?
    /// Exact pixel bounding rect of the EXIF photo data slot, if drawn.
    public let exifDrawnRect: CGRect?
}

/// Composites Polaroid-style `.borderFrame` and full-bleed `.burnedIn` optical EXIF/caption stamps
/// using a single shared bottom-center anchor.
public final class WatermarkCompositor: @unchecked Sendable {
    private let ciContext: CIContext
    private let formatter: ExifFormatter
    private let textRenderer: StampTextRenderer
    private let adjustmentPipeline: ImageAdjustmentPipeline
    private let exifReader: ExifReader

    public init(
        ciContext: CIContext = CIContext(options: [
            .workingColorSpace: CGColorSpace(name: CGColorSpace.sRGB) as Any,
            .outputColorSpace: CGColorSpace(name: CGColorSpace.sRGB) as Any
        ]),
        formatter: ExifFormatter = ExifFormatter(),
        textRenderer: StampTextRenderer = StampTextRenderer(),
        adjustmentPipeline: ImageAdjustmentPipeline = ImageAdjustmentPipeline(),
        exifReader: ExifReader = ExifReader()
    ) {
        self.ciContext = ciContext
        self.formatter = formatter
        self.textRenderer = textRenderer
        self.adjustmentPipeline = adjustmentPipeline
        self.exifReader = exifReader
    }

    // MARK: - Public Compositing API

    /// Applies preset rotation/crop/tonal adjustments and composites the stamp onto `image`.
    public func composite(
        image: CIImage,
        metadata: ExifMetadata,
        preset: BatchEditPreset
    ) -> CompositeResult {
        let effectiveDate = preset.customDateOverride ?? metadata.captureDate
        let adjustedImage = adjustmentPipeline.apply(
            to: image,
            rotation: preset.rotation,
            crop: preset.crop,
            tonalAdjustments: preset.tonalAdjustments,
            filmFilter: preset.filmFilter,
            filmFilterIntensity: preset.filmFilterIntensity,
            filmGrainAmount: preset.filmGrainAmount,
            analogOverlays: preset.analogOverlays,
            quartzDate: preset.quartzDate,
            captureDate: effectiveDate
        )

        let exifItems = preset.showDataStamp ? formatter.items(from: metadata, preset: preset) : []
        let caption = preset.showDataStamp ? formatter.normalizedCaption(preset.captionText) : nil
        let dateText = preset.showDataStamp ? formatter.formattedDate(from: metadata, preset: preset) : nil

        // Caption, EXIF date, and EXIF photo data all share one single horizontal line.
        let geometry = StampAnchorGeometry.calculate(
            for: adjustedImage.extent.size,
            preset: preset,
            estimatedLineCount: 1
        )

        switch preset.placement {
        case .borderFrame:
            return compositeBorderFrame(
                adjustedImage: adjustedImage,
                geometry: geometry,
                exifItems: exifItems,
                caption: caption,
                dateText: dateText,
                preset: preset
            )

        case .blurMatFrame:
            return compositeBlurMatFrame(
                adjustedImage: adjustedImage,
                geometry: geometry,
                exifItems: exifItems,
                caption: caption,
                dateText: dateText,
                preset: preset
            )

        case .filmStripFrame:
            return compositeFilmStripFrame(
                adjustedImage: adjustedImage,
                geometry: geometry,
                exifItems: exifItems,
                caption: caption,
                dateText: dateText,
                preset: preset
            )

        case .museumMatFrame:
            return compositeMuseumMatFrame(
                adjustedImage: adjustedImage,
                geometry: geometry,
                exifItems: exifItems,
                caption: caption,
                dateText: dateText,
                preset: preset
            )

        case .burnedIn:
            return compositeBurnedIn(
                adjustedImage: adjustedImage,
                geometry: geometry,
                exifItems: exifItems,
                caption: caption,
                dateText: dateText,
                preset: preset
            )
        }
    }

    /// Renders an already-composited `CompositeResult` to a `CGImage` using the compositor's reused `CIContext`.
    public func renderCGImage(from result: CompositeResult) throws -> CGImage {
        let bounds = CGRect(origin: .zero, size: result.geometry.canvasSize)
        guard let cgImage = ciContext.createCGImage(result.image, from: bounds) else {
            throw WatermarkCompositorError.renderFailed
        }
        return cgImage
    }

    /// Renders an arbitrary `CIImage` to a `CGImage` using the compositor's reused `CIContext`.
    public func renderCIImage(_ image: CIImage) -> CGImage? {
        guard !image.extent.isInfinite, !image.extent.isEmpty else { return nil }
        return ciContext.createCGImage(image, from: image.extent)
    }

    /// Renders a `CIImage` + EXIF metadata + preset directly to a `CGImage`.
    public func renderCGImage(
        from image: CIImage,
        metadata: ExifMetadata,
        preset: BatchEditPreset
    ) throws -> CGImage {
        let result = composite(image: image, metadata: metadata, preset: preset)
        return try renderCGImage(from: result)
    }

    /// Renders a `CGImage` + EXIF metadata + preset directly to a `CGImage`.
    public func renderCGImage(
        from cgImage: CGImage,
        metadata: ExifMetadata,
        preset: BatchEditPreset
    ) throws -> CGImage {
        try renderCGImage(from: CIImage(cgImage: cgImage), metadata: metadata, preset: preset)
    }

    /// Convenience end-to-end helper: reads EXIF via `ImageIO`, loads oriented image, composites, and renders `CGImage`.
    public func processImage(at url: URL, preset: BatchEditPreset) throws -> CGImage {
        guard let ciImage = CIImage(contentsOf: url, options: [.applyOrientationProperty: true]) else {
            throw WatermarkCompositorError.unreadableImage(url)
        }
        let metadata = exifReader.read(from: url)
        return try renderCGImage(from: ciImage, metadata: metadata, preset: preset)
    }

    // MARK: - Luminance & Auto Optical Blend Mode

    /// Computes average Rec. 709 luminance (`0.0...1.0`) of `image` inside `region` using `CIAreaAverage`.
    public func averageLuminance(of image: CIImage, in region: CGRect) -> Double {
        let clampedRegion = region.intersection(image.extent)
        guard !clampedRegion.isEmpty,
              let filter = CIFilter(name: "CIAreaAverage") else {
            return 0.5
        }

        filter.setValue(image, forKey: kCIInputImageKey)
        filter.setValue(CIVector(cgRect: clampedRegion), forKey: kCIInputExtentKey)
        guard let outputImage = filter.outputImage else {
            return 0.5
        }

        var pixel = [UInt8](repeating: 0, count: 4)
        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        ciContext.render(
            outputImage,
            toBitmap: &pixel,
            rowBytes: 4,
            bounds: CGRect(x: 0, y: 0, width: 1, height: 1),
            format: .RGBA8,
            colorSpace: colorSpace
        )

        let r = Double(pixel[0]) / 255.0
        let g = Double(pixel[1]) / 255.0
        let b = Double(pixel[2]) / 255.0
        return 0.2126 * r + 0.7152 * g + 0.0722 * b
    }

    /// Resolves `.auto` to `.screen` (dark regions) or `.multiply` (bright regions) based on local anchor luminance.
    public func resolveBlendMode(
        for image: CIImage,
        anchorBandRect: CGRect,
        options: BurnedInOptions
    ) -> OpticalBlendMode {
        guard options.blendMode == .auto else {
            return options.blendMode
        }
        let luminance = averageLuminance(of: image, in: anchorBandRect)
        return luminance >= options.autoLuminanceThreshold ? .multiply : .screen
    }

    // MARK: - Placement Pipelines

    private func compositeBorderFrame(
        adjustedImage: CIImage,
        geometry: StampAnchorGeometry,
        exifItems: [String],
        caption: String?,
        dateText: String?,
        preset: BatchEditPreset
    ) -> CompositeResult {
        let canvasRect = CGRect(origin: .zero, size: geometry.canvasSize)
        let borderColor = ColorHexParser.parse(preset.borderFrame.borderColorHex, fallback: .white)
        let background = CIImage(color: borderColor.ciColor).cropped(to: canvasRect)

        let positionedPhoto = adjustedImage.transformed(
            by: CGAffineTransform(
                translationX: geometry.imageRect.origin.x,
                y: geometry.imageRect.origin.y
            )
        )

        var composed = positionedPhoto.composited(over: background).cropped(to: canvasRect)

        let textColor = ColorHexParser.parse(preset.textColorHex, fallback: .charcoal)
        var drawnRect: CGRect?
        var captionRect: CGRect?
        var dateRect: CGRect?
        var exifRect: CGRect?

        if let stamp = textRenderer.renderStampLayer(
            exifItems: exifItems,
            caption: caption,
            dateText: dateText,
            geometry: geometry,
            fontName: preset.fontName,
            textColor: textColor,
            alignment: preset.stampAlignment
        ) {
            composed = stamp.stampImage.composited(over: composed).cropped(to: canvasRect)
            drawnRect = stamp.drawnRect
            captionRect = stamp.captionRect
            dateRect = stamp.dateRect
            exifRect = stamp.exifRect
        }

        return CompositeResult(
            image: composed,
            geometry: geometry,
            resolvedBlendMode: nil,
            renderedExifItems: exifItems,
            renderedCaption: caption,
            renderedDate: dateText,
            stampDrawnRect: drawnRect,
            captionDrawnRect: captionRect,
            dateDrawnRect: dateRect,
            exifDrawnRect: exifRect
        )
    }

    private func compositeBlurMatFrame(
        adjustedImage: CIImage,
        geometry: StampAnchorGeometry,
        exifItems: [String],
        caption: String?,
        dateText: String?,
        preset: BatchEditPreset
    ) -> CompositeResult {
        let canvasRect = CGRect(origin: .zero, size: geometry.canvasSize)
        let opts = preset.blurMatFrame
        let outerColor = ColorHexParser.parse(opts.outerBorderColorHex, fallback: .white)
        var composed = CIImage(color: outerColor.ciColor).cropped(to: canvasRect)

        let matRect = geometry.blurMatRect ?? geometry.imageRect
        let srcWidth = max(1, adjustedImage.extent.width)
        let srcHeight = max(1, adjustedImage.extent.height)
        let referenceEdge = min(srcWidth, srcHeight)

        // 1. Softly blurred, aspect-filled photo mat layer inside `matRect`
        if matRect.width > geometry.imageRect.width || matRect.height > geometry.imageRect.height {
            let fillScale = max(matRect.width / srcWidth, matRect.height / srcHeight)
            let scaledW = srcWidth * fillScale
            let scaledH = srcHeight * fillScale
            let offsetX = matRect.midX - scaledW / 2.0
            let offsetY = matRect.midY - scaledH / 2.0

            let normalizedSource = adjustedImage.transformed(
                by: CGAffineTransform(
                    translationX: -adjustedImage.extent.origin.x,
                    y: -adjustedImage.extent.origin.y
                )
            )
            let expandedMat = normalizedSource
                .transformed(by: CGAffineTransform(scaleX: fillScale, y: fillScale))
                .transformed(by: CGAffineTransform(translationX: offsetX, y: offsetY))

            let blurRadius = max(0, referenceEdge * max(0, opts.blurRadiusRatio))
            let blurredMat: CIImage
            if blurRadius >= 0.5, let blurFilter = CIFilter(name: "CIGaussianBlur") {
                blurFilter.setValue(expandedMat.clampedToExtent(), forKey: kCIInputImageKey)
                blurFilter.setValue(blurRadius, forKey: kCIInputRadiusKey)
                blurredMat = (blurFilter.outputImage ?? expandedMat).cropped(to: matRect)
            } else {
                blurredMat = expandedMat.cropped(to: matRect)
            }

            composed = blurredMat.composited(over: composed).cropped(to: canvasRect)
        }

        // 2. Crisp inner keyline frame separating the sharp photo from the blurred photo mat
        let keylineWidth = max(0, (referenceEdge * max(0, opts.keylineWidthRatio)).rounded())
        if keylineWidth > 0 {
            let keylineRect = geometry.imageRect
                .insetBy(dx: -keylineWidth, dy: -keylineWidth)
                .intersection(matRect)
            if !keylineRect.isEmpty {
                let keylineColor = ColorHexParser.parse(opts.keylineColorHex, fallback: RGBAColor(red: 0.90, green: 0.89, blue: 0.86, alpha: 1.0))
                let keylineImage = CIImage(color: keylineColor.ciColor).cropped(to: keylineRect)
                composed = keylineImage.composited(over: composed).cropped(to: canvasRect)
            }
        }

        // 3. Crisp edited source photo centered inside the keyline
        let positionedPhoto = adjustedImage.transformed(
            by: CGAffineTransform(
                translationX: geometry.imageRect.origin.x - adjustedImage.extent.origin.x,
                y: geometry.imageRect.origin.y - adjustedImage.extent.origin.y
            )
        )
        composed = positionedPhoto.composited(over: composed).cropped(to: canvasRect)

        // 4. Optional data stamp in the bottom outer border band
        let textColor = ColorHexParser.parse(preset.textColorHex, fallback: .charcoal)
        var drawnRect: CGRect?
        var captionRect: CGRect?
        var dateRect: CGRect?
        var exifRect: CGRect?

        if let stamp = textRenderer.renderStampLayer(
            exifItems: exifItems,
            caption: caption,
            dateText: dateText,
            geometry: geometry,
            fontName: preset.fontName,
            textColor: textColor,
            alignment: preset.stampAlignment
        ) {
            composed = stamp.stampImage.composited(over: composed).cropped(to: canvasRect)
            drawnRect = stamp.drawnRect
            captionRect = stamp.captionRect
            dateRect = stamp.dateRect
            exifRect = stamp.exifRect
        }

        return CompositeResult(
            image: composed,
            geometry: geometry,
            resolvedBlendMode: nil,
            renderedExifItems: exifItems,
            renderedCaption: caption,
            renderedDate: dateText,
            stampDrawnRect: drawnRect,
            captionDrawnRect: captionRect,
            dateDrawnRect: dateRect,
            exifDrawnRect: exifRect
        )
    }

    private func compositeFilmStripFrame(
        adjustedImage: CIImage,
        geometry: StampAnchorGeometry,
        exifItems: [String],
        caption: String?,
        dateText: String?,
        preset: BatchEditPreset
    ) -> CompositeResult {
        let canvasRect = CGRect(origin: .zero, size: geometry.canvasSize)
        let opts = preset.filmStripFrame
        let baseColor = ColorHexParser.parse(opts.filmBaseColorHex, fallback: RGBAColor(red: 0.067, green: 0.067, blue: 0.075, alpha: 1.0))
        var composed = CIImage(color: baseColor.ciColor).cropped(to: canvasRect)

        // Position crisp edited photograph in the celluloid frame gate
        let positionedPhoto = adjustedImage.transformed(
            by: CGAffineTransform(
                translationX: geometry.imageRect.origin.x - adjustedImage.extent.origin.x,
                y: geometry.imageRect.origin.y - adjustedImage.extent.origin.y
            )
        )
        composed = positionedPhoto.composited(over: composed).cropped(to: canvasRect)

        // Overlay 35mm sprocket perforations & glowing amber film rebate edge markings
        if let filmOverlay = renderFilmStripChrome(geometry: geometry, preset: preset) {
            composed = filmOverlay.composited(over: composed).cropped(to: canvasRect)
        }

        // Optional user data stamp in the bottom rebate band
        let textColor = ColorHexParser.parse(preset.textColorHex, fallback: RGBAColor(red: 0.95, green: 0.66, blue: 0.23, alpha: 1.0))
        var drawnRect: CGRect?
        var captionRect: CGRect?
        var dateRect: CGRect?
        var exifRect: CGRect?

        if let stamp = textRenderer.renderStampLayer(
            exifItems: exifItems,
            caption: caption,
            dateText: dateText,
            geometry: geometry,
            fontName: preset.fontName,
            textColor: textColor,
            alignment: preset.stampAlignment
        ) {
            composed = stamp.stampImage.composited(over: composed).cropped(to: canvasRect)
            drawnRect = stamp.drawnRect
            captionRect = stamp.captionRect
            dateRect = stamp.dateRect
            exifRect = stamp.exifRect
        }

        return CompositeResult(
            image: composed,
            geometry: geometry,
            resolvedBlendMode: nil,
            renderedExifItems: exifItems,
            renderedCaption: caption,
            renderedDate: dateText,
            stampDrawnRect: drawnRect,
            captionDrawnRect: captionRect,
            dateDrawnRect: dateRect,
            exifDrawnRect: exifRect
        )
    }

    private func compositeMuseumMatFrame(
        adjustedImage: CIImage,
        geometry: StampAnchorGeometry,
        exifItems: [String],
        caption: String?,
        dateText: String?,
        preset: BatchEditPreset
    ) -> CompositeResult {
        let canvasRect = CGRect(origin: .zero, size: geometry.canvasSize)
        let opts = preset.museumMatFrame
        let matColor = ColorHexParser.parse(opts.matColorHex, fallback: RGBAColor(red: 0.965, green: 0.957, blue: 0.937, alpha: 1.0))
        var composed = CIImage(color: matColor.ciColor).cropped(to: canvasRect)

        // 1. Render double-bevel museum mat board layers beneath photo
        if let matBoardLayer = renderMuseumMatBevelBase(geometry: geometry, options: opts) {
            composed = matBoardLayer.composited(over: composed).cropped(to: canvasRect)
        }

        // 2. Mount the sharp edited photograph inside the bevel window
        let positionedPhoto = adjustedImage.transformed(
            by: CGAffineTransform(
                translationX: geometry.imageRect.origin.x - adjustedImage.extent.origin.x,
                y: geometry.imageRect.origin.y - adjustedImage.extent.origin.y
            )
        )
        composed = positionedPhoto.composited(over: composed).cropped(to: canvasRect)

        // 3. Cast soft recessed inner shadow from the mat cut edge onto the top/left edges of the mounted print
        if opts.recessShadowStrength > 1e-3,
           let innerShadow = renderMuseumInnerRecessShadow(geometry: geometry, strength: opts.recessShadowStrength) {
            composed = innerShadow.composited(over: composed).cropped(to: canvasRect)
        }

        // 4. Optional gallery plate stamp in the bottom archival mat
        let textColor = ColorHexParser.parse(preset.textColorHex, fallback: .charcoal)
        var drawnRect: CGRect?
        var captionRect: CGRect?
        var dateRect: CGRect?
        var exifRect: CGRect?

        if let stamp = textRenderer.renderStampLayer(
            exifItems: exifItems,
            caption: caption,
            dateText: dateText,
            geometry: geometry,
            fontName: preset.fontName,
            textColor: textColor,
            alignment: preset.stampAlignment
        ) {
            composed = stamp.stampImage.composited(over: composed).cropped(to: canvasRect)
            drawnRect = stamp.drawnRect
            captionRect = stamp.captionRect
            dateRect = stamp.dateRect
            exifRect = stamp.exifRect
        }

        return CompositeResult(
            image: composed,
            geometry: geometry,
            resolvedBlendMode: nil,
            renderedExifItems: exifItems,
            renderedCaption: caption,
            renderedDate: dateText,
            stampDrawnRect: drawnRect,
            captionDrawnRect: captionRect,
            dateDrawnRect: dateRect,
            exifDrawnRect: exifRect
        )
    }

    // MARK: - 35mm Film Strip & Museum Mat CoreGraphics Helpers

    private func renderFilmStripChrome(geometry: StampAnchorGeometry, preset: BatchEditPreset) -> CIImage? {
        let w = max(1, Int(geometry.canvasSize.width.rounded()))
        let h = max(1, Int(geometry.canvasSize.height.rounded()))
        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil,
            width: w,
            height: h,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return nil
        }

        ctx.clear(CGRect(x: 0, y: 0, width: w, height: h))
        ctx.setAllowsAntialiasing(true)
        ctx.setShouldAntialias(true)

        let opts = preset.filmStripFrame
        let imgRect = geometry.imageRect
        let railH = imgRect.minY
        let topRailY = imgRect.maxY

        // Subtle crisp gate highlight around the photo window
        ctx.setStrokeColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.08))
        ctx.setLineWidth(max(1.0, railH * 0.015))
        ctx.stroke(imgRect.insetBy(dx: -0.5, dy: -0.5))

        // 1. Authentic 35mm sprocket perforations on top & bottom rails
        if opts.showSprockets {
            let holeH = max(8.0, railH * 0.44)
            let holeW = holeH * 0.72
            let pitch = holeW * 1.95
            let cornerR = max(2.0, holeW * 0.22)

            let bottomHoleY = railH * 0.14
            let topHoleY = topRailY + railH - bottomHoleY - holeH

            let totalPitchWidth = geometry.canvasSize.width
            let count = max(4, Int(floor(totalPitchWidth / pitch)))
            let startX = (totalPitchWidth - (CGFloat(count - 1) * pitch + holeW)) * 0.5

            for i in 0..<count {
                let hx = startX + CGFloat(i) * pitch
                for hy in [bottomHoleY, topHoleY] {
                    let holeRect = CGRect(x: hx, y: hy, width: holeW, height: holeH)
                    let path = CGPath(roundedRect: holeRect, cornerWidth: cornerR, cornerHeight: cornerR, transform: nil)
                    // Backlit light-table translucent white perforation with crisp recessed rim
                    ctx.setFillColor(CGColor(srgbRed: 0.94, green: 0.93, blue: 0.90, alpha: 0.96))
                    ctx.addPath(path)
                    ctx.fillPath()

                    ctx.setStrokeColor(CGColor(srgbRed: 0.0, green: 0.0, blue: 0.0, alpha: 0.42))
                    ctx.setLineWidth(max(1.0, holeW * 0.05))
                    ctx.addPath(path)
                    ctx.strokePath()
                }
            }
        }

        // 2. Film stock edge rebate imprint & frame counter numbers
        if opts.showEdgeMarkings {
            let markColor = ColorHexParser.parse(opts.markingColorHex, fallback: RGBAColor(red: 0.95, green: 0.66, blue: 0.23, alpha: 1.0))
            let markFontSize = max(8.0, (railH * 0.20).rounded())
            let font = textRenderer.resolveFont(named: "Menlo-Bold", size: markFontSize)

            let stockLabel = filmRebateName(for: preset.filmFilter)
            let frameNum = max(1, opts.frameNumber)
            let topLeftText = "▸  \(frameNum)   \(stockLabel)"
            let topRightText = "\(frameNum)A  ▸"
            let topBaselineY = topRailY + railH * 0.10

            drawCoreTextLine(topLeftText, font: font, color: markColor.cgColor, at: CGPoint(x: imgRect.minX + 4, y: topBaselineY), in: ctx)

            let rightAttr = NSAttributedString(string: topRightText, attributes: [
                NSAttributedString.Key(kCTFontAttributeName as String): font,
                NSAttributedString.Key(kCTForegroundColorAttributeName as String): markColor.cgColor
            ])
            let rightLine = CTLineCreateWithAttributedString(rightAttr)
            let rightW = CGFloat(CTLineGetTypographicBounds(rightLine, nil, nil, nil))
            ctx.textMatrix = .identity
            ctx.textPosition = CGPoint(x: max(imgRect.minX, imgRect.maxX - rightW - 4), y: topBaselineY)
            CTLineDraw(rightLine, ctx)

            // Bottom subtle frame index when user data stamp is hidden
            if !preset.showDataStamp {
                let bottomText = "\(frameNum)   •   \(stockLabel)   •   \(frameNum)A"
                let botAttr = NSAttributedString(string: bottomText, attributes: [
                    NSAttributedString.Key(kCTFontAttributeName as String): font,
                    NSAttributedString.Key(kCTForegroundColorAttributeName as String): markColor.cgColor
                ])
                let botLine = CTLineCreateWithAttributedString(botAttr)
                let botW = CGFloat(CTLineGetTypographicBounds(botLine, nil, nil, nil))
                let botBaselineY = railH * 0.68
                ctx.textMatrix = .identity
                ctx.textPosition = CGPoint(x: (geometry.canvasSize.width - botW) * 0.5, y: botBaselineY)
                CTLineDraw(botLine, ctx)
            }
        }

        guard let cg = ctx.makeImage() else { return nil }
        return CIImage(cgImage: cg)
    }

    private func filmRebateName(for filter: FilmStyleFilter) -> String {
        switch filter {
        case .none: return "SAFETY FILM 400"
        case .fujiClassicChrome: return "FUJIFILM CLASSIC CHROME"
        case .fujiClassicNeg: return "FUJIFILM SUPERIA CLASSIC NEG"
        case .fujiVelvia: return "FUJICHROME VELVIA 50"
        case .fujiProvia: return "FUJICHROME PROVIA 100F"
        case .fujiAstia: return "FUJICHROME ASTIA 100F"
        case .fujiProNegHi: return "FUJIFILM PRO 400H"
        case .fujiEterna: return "FUJIFILM ETERNA 500T"
        case .fujiAcros: return "FUJIFILM NEOPAN ACROS 100"
        case .fujiNostalgicNeg: return "FUJIFILM NOSTALGIC NEG"
        case .fujiRealaAce: return "FUJIFILM REALA ACE 100"
        case .kodakGold200: return "KODAK GOLD 200"
        case .ultramax400: return "KODAK ULTRAMAX 400"
        case .portra400: return "KODAK PORTRA 400"
        case .portra800: return "KODAK PORTRA 800"
        case .triX400: return "KODAK TRI-X 400"
        case .ektachromeE100: return "KODAK EKTACHROME E100"
        case .cinestill800T: return "CINESTILL 800T"
        case .ilfordHP5: return "ILFORD HP5 PLUS 400"
        case .caffenol: return "CAFFENOL-C HAND DEVELOPED"
        }
    }

    private func drawCoreTextLine(_ text: String, font: CTFont, color: CGColor, at origin: CGPoint, in ctx: CGContext) {
        let attr = NSAttributedString(string: text, attributes: [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): color
        ])
        let line = CTLineCreateWithAttributedString(attr)
        ctx.textMatrix = .identity
        ctx.textPosition = origin
        CTLineDraw(line, ctx)
    }

    private func renderMuseumMatBevelBase(geometry: StampAnchorGeometry, options: MuseumMatFrameOptions) -> CIImage? {
        let w = max(1, Int(geometry.canvasSize.width.rounded()))
        let h = max(1, Int(geometry.canvasSize.height.rounded()))
        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil,
            width: w,
            height: h,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return nil
        }

        ctx.clear(CGRect(x: 0, y: 0, width: w, height: h))
        let bevelRect = geometry.blurMatRect ?? geometry.imageRect
        let bevelColor = ColorHexParser.parse(options.bevelColorHex, fallback: RGBAColor(red: 0.875, green: 0.85, blue: 0.80, alpha: 1.0))

        // Fill inner double-bevel mat layer
        ctx.setFillColor(bevelColor.cgColor)
        ctx.fill(bevelRect)

        // Subtle outer 45-degree bevel cut lines (shadow on top/left, bright paper catch-light on bottom/right)
        let strokeW = max(1.0, min(bevelRect.width, bevelRect.height) * 0.0022)
        ctx.setLineWidth(strokeW)

        // Top & left cut shadow
        ctx.setStrokeColor(CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.16))
        ctx.beginPath()
        ctx.move(to: CGPoint(x: bevelRect.minX, y: bevelRect.minY))
        ctx.addLine(to: CGPoint(x: bevelRect.minX, y: bevelRect.maxY))
        ctx.addLine(to: CGPoint(x: bevelRect.maxX, y: bevelRect.maxY))
        ctx.strokePath()

        // Bottom & right bevel paper highlight
        ctx.setStrokeColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.72))
        ctx.beginPath()
        ctx.move(to: CGPoint(x: bevelRect.minX, y: bevelRect.minY))
        ctx.addLine(to: CGPoint(x: bevelRect.maxX, y: bevelRect.minY))
        ctx.addLine(to: CGPoint(x: bevelRect.maxX, y: bevelRect.maxY))
        ctx.strokePath()

        guard let cg = ctx.makeImage() else { return nil }
        return CIImage(cgImage: cg)
    }

    private func renderMuseumInnerRecessShadow(geometry: StampAnchorGeometry, strength: Double) -> CIImage? {
        let w = max(1, Int(geometry.canvasSize.width.rounded()))
        let h = max(1, Int(geometry.canvasSize.height.rounded()))
        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil,
            width: w,
            height: h,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return nil
        }

        ctx.clear(CGRect(x: 0, y: 0, width: w, height: h))
        let imgRect = geometry.imageRect
        let clamped = CGFloat(max(0.0, min(1.0, strength)))
        let shadowDepth = max(3.0, min(imgRect.width, imgRect.height) * 0.016)

        ctx.saveGState()
        ctx.clip(to: imgRect)

        let colorsTopLeft = [
            CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.38 * clamped),
            CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.0)
        ] as CFArray
        let colorsBotRight = [
            CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.14 * clamped),
            CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.0)
        ] as CFArray

        if let gradTL = CGGradient(colorsSpace: colorSpace, colors: colorsTopLeft, locations: [0, 1]),
           let gradBR = CGGradient(colorsSpace: colorSpace, colors: colorsBotRight, locations: [0, 1]) {
            // Top inner shadow (overhead gallery light)
            ctx.drawLinearGradient(
                gradTL,
                start: CGPoint(x: imgRect.midX, y: imgRect.maxY),
                end: CGPoint(x: imgRect.midX, y: imgRect.maxY - shadowDepth * 1.25),
                options: []
            )
            // Left inner shadow
            ctx.drawLinearGradient(
                gradTL,
                start: CGPoint(x: imgRect.minX, y: imgRect.midY),
                end: CGPoint(x: imgRect.minX + shadowDepth, y: imgRect.midY),
                options: []
            )
            // Subtle bottom & right ambient occlusion
            ctx.drawLinearGradient(
                gradBR,
                start: CGPoint(x: imgRect.midX, y: imgRect.minY),
                end: CGPoint(x: imgRect.midX, y: imgRect.minY + shadowDepth * 0.6),
                options: []
            )
            ctx.drawLinearGradient(
                gradBR,
                start: CGPoint(x: imgRect.maxX, y: imgRect.midY),
                end: CGPoint(x: imgRect.maxX - shadowDepth * 0.6, y: imgRect.midY),
                options: []
            )
        }
        ctx.restoreGState()

        // Hairline inner window bevel stroke around the print edge
        ctx.setStrokeColor(CGColor(srgbRed: 0.15, green: 0.14, blue: 0.12, alpha: 0.25 * clamped))
        ctx.setLineWidth(max(1.0, shadowDepth * 0.12))
        ctx.stroke(imgRect)

        guard let cg = ctx.makeImage() else { return nil }
        return CIImage(cgImage: cg)
    }

    private func compositeBurnedIn(
        adjustedImage: CIImage,
        geometry: StampAnchorGeometry,
        exifItems: [String],
        caption: String?,
        dateText: String?,
        preset: BatchEditPreset
    ) -> CompositeResult {
        let canvasRect = CGRect(origin: .zero, size: geometry.canvasSize)
        let options = preset.burnedIn
        let resolvedMode = resolveBlendMode(
            for: adjustedImage,
            anchorBandRect: geometry.anchorBandRect,
            options: options
        )

        let configuredColor = ColorHexParser.parse(preset.textColorHex, fallback: .white)
        let effectiveColor = effectiveBurnedInColor(
            configuredColor: configuredColor,
            requestedMode: options.blendMode,
            resolvedMode: resolvedMode
        )

        guard let stamp = textRenderer.renderStampLayer(
            exifItems: exifItems,
            caption: caption,
            dateText: dateText,
            geometry: geometry,
            fontName: preset.fontName,
            textColor: effectiveColor,
            alignment: preset.stampAlignment
        ) else {
            return CompositeResult(
                image: adjustedImage.cropped(to: canvasRect),
                geometry: geometry,
                resolvedBlendMode: resolvedMode,
                renderedExifItems: exifItems,
                renderedCaption: caption,
                renderedDate: dateText,
                stampDrawnRect: nil,
                captionDrawnRect: nil,
                dateDrawnRect: nil,
                exifDrawnRect: nil
            )
        }

        let masterOpacity = max(0, min(1, options.opacity))
        let sharpLayer = scaleAlpha(of: stamp.stampImage, by: masterOpacity)

        let referenceEdge = min(geometry.canvasSize.width, geometry.canvasSize.height)
        let glowRadius = referenceEdge * max(0, options.glowRadiusRatio)
        let glowOpacity = max(0, min(1, options.glowOpacity)) * masterOpacity

        let opticalStampLayer: CIImage
        if glowRadius >= 0.5, glowOpacity > 1e-4 {
            let glowLayer = makeGlowLayer(
                from: stamp.stampImage,
                radius: glowRadius,
                opacity: glowOpacity,
                canvasRect: canvasRect
            )
            opticalStampLayer = sharpLayer.composited(over: glowLayer).cropped(to: canvasRect)
        } else {
            opticalStampLayer = sharpLayer.cropped(to: canvasRect)
        }

        let blended = applyOpticalBlend(
            mode: resolvedMode,
            foreground: opticalStampLayer,
            background: adjustedImage,
            canvasRect: canvasRect
        ).cropped(to: canvasRect)

        return CompositeResult(
            image: blended,
            geometry: geometry,
            resolvedBlendMode: resolvedMode,
            renderedExifItems: exifItems,
            renderedCaption: caption,
            renderedDate: dateText,
            stampDrawnRect: stamp.drawnRect,
            captionDrawnRect: stamp.captionRect,
            dateDrawnRect: stamp.dateRect,
            exifDrawnRect: stamp.exifRect
        )
    }

    // MARK: - CoreImage Optical Helpers

    private func effectiveBurnedInColor(
        configuredColor: RGBAColor,
        requestedMode: OpticalBlendMode,
        resolvedMode: OpticalBlendMode
    ) -> RGBAColor {
        // Honor exact user color whenever an explicit blend mode is selected.
        guard requestedMode == .auto else {
            return configuredColor
        }
        // In .auto mode, guarantee ink polarity matches the resolved optical blend mode.
        switch resolvedMode {
        case .multiply:
            return configuredColor.relativeLuminance > 0.5
                ? RGBAColor(red: 0.12, green: 0.12, blue: 0.12, alpha: configuredColor.alpha)
                : configuredColor
        case .screen, .addition, .auto:
            return configuredColor.relativeLuminance < 0.5
                ? RGBAColor(red: 0.96, green: 0.95, blue: 0.92, alpha: configuredColor.alpha)
                : configuredColor
        }
    }

    private func makeGlowLayer(
        from stampLayer: CIImage,
        radius: CGFloat,
        opacity: CGFloat,
        canvasRect: CGRect
    ) -> CIImage {
        let blurred: CIImage
        if let blur = CIFilter(name: "CIGaussianBlur") {
            blur.setValue(stampLayer, forKey: kCIInputImageKey)
            blur.setValue(radius, forKey: kCIInputRadiusKey)
            blurred = (blur.outputImage ?? stampLayer).cropped(to: canvasRect)
        } else {
            blurred = stampLayer
        }
        return scaleAlpha(of: blurred, by: opacity).cropped(to: canvasRect)
    }

    private func scaleAlpha(of image: CIImage, by factor: CGFloat) -> CIImage {
        guard abs(factor - 1.0) > 1e-4,
              let matrix = CIFilter(name: "CIColorMatrix") else {
            return image
        }
        matrix.setValue(image, forKey: kCIInputImageKey)
        matrix.setValue(CIVector(x: 1, y: 0, z: 0, w: 0), forKey: "inputRVector")
        matrix.setValue(CIVector(x: 0, y: 1, z: 0, w: 0), forKey: "inputGVector")
        matrix.setValue(CIVector(x: 0, y: 0, z: 1, w: 0), forKey: "inputBVector")
        matrix.setValue(CIVector(x: 0, y: 0, z: 0, w: factor), forKey: "inputAVector")
        return matrix.outputImage ?? image
    }

    private func applyOpticalBlend(
        mode: OpticalBlendMode,
        foreground: CIImage,
        background: CIImage,
        canvasRect: CGRect
    ) -> CIImage {
        let filterName: String
        let preparedForeground: CIImage

        switch mode {
        case .screen, .auto:
            filterName = "CIScreenBlendMode"
            preparedForeground = foreground
        case .addition:
            filterName = "CIAdditionCompositing"
            preparedForeground = foreground
        case .multiply:
            filterName = "CIMultiplyCompositing"
            // CIMultiplyCompositing multiplies channels directly (S * D), so transparent
            // foreground pixels (0,0,0,0) must be composited over opaque white (1,1,1,1)
            // to leave non-stamp background pixels untouched.
            let whiteCanvas = CIImage(color: CIColor.white).cropped(to: canvasRect)
            preparedForeground = foreground.composited(over: whiteCanvas).cropped(to: canvasRect)
        }

        guard let filter = CIFilter(name: filterName) else {
            return preparedForeground.composited(over: background)
        }
        filter.setValue(preparedForeground, forKey: kCIInputImageKey)
        filter.setValue(background, forKey: kCIInputBackgroundImageKey)
        return filter.outputImage ?? preparedForeground.composited(over: background)
    }
}
