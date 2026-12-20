import CoreGraphics
import Foundation

/// Shared bottom-center anchor geometry used by both `.borderFrame` and `.burnedIn` placements.
///
/// All coordinates are expressed in CoreImage's bottom-left origin coordinate space (`y` increases upward).
public struct StampAnchorGeometry: Equatable, Sendable {
    /// Final output canvas dimensions in pixels.
    public let canvasSize: CGSize
    /// Rect occupied by the source photo inside the output canvas.
    public let imageRect: CGRect
    /// Shared bottom-center anchor point around which the stamp block is centered.
    public let anchorPoint: CGPoint
    /// Bounding band reserved for the bottom-center stamp (used for layout clamping and luminance sampling).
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
        anchorPoint: CGPoint,
        anchorBandRect: CGRect,
        fontSize: CGFloat,
        itemSpacing: CGFloat,
        maxStampWidth: CGFloat
    ) {
        self.canvasSize = canvasSize
        self.imageRect = imageRect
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
                anchorPoint: CGPoint(x: anchorX, y: anchorY),
                anchorBandRect: anchorBandRect,
                fontSize: fontSize,
                itemSpacing: itemSpacing,
                maxStampWidth: maxStampWidth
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
