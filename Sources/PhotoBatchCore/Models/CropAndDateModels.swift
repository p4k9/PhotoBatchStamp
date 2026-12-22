import CoreGraphics
import Foundation

/// Normalized crop rectangle in `[0.0, 1.0]` coordinates relative to the oriented/rotated image.
///
/// Uses top-left origin (`x: 0` = left edge, `y: 0` = top edge) for intuitive UI & persistence,
/// with conversion helpers to CoreImage's bottom-left pixel rect.
public struct NormalizedCropRect: Codable, Equatable, Hashable, Sendable {
    public var x: Double
    public var y: Double
    public var width: Double
    public var height: Double

    /// Full uncropped image rectangle.
    public static let full = NormalizedCropRect(x: 0, y: 0, width: 1, height: 1)

    public init(x: Double, y: Double, width: Double, height: Double) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }

    /// True when the crop covers essentially the entire image.
    public var isFullImage: Bool {
        abs(x) < 1e-4 && abs(y) < 1e-4 && abs(width - 1.0) < 1e-4 && abs(height - 1.0) < 1e-4
    }

    /// Clamps coordinates safely within `[0, 1]` and enforces a minimum size (`minExtent`).
    public func clamped(minExtent: Double = 0.05) -> NormalizedCropRect {
        let clampedMin = max(0.01, min(1.0, minExtent))
        let safeW = max(clampedMin, min(1.0, width.isFinite ? width : 1.0))
        let safeH = max(clampedMin, min(1.0, height.isFinite ? height : 1.0))
        let safeX = max(0.0, min(1.0 - safeW, x.isFinite ? x : 0.0))
        let safeY = max(0.0, min(1.0 - safeH, y.isFinite ? y : 0.0))
        return NormalizedCropRect(x: safeX, y: safeY, width: safeW, height: safeH)
    }

    /// Converts this normalized top-left rect to a CoreImage bottom-left pixel `CGRect`.
    public func pixelRectBottomLeft(for imageSize: CGSize) -> CGRect {
        let c = clamped()
        let imgW = max(1, imageSize.width)
        let imgH = max(1, imageSize.height)
        let pxX = (c.x * imgW).rounded()
        let pxW = max(1, (c.width * imgW).rounded())
        let pxH = max(1, (c.height * imgH).rounded())
        // Flip top-left `y` into bottom-left CoreImage coordinate space.
        let topDownBottom = c.y + c.height
        let pxY = ((1.0 - topDownBottom) * imgH).rounded()
        let clampedX = max(0, min(imgW - 1, pxX))
        let clampedY = max(0, min(imgH - 1, pxY))
        let clampedW = max(1, min(imgW - clampedX, pxW))
        let clampedH = max(1, min(imgH - clampedY, pxH))
        return CGRect(x: clampedX, y: clampedY, width: clampedW, height: clampedH)
    }

    /// Creates a `NormalizedCropRect` from a Vision/CoreImage bottom-left normalized rect (`[0, 1]`).
    public static func fromBottomLeftNormalized(_ rect: CGRect) -> NormalizedCropRect {
        let topY = 1.0 - (Double(rect.origin.y) + Double(rect.size.height))
        return NormalizedCropRect(
            x: Double(rect.origin.x),
            y: topY,
            width: Double(rect.size.width),
            height: Double(rect.size.height)
        ).clamped()
    }
}

/// Target aspect ratio presets for manual cropping and AI Auto-Crop.
public enum CropAspectRatio: String, Codable, CaseIterable, Equatable, Hashable, Sendable {
    case original
    case free
    case square1x1
    case classic4x3
    case photo3x2
    case portrait4x5
    case wide16x9

    public var displayName: String {
        switch self {
        case .original: return "Original"
        case .free: return "Free"
        case .square1x1: return "1:1"
        case .classic4x3: return "4:3"
        case .photo3x2: return "3:2"
        case .portrait4x5: return "4:5"
        case .wide16x9: return "16:9"
        }
    }

    /// Returns target width / height ratio, or `nil` for `.free`.
    public func numericRatio(for imageSize: CGSize) -> Double? {
        switch self {
        case .free:
            return nil
        case .original:
            guard imageSize.height > 0 else { return 1.0 }
            return Double(imageSize.width / imageSize.height)
        case .square1x1:
            return 1.0
        case .classic4x3:
            return imageSize.width >= imageSize.height ? (4.0 / 3.0) : (3.0 / 4.0)
        case .photo3x2:
            return imageSize.width >= imageSize.height ? (3.0 / 2.0) : (2.0 / 3.0)
        case .portrait4x5:
            return 4.0 / 5.0
        case .wide16x9:
            return imageSize.width >= imageSize.height ? (16.0 / 9.0) : (9.0 / 16.0)
        }
    }
}

/// Date formatting options for EXIF capture date rendered in the center of the stamp line.
public enum StampDateFormat: String, Codable, CaseIterable, Equatable, Hashable, Sendable {
    /// `2026-12-19`
    case isoDate
    /// `12/19/2026` (`MM/DD/YYYY`)
    case slashMDY
    /// `Dec 19, 2026`
    case mediumText
    /// `2026/12/19`
    case slashYMD
    /// `19.12.2026`
    case dotDMY

    public var displayName: String {
        switch self {
        case .isoDate: return "2026-12-19"
        case .slashMDY: return "12/19/2026"
        case .mediumText: return "Dec 19, 2026"
        case .slashYMD: return "2026/12/19"
        case .dotDMY: return "19.12.2026"
        }
    }
}
