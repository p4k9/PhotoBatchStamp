import CoreGraphics
import CoreImage
import CoreText
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Single frame entry passed to `ContactSheetExporter`.
public struct ContactSheetInput: Sendable {
    public let sourceURL: URL
    public let metadata: ExifMetadata
    public let preset: BatchEditPreset

    public init(sourceURL: URL, metadata: ExifMetadata, preset: BatchEditPreset) {
        self.sourceURL = sourceURL
        self.metadata = metadata
        self.preset = preset
    }
}

public enum ContactSheetExportError: Error, LocalizedError, Sendable {
    case noPhotos
    case failedToCreateCanvas
    case failedToWriteImage(URL)

    public var errorDescription: String? {
        switch self {
        case .noPhotos: return "No photos available to generate a contact sheet."
        case .failedToCreateCanvas: return "Failed to allocate contact sheet drawing context."
        case .failedToWriteImage(let url): return "Failed to save contact sheet at \(url.path)."
        }
    }
}

/// Renders one or more high-resolution darkroom proof contact sheets (`2×3`, `3×3`, `3×4`, or `4×5`)
/// with frame counter numbers and EXIF metadata captions beneath each frame.
public final class ContactSheetExporter: @unchecked Sendable {
    private let ciContext: CIContext
    private let adjustmentPipeline: ImageAdjustmentPipeline
    private let formatter: ExifFormatter
    private let textRenderer: StampTextRenderer

    public init(
        ciContext: CIContext = CIContext(options: [
            .workingColorSpace: CGColorSpace(name: CGColorSpace.sRGB) as Any,
            .outputColorSpace: CGColorSpace(name: CGColorSpace.sRGB) as Any
        ]),
        adjustmentPipeline: ImageAdjustmentPipeline = ImageAdjustmentPipeline(),
        formatter: ExifFormatter = ExifFormatter(),
        textRenderer: StampTextRenderer = StampTextRenderer()
    ) {
        self.ciContext = ciContext
        self.adjustmentPipeline = adjustmentPipeline
        self.formatter = formatter
        self.textRenderer = textRenderer
    }

    /// Exports one or more paginated JPEG contact sheets into `destinationDirectory`, returning their file URLs.
    public func exportContactSheets(
        inputs: [ContactSheetInput],
        options: ContactSheetOptions,
        destinationDirectory: URL
    ) throws -> [URL] {
        guard !inputs.isEmpty else {
            throw ContactSheetExportError.noPhotos
        }
        try FileManager.default.createDirectory(at: destinationDirectory, withIntermediateDirectories: true)

        let perSheet = max(1, options.gridLayout.framesPerSheet)
        let sheetCount = Int(ceil(Double(inputs.count) / Double(perSheet)))
        var exportedURLs: [URL] = []

        for sheetIndex in 0..<sheetCount {
            let start = sheetIndex * perSheet
            let end = min(inputs.count, start + perSheet)
            let slice = Array(inputs[start..<end])

            let cgSheet = try renderSheet(
                inputs: slice,
                startingFrameIndex: start + 1,
                sheetNumber: sheetIndex + 1,
                totalSheets: sheetCount,
                options: options
            )

            let fileName = sheetCount == 1
                ? "ContactSheet.jpg"
                : String(format: "ContactSheet_%02d.jpg", sheetIndex + 1)
            let destURL = uniqueURL(in: destinationDirectory, fileName: fileName)
            try writeJPEG(cgSheet, to: destURL, quality: options.quality)
            exportedURLs.append(destURL)
        }

        return exportedURLs
    }

