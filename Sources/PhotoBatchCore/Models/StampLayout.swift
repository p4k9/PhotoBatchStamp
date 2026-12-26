import CoreGraphics
import Foundation

/// Shared bottom-center anchor geometry used by both `.borderFrame` and `.burnedIn` placements.
///
/// All coordinates are expressed in CoreImage's bottom-left origin coordinate space (`y` increases upward).
public struct StampAnchorGeometry: Equatable, Sendable {
    /// Final output canvas dimensions in pixels.
    public let canvasSize: CGSize
    /// Rect occupied by the crisp source photo inside the output canvas.
    public let imageRect: CGRect
    /// Rect occupied by the softly blurred photo mat for `.blurMatFrame` (or `nil` for other placements).
    public let blurMatRect: CGRect?
    /// Shared bottom-center anchor point around which the stamp block is positioned.
    public let anchorPoint: CGPoint
    /// Bounding band reserved for the bottom stamp (used for layout clamping, alignment, and luminance sampling).
    public let anchorBandRect: CGRect
    /// Computed font point size scaled from the photo's reference dimension.
    public let fontSize: CGFloat
    /// Horizontal gap in pixels between individual EXIF items.
    public let itemSpacing: CGFloat
    /// Maximum allowed stamp width before horizontal clamping/scaling.
    public let maxStampWidth: CGFloat

    public init(
        canvasSize: CGSize,
        imageRect: CGRect,
        blurMatRect: CGRect? = nil,
        anchorPoint: CGPoint,
        anchorBandRect: CGRect,
        fontSize: CGFloat,
        itemSpacing: CGFloat,
        maxStampWidth: CGFloat
    ) {
        self.canvasSize = canvasSize
        self.imageRect = imageRect
        self.blurMatRect = blurMatRect
        self.anchorPoint = anchorPoint
        self.anchorBandRect = anchorBandRect
        self.fontSize = fontSize
        self.itemSpacing = itemSpacing
        self.maxStampWidth = maxStampWidth
    }

    /// Computes the exact CoreImage-space rect for a rendered stamp of `blockSize`, centered on `anchorPoint`.
    public func stampRect(for blockSize: CGSize) -> CGRect {
        let clampedWidth = min(blockSize.width, maxStampWidth)
        let clampedHeight = min(blockSize.height, canvasSize.height)
        let originX = anchorPoint.x - clampedWidth / 2.0
        var originY = anchorPoint.y - clampedHeight / 2.0
        originY = max(0, min(originY, canvasSize.height - clampedHeight))
        return CGRect(x: originX, y: originY, width: clampedWidth, height: clampedHeight)
    }

