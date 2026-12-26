import AppKit
import CoreGraphics
import CoreImage
import CoreText
import Foundation

/// Renders EXIF tokens, optional caption (left), and optional EXIF date (center) onto a
/// single horizontal line aligned to `StampAnchorGeometry`.
public struct StampTextRenderer: Sendable {
    public init() {}

    /// Result of rendering the stamp layer, including exact pixel bounds of each drawn section.
    public struct RenderResult {
        public let stampImage: CIImage
        public let drawnRect: CGRect
        public let captionRect: CGRect?
        public let dateRect: CGRect?
        public let exifRect: CGRect?
    }

    /// Resolves a `CTFont` for `fontName`, falling back cleanly to the macOS system font when unavailable.
    public func resolveFont(named fontName: String, size: CGFloat) -> CTFont {
        let clampedSize = max(6.0, size)
        let trimmed = fontName.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            if let nsFont = NSFont(name: trimmed, size: clampedSize) {
                return nsFont as CTFont
            }
            let familyDescriptor = NSFontDescriptor(fontAttributes: [.family: trimmed])
            if let familyFont = NSFont(descriptor: familyDescriptor, size: clampedSize),
               familyFont.familyName?.caseInsensitiveCompare(trimmed) == .orderedSame {
                return familyFont as CTFont
            }
        }
        return NSFont.systemFont(ofSize: clampedSize, weight: .regular) as CTFont
    }

    /// Renders optional caption, optional capture date, and EXIF tokens on one single line
    /// using the requested horizontal `alignment` (`.center` default).
    /// Returns `nil` when all three inputs are empty.
    public func renderStampLayer(
        exifItems: [String],
        caption: String?,
        dateText: String? = nil,
        geometry: StampAnchorGeometry,
        fontName: String,
        textColor: RGBAColor,
        alignment: StampAlignment = .center
    ) -> RenderResult? {
        let normalizedCaption = caption.flatMap { $0.isEmpty ? nil : $0 }
        let normalizedDate = dateText.flatMap { $0.isEmpty ? nil : $0 }
        let hasExif = !exifItems.isEmpty
        let hasCaption = normalizedCaption != nil
        let hasDate = normalizedDate != nil

        guard hasExif || hasCaption || hasDate else {
            return nil
        }

        let canvasWidth = max(1, Int(geometry.canvasSize.width.rounded()))
        let canvasHeight = max(1, Int(geometry.canvasSize.height.rounded()))
        let bandMinX = geometry.anchorBandRect.minX
        let bandMaxX = geometry.anchorBandRect.maxX
        let bandWidth = max(1, geometry.anchorBandRect.width)

        var effectiveFontSize = geometry.fontSize
        var effectiveSpacing = geometry.itemSpacing

        let initial = measureSingleLine(
            exifItems: exifItems,
            caption: normalizedCaption,
            dateText: normalizedDate,
            fontName: fontName,
            fontSize: effectiveFontSize,
            itemSpacing: effectiveSpacing,
            textColor: textColor
        )

        if initial.minimumRequiredWidth > bandWidth, initial.minimumRequiredWidth > 0 {
            let scale = max(0.32, bandWidth / initial.minimumRequiredWidth)
            effectiveFontSize = max(7.0, effectiveFontSize * scale)
            effectiveSpacing = effectiveSpacing * scale
        }

        let measured = measureSingleLine(
            exifItems: exifItems,
            caption: normalizedCaption,
            dateText: normalizedDate,
            fontName: fontName,
            fontSize: effectiveFontSize,
            itemSpacing: effectiveSpacing,
            textColor: textColor
        )

        let lineHeight = max(1, ceil(measured.maxAscent + measured.maxDescent))
        let verticalBandRect = geometry.stampRect(for: CGSize(width: bandWidth, height: lineHeight))
        let baselineY = verticalBandRect.minY + measured.maxDescent

        // Compute horizontal X positions on the single line respecting StampAlignment.
        var captionX: CGFloat?
        var exifX: CGFloat?
        var dateX: CGFloat?

        let slotCount = (measured.captionLine != nil ? 1 : 0)
            + (measured.dateLine != nil ? 1 : 0)
            + (!measured.exifLines.isEmpty ? 1 : 0)

        switch alignment {
        case .left:
            var cursorX = bandMinX
            if let capLine = measured.captionLine {
                captionX = cursorX
                cursorX += capLine.width + measured.slotGap
            }
            if let dateLine = measured.dateLine {
                dateX = cursorX
                cursorX += dateLine.width + measured.slotGap
            }
            if !measured.exifLines.isEmpty {
                exifX = cursorX
            }

        case .right:
            let totalPackedWidth = measured.minimumRequiredWidth
            var cursorX = max(bandMinX, bandMaxX - totalPackedWidth)
            if let capLine = measured.captionLine {
                captionX = cursorX
                cursorX += capLine.width + measured.slotGap
            }
            if let dateLine = measured.dateLine {
                dateX = cursorX
                cursorX += dateLine.width + measured.slotGap
            }
            if !measured.exifLines.isEmpty {
                exifX = cursorX
            }

        case .center:
            if slotCount == 1 {
                if let capLine = measured.captionLine {
                    captionX = max(bandMinX, geometry.anchorPoint.x - capLine.width / 2.0)
                } else if let dateLine = measured.dateLine {
                    dateX = max(bandMinX, geometry.anchorPoint.x - dateLine.width / 2.0)
                } else if !measured.exifLines.isEmpty {
                    exifX = max(bandMinX, geometry.anchorPoint.x - measured.exifRowWidth / 2.0)
                }
            } else {
                // Multi-slot centered composition: Caption on left, Date centered, EXIF pushed right.
                if measured.captionLine != nil {
                    captionX = bandMinX
                }
                if !measured.exifLines.isEmpty {
                    exifX = max(bandMinX, bandMaxX - measured.exifRowWidth)
                }
                if let dateLine = measured.dateLine {
                    let minGap = measured.slotGap
                    let leftLimit: CGFloat
                    if let capX = captionX, let capLine = measured.captionLine {
                        leftLimit = capX + capLine.width + minGap
                    } else {
                        leftLimit = bandMinX
                    }

                    let rightLimit: CGFloat
                    if let exX = exifX {
                        rightLimit = exX - minGap
                    } else {
                        rightLimit = bandMaxX
                    }

                    let idealCenterX = geometry.anchorPoint.x - dateLine.width / 2.0
                    if idealCenterX >= leftLimit && (idealCenterX + dateLine.width) <= rightLimit {
                        dateX = idealCenterX
                    } else {
                        let midpoint = (leftLimit + rightLimit) / 2.0
                        dateX = max(bandMinX, min(bandMaxX - dateLine.width, midpoint - dateLine.width / 2.0))
                    }
                }
            }
        }

        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        guard let context = CGContext(
            data: nil,
            width: canvasWidth,
            height: canvasHeight,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return nil
        }

        context.setAllowsAntialiasing(true)
        context.setShouldAntialias(true)
        context.setAllowsFontSmoothing(true)
        context.setShouldSmoothFonts(true)
        context.textMatrix = .identity

        var captionRect: CGRect?
        var dateRect: CGRect?
        var exifRect: CGRect?
        var unionRect = CGRect.null

        if let capLine = measured.captionLine, let x = captionX {
            context.textPosition = CGPoint(x: x, y: baselineY)
            CTLineDraw(capLine.line, context)
            let rect = CGRect(x: x, y: verticalBandRect.minY, width: ceil(capLine.width), height: lineHeight)
            captionRect = rect
            unionRect = unionRect.union(rect)
        }

        if let dateLine = measured.dateLine, let x = dateX {
            context.textPosition = CGPoint(x: x, y: baselineY)
            CTLineDraw(dateLine.line, context)
            let rect = CGRect(x: x, y: verticalBandRect.minY, width: ceil(dateLine.width), height: lineHeight)
            dateRect = rect
            unionRect = unionRect.union(rect)
        }

        if !measured.exifLines.isEmpty, let startX = exifX {
            var cursorX = startX
            for item in measured.exifLines {
                context.textPosition = CGPoint(x: cursorX, y: baselineY)
                CTLineDraw(item.line, context)
                cursorX += item.width + effectiveSpacing
            }
            let rect = CGRect(x: startX, y: verticalBandRect.minY, width: ceil(measured.exifRowWidth), height: lineHeight)
            exifRect = rect
            unionRect = unionRect.union(rect)
        }

        guard let cgImage = context.makeImage() else {
            return nil
        }

        let finalDrawnRect = unionRect.isNull ? verticalBandRect : unionRect
        return RenderResult(
            stampImage: CIImage(cgImage: cgImage),
            drawnRect: finalDrawnRect,
            captionRect: captionRect,
            dateRect: dateRect,
            exifRect: exifRect
        )
    }

    // MARK: - Measurement Helpers

    private struct MeasuredLine {
        let line: CTLine
        let width: CGFloat
        let ascent: CGFloat
        let descent: CGFloat
    }

    private struct MeasuredSingleLine {
        let captionLine: MeasuredLine?
        let dateLine: MeasuredLine?
        let exifLines: [MeasuredLine]
        let exifRowWidth: CGFloat
        let maxAscent: CGFloat
        let maxDescent: CGFloat
        let slotGap: CGFloat
        let minimumRequiredWidth: CGFloat
    }

    private func measureSingleLine(
        exifItems: [String],
        caption: String?,
        dateText: String?,
        fontName: String,
        fontSize: CGFloat,
        itemSpacing: CGFloat,
        textColor: RGBAColor
    ) -> MeasuredSingleLine {
        let font = resolveFont(named: fontName, size: fontSize)
        let cgColor = textColor.cgColor

        let captionLine = caption.map { makeMeasuredLine(text: $0, font: font, color: cgColor) }
        let dateLine = dateText.map { makeMeasuredLine(text: $0, font: font, color: cgColor) }
        let exifLines = exifItems.map { makeMeasuredLine(text: $0, font: font, color: cgColor) }

        let exifTokensWidth = exifLines.reduce(CGFloat(0)) { $0 + $1.width }
        let exifGapsWidth = exifLines.count > 1 ? CGFloat(exifLines.count - 1) * itemSpacing : 0
        let exifRowWidth = exifTokensWidth + exifGapsWidth

        var allLines: [MeasuredLine] = exifLines
        if let captionLine { allLines.append(captionLine) }
        if let dateLine { allLines.append(dateLine) }

        let maxAscent = allLines.map(\.ascent).max() ?? 0
        let maxDescent = allLines.map(\.descent).max() ?? 0

        let slotGap = max(fontSize * 0.9, 10.0)
        var presentWidths: [CGFloat] = []
        if let captionLine { presentWidths.append(captionLine.width) }
        if let dateLine { presentWidths.append(dateLine.width) }
        if !exifLines.isEmpty { presentWidths.append(exifRowWidth) }

        let minimumRequiredWidth = presentWidths.reduce(CGFloat(0), +)
            + (presentWidths.count > 1 ? CGFloat(presentWidths.count - 1) * slotGap : 0)

        return MeasuredSingleLine(
            captionLine: captionLine,
            dateLine: dateLine,
            exifLines: exifLines,
            exifRowWidth: exifRowWidth,
            maxAscent: maxAscent,
            maxDescent: maxDescent,
            slotGap: slotGap,
            minimumRequiredWidth: ceil(minimumRequiredWidth)
        )
    }

    private func makeMeasuredLine(text: String, font: CTFont, color: CGColor) -> MeasuredLine {
        let attributes: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): color
        ]
        let attrString = NSAttributedString(string: text, attributes: attributes)
        let line = CTLineCreateWithAttributedString(attrString)
        var ascent: CGFloat = 0
        var descent: CGFloat = 0
        var leading: CGFloat = 0
        let width = CGFloat(CTLineGetTypographicBounds(line, &ascent, &descent, &leading))
        return MeasuredLine(line: line, width: width, ascent: ascent, descent: descent)
    }
}
