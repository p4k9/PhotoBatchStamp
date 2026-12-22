import CoreGraphics
import CoreImage
import Foundation

/// Applies rotation deltas, optional crop, basic tonal adjustments, and film style filters to a `CIImage`.
public struct ImageAdjustmentPipeline: Sendable {
    private let filmFilterProcessor: FilmFilterProcessor

    public init(filmFilterProcessor: FilmFilterProcessor = FilmFilterProcessor()) {
        self.filmFilterProcessor = filmFilterProcessor
    }

    /// Applies rotation, optional normalized crop, tonal adjustments, and optional film style/grain filter,
    /// normalizing the output origin to `(0, 0)`.
    public func apply(
        to image: CIImage,
        rotation: RotationDelta,
        crop: NormalizedCropRect? = nil,
        tonalAdjustments: TonalAdjustments,
        filmFilter: FilmStyleFilter = .none,
        filmFilterIntensity: Double = 1.0,
        filmGrainAmount: Double? = nil
    ) -> CIImage {
        var current = normalizeOrigin(image)

        if !rotation.isIdentity {
            current = applyRotation(rotation, to: current)
        }

        if let crop, !crop.isFullImage {
            current = applyCrop(crop, to: current)
        }

        if !tonalAdjustments.isIdentity {
            current = applyTonalAdjustments(tonalAdjustments, to: current)
        }

        if filmFilter != .none || (filmGrainAmount ?? 0) > 1e-4 {
            current = filmFilterProcessor.apply(
                filmFilter,
                intensity: filmFilterIntensity,
                grainOverride: filmGrainAmount,
                to: current
            )
        }

        return normalizeOrigin(current)
    }

    /// Crops `image` using a normalized top-left `NormalizedCropRect` and normalizes its origin back to `(0, 0)`.
    public func applyCrop(_ crop: NormalizedCropRect, to image: CIImage) -> CIImage {
        let normalized = normalizeOrigin(image)
        guard !crop.isFullImage else { return normalized }
        let pixelRect = crop.pixelRectBottomLeft(for: normalized.extent.size)
        let cropped = normalized.cropped(to: pixelRect)
        return normalizeOrigin(cropped)
    }

    /// Applies clockwise rotation (90-degree quarter turns plus fine straighten degrees).
    public func applyRotation(_ rotation: RotationDelta, to image: CIImage) -> CIImage {
        guard !rotation.isIdentity else { return normalizeOrigin(image) }
        var current = normalizeOrigin(image)

        // Apply exact integer transforms for quarter turns to avoid floating-point extent drift.
        let turns = rotation.normalizedQuarterTurns
        if turns != 0 {
            let w = current.extent.width
            let h = current.extent.height
            let quarterTransform: CGAffineTransform
            switch turns {
            case 1: // 90 deg clockwise
                quarterTransform = CGAffineTransform(a: 0, b: -1, c: 1, d: 0, tx: 0, ty: w)
            case 2: // 180 deg
                quarterTransform = CGAffineTransform(a: -1, b: 0, c: 0, d: -1, tx: w, ty: h)
            case 3: // 270 deg clockwise (90 deg counter-clockwise)
                quarterTransform = CGAffineTransform(a: 0, b: 1, c: -1, d: 0, tx: h, ty: 0)
            default:
                quarterTransform = .identity
            }
            current = normalizeOrigin(current.transformed(by: quarterTransform))
        }

        if abs(rotation.fineDegrees) >= 1e-6 {
            let origW = current.extent.width
            let origH = current.extent.height
            // In CoreImage (bottom-left origin), positive affine angle rotates counter-clockwise,
            // so clockwise rotation uses a negative angle.
            let radians = -CGFloat(rotation.fineDegrees * .pi / 180.0)
            let rotated = current.transformed(by: CGAffineTransform(rotationAngle: radians))

            // Trim cleanly to the largest inscribed axis-aligned rectangle with the original
            // aspect ratio so straightening never leaves empty corner wedges or exceeds the
            // original photo dimensions.
            let trimmedRect = Self.inscribedStraightenedRect(
                originalSize: CGSize(width: origW, height: origH),
                rotatedExtent: rotated.extent,
                angleDegrees: rotation.fineDegrees
            )
            current = normalizeOrigin(rotated.cropped(to: trimmedRect))
        }

        return current
    }