    /// Builds bottom-center anchor geometry for the given image dimensions and preset.
    public static func calculate(
        for imageSize: CGSize,
        preset: BatchEditPreset,
        estimatedLineCount: Int = 1
    ) -> StampAnchorGeometry {
        let width = max(1, imageSize.width.rounded())
        let height = max(1, imageSize.height.rounded())
        let referenceEdge = min(width, height)

        let fontSize = max(8.0, (referenceEdge * max(0.005, preset.fontSizeRatio)).rounded())
        let itemSpacing = max(0.0, fontSize * max(0.0, preset.exifItemSpacing))
        let lineCount = CGFloat(max(1, estimatedLineCount))
        let estimatedBlockHeight = fontSize * (lineCount * 1.35)

        switch preset.placement {
        case .borderFrame:
            let sideBorder = max(0, (referenceEdge * max(0, preset.borderFrame.sideBorderRatio)).rounded())
            let topBorder = max(0, (referenceEdge * max(0, preset.borderFrame.topBorderRatio)).rounded())
            let bottomBorder = max(0, (referenceEdge * max(0, preset.borderFrame.bottomBorderRatio)).rounded())

            let canvasSize = CGSize(
                width: width + sideBorder * 2.0,
                height: height + topBorder + bottomBorder
            )
            let imageRect = CGRect(x: sideBorder, y: bottomBorder, width: width, height: height)

            let bias = max(-0.35, min(0.35, preset.borderFrame.anchorVerticalBias))
            let anchorX = canvasSize.width / 2.0
            let anchorY = bottomBorder * (0.5 + bias)
            let horizontalInset = sideBorder >= 4 ? sideBorder : max(8, (referenceEdge * 0.03).rounded())
            let maxStampWidth = max(1, canvasSize.width - horizontalInset * 2.0)
            let bandHeight = max(1, bottomBorder)
            let anchorBandRect = CGRect(
                x: horizontalInset,
                y: 0,
                width: maxStampWidth,
                height: bandHeight
            )

            return StampAnchorGeometry(
                canvasSize: canvasSize,
                imageRect: imageRect,
                blurMatRect: nil,
                anchorPoint: CGPoint(x: anchorX, y: anchorY),
                anchorBandRect: anchorBandRect,
                fontSize: fontSize,
                itemSpacing: itemSpacing,
                maxStampWidth: maxStampWidth
            )

        case .blurMatFrame:
            let opts = preset.blurMatFrame
            let blurMatBorder = max(0, (referenceEdge * max(0, opts.blurBorderRatio)).rounded())
            let outerBorder = opts.showOuterMat
                ? max(0, (referenceEdge * max(0, opts.outerMarginRatio)).rounded())
                : 0

            let matWidth = width + blurMatBorder * 2.0
            let matHeight = height + blurMatBorder * 2.0

            let canvasSize: CGSize
            let matOriginX: CGFloat
            let matOriginY: CGFloat

            if opts.showOuterMat && opts.squareCanvas {
                let side = max(matWidth, matHeight) + outerBorder * 2.0
                canvasSize = CGSize(width: side, height: side)
                matOriginX = ((side - matWidth) / 2.0).rounded()
                matOriginY = ((side - matHeight) / 2.0).rounded()
            } else {
                // Equal uniform outer white mat width on all 4 sides (or 0 when showOuterMat is false).
                canvasSize = CGSize(
                    width: matWidth + outerBorder * 2.0,
                    height: matHeight + outerBorder * 2.0
                )
                matOriginX = outerBorder
                matOriginY = outerBorder
            }

            let matRect = CGRect(x: matOriginX, y: matOriginY, width: matWidth, height: matHeight)
            let imageRect = CGRect(
                x: matRect.minX + blurMatBorder,
                y: matRect.minY + blurMatBorder,
                width: width,
                height: height
            )

            let anchorX = canvasSize.width / 2.0
            let anchorBandRect: CGRect
            let anchorY: CGFloat

            if opts.showOuterMat && matRect.minY >= 4 {
                // Place optional stamp centered vertically inside the bottom outer white mat,
                // horizontally flush with the blurred photo mat edges.
                let bottomOuterHeight = matRect.minY
                anchorY = bottomOuterHeight * 0.5
                anchorBandRect = CGRect(
                    x: matRect.minX,
                    y: 0,
                    width: max(1, matRect.width),
                    height: bottomOuterHeight
                )
            } else {
                // Outer white mat disabled: place optional stamp cleanly in the bottom blurred photo mat strip.
                let bottomStripHeight = max(fontSize * 1.4, blurMatBorder)
                anchorY = bottomStripHeight * 0.5
                anchorBandRect = CGRect(
                    x: imageRect.minX,
                    y: 0,
                    width: max(1, imageRect.width),
                    height: bottomStripHeight
                )
            }

            return StampAnchorGeometry(
                canvasSize: canvasSize,
                imageRect: imageRect,
                blurMatRect: matRect,
                anchorPoint: CGPoint(x: anchorX, y: anchorY),
                anchorBandRect: anchorBandRect,
                fontSize: fontSize,
                itemSpacing: itemSpacing,
                maxStampWidth: anchorBandRect.width
            )

        case .filmStripFrame:
            let opts = preset.filmStripFrame
            let isVertical = opts.orientation.isVertical(for: CGSize(width: width, height: height))
            let railThickness = max(32, (referenceEdge * max(0.10, opts.railHeightRatio)).rounded())
            let endRebateRatio: CGFloat = opts.showNeighborFramePeek ? 0.088 : 0.036
            let endRebate = max(12, (referenceEdge * endRebateRatio).rounded())

            let canvasSize: CGSize
            let imageRect: CGRect
            let anchorBandRect: CGRect
            let anchorY: CGFloat

            if isVertical {
                // Vertical 35mm scan: sprocket rails on left & right; inter-frame dividers on top & bottom
                canvasSize = CGSize(
                    width: width + railThickness * 2.0,
                    height: height + endRebate * 2.0
                )
                imageRect = CGRect(x: railThickness, y: endRebate, width: width, height: height)
                let bandH = max(14, (endRebate * 0.65).rounded())
                anchorY = endRebate * 0.5
                anchorBandRect = CGRect(
                    x: imageRect.minX,
                    y: max(0, anchorY - bandH / 2.0),
                    width: max(1, imageRect.width),
                    height: bandH
                )
            } else {
                // Horizontal 35mm strip: sprocket rails on top & bottom; inter-frame dividers on left & right
                canvasSize = CGSize(
                    width: width + endRebate * 2.0,
                    height: height + railThickness * 2.0
                )
                imageRect = CGRect(x: endRebate, y: railThickness, width: width, height: height)
                // Inner rebate strip between bottom sprocket holes and bottom photo gate edge
                let bandH = max(12, (railThickness * 0.28).rounded())
                anchorY = railThickness - bandH * 0.52
                anchorBandRect = CGRect(
                    x: imageRect.minX,
                    y: max(0, anchorY - bandH / 2.0),
                    width: max(1, imageRect.width),
                    height: bandH
                )
            }

            return StampAnchorGeometry(
                canvasSize: canvasSize,
                imageRect: imageRect,
                blurMatRect: nil,
                anchorPoint: CGPoint(x: canvasSize.width / 2.0, y: anchorY),
                anchorBandRect: anchorBandRect,
                fontSize: max(8.0, (fontSize * 0.72).rounded()),
                itemSpacing: itemSpacing * 0.85,
                maxStampWidth: anchorBandRect.width
            )

        case .museumMatFrame:
            let opts = preset.museumMatFrame
            let outerMat = max(12, (referenceEdge * max(0.02, opts.outerMatRatio)).rounded())
            let innerBevel = max(0, (referenceEdge * max(0, opts.innerBevelRatio)).rounded())
            let totalSide = outerMat + innerBevel
            let totalTop = outerMat + innerBevel
            let totalBottom = outerMat + innerBevel

            let canvasSize = CGSize(
                width: width + totalSide * 2.0,
                height: height + totalTop + totalBottom
            )
            let imageRect = CGRect(x: totalSide, y: totalBottom, width: width, height: height)
            let bevelOuterRect = imageRect.insetBy(dx: -innerBevel, dy: -innerBevel)

            let anchorY = outerMat * 0.5
            let anchorBandRect = CGRect(
                x: bevelOuterRect.minX,
                y: 0,
                width: max(1, bevelOuterRect.width),
                height: max(1, outerMat)
            )

            return StampAnchorGeometry(
                canvasSize: canvasSize,
                imageRect: imageRect,
                blurMatRect: bevelOuterRect,
                anchorPoint: CGPoint(x: canvasSize.width / 2.0, y: anchorY),
                anchorBandRect: anchorBandRect,
                fontSize: fontSize,
                itemSpacing: itemSpacing,
                maxStampWidth: anchorBandRect.width
            )

        case .burnedIn:
            let canvasSize = CGSize(width: width, height: height)
            let imageRect = CGRect(origin: .zero, size: canvasSize)

            let bottomInset = max(0, (referenceEdge * max(0, preset.burnedIn.bottomInsetRatio)).rounded())
            let anchorX = canvasSize.width / 2.0
            let anchorY = min(
                canvasSize.height - estimatedBlockHeight / 2.0,
                bottomInset + estimatedBlockHeight / 2.0
            )
            let horizontalInset = max(8, (referenceEdge * 0.05).rounded())
            let maxStampWidth = max(1, canvasSize.width - horizontalInset * 2.0)
            let bandHeight = min(canvasSize.height, max(fontSize * 2.0, estimatedBlockHeight * 1.4))
            let bandY = max(0, min(canvasSize.height - bandHeight, anchorY - bandHeight / 2.0))
            let anchorBandRect = CGRect(
                x: horizontalInset,
                y: bandY,
                width: maxStampWidth,
                height: bandHeight
            )

            return StampAnchorGeometry(
                canvasSize: canvasSize,
                imageRect: imageRect,
                anchorPoint: CGPoint(x: anchorX, y: anchorY),
                anchorBandRect: anchorBandRect,
                fontSize: fontSize,
                itemSpacing: itemSpacing,
                maxStampWidth: maxStampWidth
            )
        }
    }
}
