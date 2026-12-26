import CoreGraphics
import CoreImage
import Foundation

/// Applies rotation/flip deltas, optional crop, darkroom tonal/detail/split-tone adjustments,
/// and film style/grain filters to a `CIImage`.
public struct ImageAdjustmentPipeline: Sendable {
    private let filmFilterProcessor: FilmFilterProcessor
    private let colorEngine: DarkroomColorEngine
    private let analogOverlayRenderer: AnalogOverlayRenderer

    public init(
        filmFilterProcessor: FilmFilterProcessor = FilmFilterProcessor(),
        colorEngine: DarkroomColorEngine = DarkroomColorEngine(),
        analogOverlayRenderer: AnalogOverlayRenderer = AnalogOverlayRenderer()
    ) {
        self.filmFilterProcessor = filmFilterProcessor
        self.colorEngine = colorEngine
        self.analogOverlayRenderer = analogOverlayRenderer
    }

    /// Applies rotation/flip, optional normalized crop, darkroom tonal/detail/curve/HSL adjustments,
    /// film style/grain filter, analog light leaks/dust, and optional 90s Quartz LED date stamp.
    public func apply(
        to image: CIImage,
        rotation: RotationDelta,
        crop: NormalizedCropRect? = nil,
        tonalAdjustments: TonalAdjustments,
        filmFilter: FilmStyleFilter = .none,
        filmFilterIntensity: Double = 1.0,
        filmGrainAmount: Double? = nil,
        analogOverlays: AnalogOverlayOptions = .none,
        quartzDate: QuartzDateOptions = .disabled,
        captureDate: Date? = nil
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

        if !analogOverlays.isIdentity {
            current = analogOverlayRenderer.applyAnalogOverlays(analogOverlays, to: current)
        }

        if quartzDate.enabled {
            current = analogOverlayRenderer.applyQuartzDateStamp(quartzDate, date: captureDate, to: current)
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

    /// Applies horizontal/vertical mirror flips, 90-degree quarter turns, and inscribed auto-trimmed straightening.
    public func applyRotation(_ rotation: RotationDelta, to image: CIImage) -> CIImage {
        guard !rotation.isIdentity else { return normalizeOrigin(image) }
        var current = normalizeOrigin(image)

        // 1. Apply horizontal / vertical mirror flips first
        if rotation.flipHorizontal || rotation.flipVertical {
            let sx: CGFloat = rotation.flipHorizontal ? -1.0 : 1.0
            let sy: CGFloat = rotation.flipVertical ? -1.0 : 1.0
            current = normalizeOrigin(current.transformed(by: CGAffineTransform(scaleX: sx, y: sy)))
        }

        // 2. Apply exact integer transforms for quarter turns to avoid floating-point extent drift.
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

        // 3. Apply fine straighten rotation and trim strictly inside original photo constraints.
        if abs(rotation.fineDegrees) >= 1e-6 {
            let origW = current.extent.width
            let origH = current.extent.height
            let radians = -CGFloat(rotation.fineDegrees * .pi / 180.0)
            let rotated = current.transformed(by: CGAffineTransform(rotationAngle: radians))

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

        let trimmedW = max(1.0, floor(w * scale))
        let trimmedH = max(1.0, floor(h * scale))
        let originX = (rotatedExtent.midX - CGFloat(trimmedW) / 2.0).rounded()
        let originY = (rotatedExtent.midY - CGFloat(trimmedH) / 2.0).rounded()
        return CGRect(x: originX, y: originY, width: CGFloat(trimmedW), height: CGFloat(trimmedH))
    }

    /// Computes neutralizing white-balance temperature (Kelvin delta) and tint shifts
    /// from a sampled sRGB pixel that should appear neutral gray/white.
    public static func whiteBalanceDelta(forSampledColor color: RGBAColor) -> (temperatureDelta: Double, tintDelta: Double) {
        let r = max(0.02, Double(color.red))
        let g = max(0.02, Double(color.green))
        let b = max(0.02, Double(color.blue))

        // Red > Blue -> scene is warm -> apply negative temperature delta to cool it.
        // Blue > Red -> scene is cool -> apply positive temperature delta to warm it.
        let rbBalance = (b - r) / (r + b)
        let tempDelta = max(-1800.0, min(1800.0, rbBalance * 4200.0))

        // Green > average(R, B) -> green cast -> apply positive tint delta (magenta).
        let rbAvg = (r + b) * 0.5
        let gmBalance = (g - rbAvg) / (g + rbAvg)
        let tintDelta = max(-100.0, min(100.0, gmBalance * 220.0))

        return (tempDelta.rounded(), tintDelta.rounded())
    }

    /// Applies full darkroom adjustments (auto-enhance, exposure, white balance, tone points,
    /// highlights/shadows, color controls, vibrance, Snapseed-style structure/clarity, sharpening,
    /// split toning, halation, and vignette).
    public func applyTonalAdjustments(_ adjustments: TonalAdjustments, to image: CIImage) -> CIImage {
        guard !adjustments.isIdentity else { return image }
        let extent = image.extent
        var output = image

        // 1. Optional CoreImage Auto Enhance pass
        if adjustments.autoEnhance {
            let filters = output.autoAdjustmentFilters(options: [.redEye: false])
            for filter in filters {
                filter.setValue(output, forKey: kCIInputImageKey)
                if let result = filter.outputImage {
                    output = result.cropped(to: extent)
                }
            }
        }

        // 2. Exposure
        if abs(adjustments.exposureEV) > 1e-6,
           let filter = CIFilter(name: "CIExposureAdjust") {
            filter.setValue(output, forKey: kCIInputImageKey)
            filter.setValue(adjustments.exposureEV, forKey: kCIInputEVKey)
            if let result = filter.outputImage {
                output = result
            }
        }

        // 3. White Balance (Temperature + Tint)
        if abs(adjustments.temperatureDelta) > 1e-6 || abs(adjustments.tintDelta) > 1e-6,
           let filter = CIFilter(name: "CITemperatureAndTint") {
            let baseTemp = 6500.0
            let neutralTemp = max(2000.0, min(15000.0, baseTemp + adjustments.temperatureDelta))
            let neutralTint = max(-150.0, min(150.0, adjustments.tintDelta))
            filter.setValue(output, forKey: kCIInputImageKey)
            filter.setValue(CIVector(x: CGFloat(neutralTemp), y: CGFloat(neutralTint)), forKey: "inputNeutral")
            filter.setValue(CIVector(x: CGFloat(baseTemp), y: 0), forKey: "inputTargetNeutral")
            if let result = filter.outputImage {
                output = result
            }
        }

        // 4. Highlights & Shadows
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

        // 5. Blacks & Whites endpoint shaping via CIToneCurve
        if abs(adjustments.blacks) > 1e-6 || abs(adjustments.whites) > 1e-6,
           let curve = CIFilter(name: "CIToneCurve") {
            let b = max(-0.25, min(0.25, adjustments.blacks))
            let w = max(-0.25, min(0.25, adjustments.whites))
            // Positive blacks lifts black floor; negative blacks crushes black point inward.
            let p0 = b >= 0 ? CGPoint(x: 0.0, y: b * 0.5) : CGPoint(x: -b * 0.45, y: 0.0)
            let p1 = CGPoint(x: 0.25, y: max(0.02, min(0.45, 0.25 + b * 0.35)))
            let p2 = CGPoint(x: 0.50, y: 0.50)
            let p3 = CGPoint(x: 0.75, y: max(0.55, min(0.98, 0.75 + w * 0.35)))
            let p4 = w >= 0 ? CGPoint(x: max(0.75, 1.0 - w * 0.45), y: 1.0) : CGPoint(x: 1.0, y: max(0.75, 1.0 + w * 0.5))

            curve.setValue(output, forKey: kCIInputImageKey)
            curve.setValue(CIVector(cgPoint: p0), forKey: "inputPoint0")
            curve.setValue(CIVector(cgPoint: p1), forKey: "inputPoint1")
            curve.setValue(CIVector(cgPoint: p2), forKey: "inputPoint2")
            curve.setValue(CIVector(cgPoint: p3), forKey: "inputPoint3")
            curve.setValue(CIVector(cgPoint: p4), forKey: "inputPoint4")
            if let result = curve.outputImage {
                output = result
            }
        }

        // 6. Brightness, Contrast & Saturation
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

        // 7. Vibrance (protects skin tones better than raw saturation)
        if abs(adjustments.vibrance) > 1e-6,
           let filter = CIFilter(name: "CIVibrance") {
            filter.setValue(output, forKey: kCIInputImageKey)
            filter.setValue(max(-1.0, min(1.0, adjustments.vibrance)), forKey: "inputAmount")
            if let result = filter.outputImage {
                output = result
            }
        }

        // 7b. Interactive RGB + Master Tone Curves & 6-Band HSL Selective Color Mixer
        if !adjustments.toneCurves.isIdentity || !adjustments.hslMixer.isIdentity {
            output = colorEngine.apply(
                toneCurves: adjustments.toneCurves,
                hslMixer: adjustments.hslMixer,
                to: output
            )
        }

        // 8. Snapseed-Style Structure / Clarity (midtone local micro-contrast)
        if abs(adjustments.clarity) > 1e-6 {
            output = applyClarityStructure(adjustments.clarity, to: output, extent: extent)
        }

        // 9. Luminance Sharpening
        if adjustments.sharpness > 1e-6,
           let sharpen = CIFilter(name: "CISharpenLuminance") {
            sharpen.setValue(output, forKey: kCIInputImageKey)
            sharpen.setValue(min(1.0, adjustments.sharpness) * 1.45, forKey: kCIInputSharpnessKey)
            sharpen.setValue(1.6, forKey: kCIInputRadiusKey)
            if let result = sharpen.outputImage {
                output = result
            }
        }

        // 10. Split Toning (independent Highlight & Shadow tinting)
        if adjustments.splitToneHighlightStrength > 1e-6 || adjustments.splitToneShadowStrength > 1e-6 {
            output = applySplitToning(
                to: output,
                extent: extent,
                highlightHex: adjustments.splitToneHighlightHex,
                highlightStrength: adjustments.splitToneHighlightStrength,
                shadowHex: adjustments.splitToneShadowHex,
                shadowStrength: adjustments.splitToneShadowStrength
            )
        }

        // 11. Analog Highlight Halation / Bloom
        if adjustments.halation > 1e-6 {
            output = filmFilterProcessor.applyHalation(to: output, extent: extent, strength: adjustments.halation)
        }

        // 12. Optical Lens Vignette
        if adjustments.vignette > 1e-6,
           let vignette = CIFilter(name: "CIVignette") {
            vignette.setValue(output, forKey: kCIInputImageKey)
            vignette.setValue(min(1.0, adjustments.vignette) * 1.65, forKey: kCIInputIntensityKey)
            vignette.setValue(1.35, forKey: kCIInputRadiusKey)
            if let result = vignette.outputImage {
                output = result
            }
        }

        return output.cropped(to: extent)
    }

    // MARK: - Detail & Darkroom Helpers

    /// Snapseed-inspired Structure / Clarity:
    /// Positive values boost broad midtone local contrast + crisp texture; negative values create soft diffusion.
    private func applyClarityStructure(_ clarity: Double, to image: CIImage, extent: CGRect) -> CIImage {
        let clamped = max(-1.0, min(1.0, clarity))
        let refEdge = max(100.0, Double(min(extent.width, extent.height)))

        if clamped > 0 {
            var out = image
            // Broad midtone local contrast pass (Snapseed Structure)
            if let structure = CIFilter(name: "CIUnsharpMask") {
                structure.setValue(out, forKey: kCIInputImageKey)
                structure.setValue(max(10.0, refEdge * 0.024), forKey: kCIInputRadiusKey)
                structure.setValue(clamped * 0.72, forKey: kCIInputIntensityKey)
                if let result = structure.outputImage {
                    out = result.cropped(to: extent)
                }
            }
            // Fine tactile texture micro-contrast pass
            if let detail = CIFilter(name: "CIUnsharpMask") {
                detail.setValue(out, forKey: kCIInputImageKey)
                detail.setValue(max(2.0, refEdge * 0.004), forKey: kCIInputRadiusKey)
                detail.setValue(clamped * 0.28, forKey: kCIInputIntensityKey)
                if let result = detail.outputImage {
                    out = result.cropped(to: extent)
                }
            }
            return out
        } else {
            // Negative clarity: soft Orton-like atmospheric diffusion
            let soften = -clamped
            guard let blur = CIFilter(name: "CIGaussianBlur") else { return image }
            blur.setValue(image.clampedToExtent(), forKey: kCIInputImageKey)
            blur.setValue(max(4.0, refEdge * 0.014), forKey: kCIInputRadiusKey)
            guard let blurred = blur.outputImage?.cropped(to: extent),
                  let dissolve = CIFilter(name: "CIDissolveTransition") else {
                return image
            }
            dissolve.setValue(image, forKey: kCIInputImageKey)
            dissolve.setValue(blurred, forKey: kCIInputTargetImageKey)
            dissolve.setValue(soften * 0.45, forKey: kCIInputTimeKey)
            return (dissolve.outputImage ?? image).cropped(to: extent)
        }
    }

    private func applySplitToning(
        to image: CIImage,
        extent: CGRect,
        highlightHex: String,
        highlightStrength: Double,
        shadowHex: String,
        shadowStrength: Double
    ) -> CIImage {
        var current = image

        // Build grayscale luminance mask (`0` = shadows, `1` = highlights)
        guard let lumaMatrix = CIFilter(name: "CIColorMatrix") else { return image }
        let lumaRow = CIVector(x: 0.2126, y: 0.7152, z: 0.0722, w: 0)
        lumaMatrix.setValue(image, forKey: kCIInputImageKey)
        lumaMatrix.setValue(lumaRow, forKey: "inputRVector")
        lumaMatrix.setValue(lumaRow, forKey: "inputGVector")
        lumaMatrix.setValue(lumaRow, forKey: "inputBVector")
        lumaMatrix.setValue(CIVector(x: 0, y: 0, z: 0, w: 1), forKey: "inputAVector")
        guard let lumaMask = lumaMatrix.outputImage?.cropped(to: extent) else { return image }

        let hStrength = max(0.0, min(1.0, highlightStrength))
        if hStrength > 1e-4 {
            let hColor = ColorHexParser.parse(highlightHex, fallback: RGBAColor(red: 1.0, green: 0.82, blue: 0.6))
            let tinted = blendTint(hColor, strength: hStrength * 0.55, over: current, extent: extent)
            if let blendMask = CIFilter(name: "CIBlendWithMask") {
                blendMask.setValue(tinted, forKey: kCIInputImageKey)
                blendMask.setValue(current, forKey: kCIInputBackgroundImageKey)
                blendMask.setValue(lumaMask, forKey: kCIInputMaskImageKey)
                if let out = blendMask.outputImage {
                    current = out.cropped(to: extent)
                }
            }
        }

        let sStrength = max(0.0, min(1.0, shadowStrength))
        if sStrength > 1e-4, let invert = CIFilter(name: "CIColorInvert") {
            invert.setValue(lumaMask, forKey: kCIInputImageKey)
            if let shadowMask = invert.outputImage?.cropped(to: extent) {
                let sColor = ColorHexParser.parse(shadowHex, fallback: RGBAColor(red: 0.29, green: 0.49, blue: 0.54))
                let tinted = blendTint(sColor, strength: sStrength * 0.55, over: current, extent: extent)
                if let blendMask = CIFilter(name: "CIBlendWithMask") {
                    blendMask.setValue(tinted, forKey: kCIInputImageKey)
                    blendMask.setValue(current, forKey: kCIInputBackgroundImageKey)
                    blendMask.setValue(shadowMask, forKey: kCIInputMaskImageKey)
                    if let out = blendMask.outputImage {
                        current = out.cropped(to: extent)
                    }
                }
            }
        }

        return current.cropped(to: extent)
    }

    private func blendTint(_ color: RGBAColor, strength: Double, over image: CIImage, extent: CGRect) -> CIImage {
        let swatch = CIImage(color: CIColor(red: color.red, green: color.green, blue: color.blue, alpha: CGFloat(strength)))
            .cropped(to: extent)
        guard let softLight = CIFilter(name: "CISoftLightBlendMode") else { return image }
        softLight.setValue(swatch, forKey: kCIInputImageKey)
        softLight.setValue(image, forKey: kCIInputBackgroundImageKey)
        return (softLight.outputImage ?? image).cropped(to: extent)
    }

    private func normalizeOrigin(_ image: CIImage) -> CIImage {
        let extent = image.extent
        guard extent.origin != .zero, extent.origin.x.isFinite, extent.origin.y.isFinite else {
            return image
        }
        return image.transformed(by: CGAffineTransform(translationX: -extent.origin.x, y: -extent.origin.y))
    }
}