    /// Computes the largest centered axis-aligned rectangle (preserving `originalSize`'s aspect ratio)
    /// that fits completely inside an image rotated by `angleDegrees`, guaranteeing zero empty corners
    /// and dimensions within `originalSize`.
    public static func inscribedStraightenedRect(
        originalSize: CGSize,
        rotatedExtent: CGRect,
        angleDegrees: Double
    ) -> CGRect {
        let w = max(1.0, Double(originalSize.width))
        let h = max(1.0, Double(originalSize.height))
        let alpha = abs(angleDegrees).truncatingRemainder(dividingBy: 90.0) * .pi / 180.0
        guard alpha > 1e-7 else {
            return CGRect(
                x: rotatedExtent.midX - CGFloat(w) / 2.0,
                y: rotatedExtent.midY - CGFloat(h) / 2.0,
                width: CGFloat(w),
                height: CGFloat(h)
            )
        }

        let cosA = cos(alpha)
        let sinA = sin(alpha)
        let scaleX = w / (w * cosA + h * sinA)
        let scaleY = h / (w * sinA + h * cosA)
        let scale = max(0.05, min(1.0, min(scaleX, scaleY)))

        // Use floor so sub-pixel rounding never extends outside the rotated opaque image boundary.
        let trimmedW = max(1.0, floor(w * scale))
        let trimmedH = max(1.0, floor(h * scale))
        let originX = (rotatedExtent.midX - CGFloat(trimmedW) / 2.0).rounded()
        let originY = (rotatedExtent.midY - CGFloat(trimmedH) / 2.0).rounded()
        return CGRect(x: originX, y: originY, width: CGFloat(trimmedW), height: CGFloat(trimmedH))
    }

    /// Applies basic tonal adjustments (`CIExposureAdjust`, `CIColorControls`, `CITemperatureAndTint`, `CIHighlightShadowAdjust`).
    public func applyTonalAdjustments(_ adjustments: TonalAdjustments, to image: CIImage) -> CIImage {
        guard !adjustments.isIdentity else { return image }
        var output = image

        if abs(adjustments.exposureEV) > 1e-6,
           let filter = CIFilter(name: "CIExposureAdjust") {
            filter.setValue(output, forKey: kCIInputImageKey)
            filter.setValue(adjustments.exposureEV, forKey: kCIInputEVKey)
            if let result = filter.outputImage {
                output = result
            }
        }

        let needsColorControls = abs(adjustments.brightness) > 1e-6
            || abs(adjustments.contrast - 1.0) > 1e-6
            || abs(adjustments.saturation - 1.0) > 1e-6
        if needsColorControls,
           let filter = CIFilter(name: "CIColorControls") {
            filter.setValue(output, forKey: kCIInputImageKey)
            filter.setValue(adjustments.brightness, forKey: kCIInputBrightnessKey)
            filter.setValue(adjustments.contrast, forKey: kCIInputContrastKey)
            filter.setValue(adjustments.saturation, forKey: kCIInputSaturationKey)
            if let result = filter.outputImage {
                output = result
            }
        }

        if abs(adjustments.temperatureDelta) > 1e-6,
           let filter = CIFilter(name: "CITemperatureAndTint") {
            let baseTemp = 6500.0
            let neutralTemp = max(2000.0, min(15000.0, baseTemp + adjustments.temperatureDelta))
            filter.setValue(output, forKey: kCIInputImageKey)
            filter.setValue(CIVector(x: CGFloat(neutralTemp), y: 0), forKey: "inputNeutral")
            filter.setValue(CIVector(x: CGFloat(baseTemp), y: 0), forKey: "inputTargetNeutral")
            if let result = filter.outputImage {
                output = result
            }
        }

        let needsHighlightShadow = abs(adjustments.highlights - 1.0) > 1e-6
            || abs(adjustments.shadows) > 1e-6
        if needsHighlightShadow,
           let filter = CIFilter(name: "CIHighlightShadowAdjust") {
            filter.setValue(output, forKey: kCIInputImageKey)
            filter.setValue(max(0.0, min(1.0, adjustments.highlights)), forKey: "inputHighlightAmount")
            filter.setValue(max(-1.0, min(1.0, adjustments.shadows)), forKey: "inputShadowAmount")
            if let result = filter.outputImage {
                output = result
            }
        }

        return output.cropped(to: image.extent)
    }

    private func normalizeOrigin(_ image: CIImage) -> CIImage {
        let extent = image.extent
        guard extent.origin != .zero, extent.origin.x.isFinite, extent.origin.y.isFinite else {
            return image
        }
        return image.transformed(by: CGAffineTransform(translationX: -extent.origin.x, y: -extent.origin.y))
    }
}