    /// Renders a single contact sheet `CGImage` for the given page slice (up to `gridLayout.framesPerSheet` photos).
    public func renderSheet(
        inputs: [ContactSheetInput],
        startingFrameIndex: Int = 1,
        sheetNumber: Int = 1,
        totalSheets: Int = 1,
        options: ContactSheetOptions
    ) throws -> CGImage {
        let canvasW = max(900, options.outputWidthPixels)
        let canvasH = Int((Double(canvasW) * 1.25).rounded()) // 4:5 darkroom proof paper proportion
        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()

        guard let ctx = CGContext(
            data: nil,
            width: canvasW,
            height: canvasH,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            throw ContactSheetExportError.failedToCreateCanvas
        }

        ctx.setAllowsAntialiasing(true)
        ctx.setShouldAntialias(true)
        ctx.interpolationQuality = .high

        let isDark = (options.background == .darkroomBlack)
        let bgColor = isDark
            ? CGColor(srgbRed: 0.055, green: 0.058, blue: 0.068, alpha: 1.0)
            : CGColor(srgbRed: 0.968, green: 0.962, blue: 0.948, alpha: 1.0)
        let primaryInk = isDark
            ? CGColor(srgbRed: 0.93, green: 0.92, blue: 0.90, alpha: 1.0)
            : CGColor(srgbRed: 0.12, green: 0.12, blue: 0.12, alpha: 1.0)
        let accentInk = isDark
            ? CGColor(srgbRed: 0.96, green: 0.67, blue: 0.24, alpha: 1.0)
            : CGColor(srgbRed: 0.68, green: 0.36, blue: 0.06, alpha: 1.0)
        let mutedInk = isDark
            ? CGColor(srgbRed: 0.62, green: 0.63, blue: 0.66, alpha: 1.0)
            : CGColor(srgbRed: 0.44, green: 0.43, blue: 0.41, alpha: 1.0)
        let frameBorderInk = isDark
            ? CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.12)
            : CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.14)

        let fw = CGFloat(canvasW)
        let fh = CGFloat(canvasH)
        ctx.setFillColor(bgColor)
        ctx.fill(CGRect(x: 0, y: 0, width: fw, height: fh))

        let margin = (fw * 0.055).rounded()
        let headerH = (fh * 0.065).rounded()

        // Header bar (CoreGraphics bottom-left origin: top sits near `fh - margin`)
        let titleFont = textRenderer.resolveFont(named: "Menlo-Bold", size: max(18, (fw * 0.0145).rounded()))
        let metaFont = textRenderer.resolveFont(named: "Menlo-Regular", size: max(12, (fw * 0.0095).rounded()))

        let cleanTitle = options.sheetTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? "CONTACT SHEET"
            : options.sheetTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        let headerBaselineY = fh - margin - headerH * 0.45
        drawText(cleanTitle, font: titleFont, color: accentInk, at: CGPoint(x: margin, y: headerBaselineY), in: ctx)

        let pageBadge = totalSheets > 1 ? "SHEET \(sheetNumber)/\(totalSheets)  •  " : ""
        let stockName = inputs.first.map { $0.preset.filmFilter != .none ? $0.preset.filmFilter.displayName.uppercased() : "DIGITAL PROOF" } ?? "PROOF"
        let rightHeader = "\(pageBadge)\(inputs.count) FRAMES  •  \(stockName)"
        drawRightAlignedText(rightHeader, font: metaFont, color: mutedInk, rightX: fw - margin, baselineY: headerBaselineY, in: ctx)

        let ruleY = fh - margin - headerH * 0.85
        ctx.setStrokeColor(frameBorderInk)
        ctx.setLineWidth(max(1.0, fw * 0.0008))
        ctx.beginPath()
        ctx.move(to: CGPoint(x: margin, y: ruleY))
        ctx.addLine(to: CGPoint(x: fw - margin, y: ruleY))
        ctx.strokePath()

        // Grid geometry
        let cols = options.gridLayout.columns
        let rows = options.gridLayout.rows
        let gridTopY = ruleY - margin * 0.45
        let gridBottomY = margin
        let gridRect = CGRect(
            x: margin,
            y: gridBottomY,
            width: fw - margin * 2.0,
            height: max(100, gridTopY - gridBottomY)
        )

        let colGap = (fw * 0.028).rounded()
        let rowGap = (fh * 0.026).rounded()
        let cellW = (gridRect.width - colGap * CGFloat(cols - 1)) / CGFloat(cols)
        let cellH = (gridRect.height - rowGap * CGFloat(rows - 1)) / CGFloat(rows)

        let numberFont = textRenderer.resolveFont(named: "Menlo-Bold", size: max(11, (cellW * 0.032).rounded()))
        let captionFont = textRenderer.resolveFont(named: "Menlo-Regular", size: max(10, (cellW * 0.028).rounded()))
        let labelTopH: CGFloat = options.showFrameNumbers ? max(16, cellH * 0.085) : 0
        let labelBotH: CGFloat = options.showExifCaptions ? max(16, cellH * 0.09) : 0

        for (idx, entry) in inputs.enumerated() {
            let col = idx % cols
            let row = idx / cols
            guard row < rows else { break }

            let cellX = gridRect.minX + CGFloat(col) * (cellW + colGap)
            let cellTopY = gridRect.maxY - CGFloat(row) * (cellH + rowGap)
            let cellY = cellTopY - cellH

            let photoSlot = CGRect(
                x: cellX,
                y: cellY + labelBotH,
                width: cellW,
                height: max(20, cellH - labelTopH - labelBotH)
            )

            // Frame number above photo cell
            if options.showFrameNumbers {
                let frameTag = String(format: "%02dA", startingFrameIndex + idx)
                drawText(
                    frameTag,
                    font: numberFont,
                    color: accentInk,
                    at: CGPoint(x: photoSlot.minX, y: photoSlot.maxY + labelTopH * 0.28),
                    in: ctx
                )
                drawRightAlignedText(
                    entry.sourceURL.deletingPathExtension().lastPathComponent,
                    font: captionFont,
                    color: mutedInk,
                    rightX: photoSlot.maxX,
                    baselineY: photoSlot.maxY + labelTopH * 0.28,
                    in: ctx
                )
            }

            // Load, process with darkroom edits, and draw aspect-fitted frame
            if let renderedThumb = renderProcessedFrame(for: entry, maxPixelEdge: max(photoSlot.width, photoSlot.height) * 1.15) {
                let fitRect = aspectFitRect(
                    imageSize: CGSize(width: renderedThumb.width, height: renderedThumb.height),
                    in: photoSlot
                )
                ctx.draw(renderedThumb, in: fitRect)
                ctx.setStrokeColor(frameBorderInk)
                ctx.setLineWidth(max(1.0, fw * 0.0006))
                ctx.stroke(fitRect)
            }

            // EXIF caption beneath photo cell
            if options.showExifCaptions {
                let exifTokens = formatter.items(from: entry.metadata, preset: entry.preset)
                let exifStr = exifTokens.isEmpty ? "NO EXIF" : exifTokens.joined(separator: "  ")
                drawCenteredText(
                    exifStr,
                    font: captionFont,
                    color: primaryInk,
                    centerX: photoSlot.midX,
                    baselineY: cellY + labelBotH * 0.28,
                    in: ctx
                )
            }
        }

        guard let finalCG = ctx.makeImage() else {
            throw ContactSheetExportError.failedToCreateCanvas
        }
        return finalCG
    }

    // MARK: - Helpers

    private func renderProcessedFrame(for entry: ContactSheetInput, maxPixelEdge: CGFloat) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(entry.sourceURL as CFURL, nil) else {
            return nil
        }
        let thumbOpts: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: Int(max(240, maxPixelEdge.rounded()))
        ]
        guard let thumbCG = CGImageSourceCreateThumbnailAtIndex(source, 0, thumbOpts as CFDictionary) else {
            return nil
        }
        let ci = CIImage(cgImage: thumbCG)
        let effectiveDate = entry.preset.customDateOverride ?? entry.metadata.captureDate
        let processed = adjustmentPipeline.apply(
            to: ci,
            rotation: entry.preset.rotation,
            crop: entry.preset.crop,
            tonalAdjustments: entry.preset.tonalAdjustments,
            filmFilter: entry.preset.filmFilter,
            filmFilterIntensity: entry.preset.filmFilterIntensity,
            filmGrainAmount: entry.preset.filmGrainAmount,
            analogOverlays: entry.preset.analogOverlays,
            quartzDate: entry.preset.quartzDate,
            captureDate: effectiveDate
        )
        return ciContext.createCGImage(processed, from: processed.extent)
    }

    private func aspectFitRect(imageSize: CGSize, in bounds: CGRect) -> CGRect {
        guard imageSize.width > 0, imageSize.height > 0 else { return bounds }
        let scale = min(bounds.width / imageSize.width, bounds.height / imageSize.height)
        let w = imageSize.width * scale
        let h = imageSize.height * scale
        return CGRect(x: bounds.midX - w / 2.0, y: bounds.midY - h / 2.0, width: w, height: h)
    }

    private func drawText(_ text: String, font: CTFont, color: CGColor, at origin: CGPoint, in ctx: CGContext) {
        let attr = NSAttributedString(string: text, attributes: [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): color
        ])
        let line = CTLineCreateWithAttributedString(attr)
        ctx.textMatrix = .identity
        ctx.textPosition = origin
        CTLineDraw(line, ctx)
    }

    private func drawRightAlignedText(_ text: String, font: CTFont, color: CGColor, rightX: CGFloat, baselineY: CGFloat, in ctx: CGContext) {
        let attr = NSAttributedString(string: text, attributes: [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): color
        ])
        let line = CTLineCreateWithAttributedString(attr)
        let w = CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil))
        ctx.textMatrix = .identity
        ctx.textPosition = CGPoint(x: rightX - w, y: baselineY)
        CTLineDraw(line, ctx)
    }

    private func drawCenteredText(_ text: String, font: CTFont, color: CGColor, centerX: CGFloat, baselineY: CGFloat, in ctx: CGContext) {
        let attr = NSAttributedString(string: text, attributes: [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): color
        ])
        let line = CTLineCreateWithAttributedString(attr)
        let w = CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil))
        ctx.textMatrix = .identity
        ctx.textPosition = CGPoint(x: centerX - w / 2.0, y: baselineY)
        CTLineDraw(line, ctx)
    }

    private func uniqueURL(in directory: URL, fileName: String) -> URL {
        let base = URL(fileURLWithPath: fileName).deletingPathExtension().lastPathComponent
        let ext = URL(fileURLWithPath: fileName).pathExtension
        var candidate = directory.appendingPathComponent(fileName)
        var counter = 2
        while FileManager.default.fileExists(atPath: candidate.path) {
            candidate = directory.appendingPathComponent("\(base)_\(counter).\(ext)")
            counter += 1
        }
        return candidate
    }

    private func writeJPEG(_ image: CGImage, to url: URL, quality: Double) throws {
        guard let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.jpeg.identifier as CFString, 1, nil) else {
            throw ContactSheetExportError.failedToWriteImage(url)
        }
        let props: [CFString: Any] = [
            kCGImageDestinationLossyCompressionQuality: max(0.5, min(1.0, quality))
        ]
        CGImageDestinationAddImage(dest, image, props as CFDictionary)
        guard CGImageDestinationFinalize(dest) else {
            throw ContactSheetExportError.failedToWriteImage(url)
        }
    }
}
