import CoreGraphics
import CoreImage
import Foundation

/// Applies analog film-stock inspired color grading and organic grain via CoreImage.
public struct FilmFilterProcessor: Sendable {
    public init() {}

    /// Default analog grain opacity for each film stock when no explicit override is set.
    public static func defaultGrainAmount(for style: FilmStyleFilter) -> Double {
        switch style {
        case .none: return 0.0
        case .ektachromeE100: return 0.20
        case .kodakGold200: return 0.32
        case .portra400: return 0.36
        case .ultramax400: return 0.52
        case .portra800: return 0.68
        case .triX400: return 0.72
        }
    }

    /// Applies `style` at `intensity` (`0.0...1.0`) and optional independent `grainOverride` (`0.0...1.0`) to `image`,
    /// preserving its exact extent.
    public func apply(
        _ style: FilmStyleFilter,
        intensity: Double = 1.0,
        grainOverride: Double? = nil,
        to image: CIImage
    ) -> CIImage {
        let clampedIntensity = max(0.0, min(1.0, intensity))
        let extent = image.extent

        var result = image

        if style != .none, clampedIntensity > 1e-4 {
            let graded: CIImage
            switch style {
            case .none:
                graded = image
            case .kodakGold200:
                graded = applyKodakGold200(to: image)
            case .ultramax400:
                graded = applyUltraMax400(to: image)
            case .portra400:
                graded = applyPortra400(to: image)
            case .portra800:
                graded = applyPortra800(to: image)
            case .triX400:
                graded = applyTriX400(to: image)
            case .ektachromeE100:
                graded = applyEktachromeE100(to: image)
            }

            let croppedGraded = graded.cropped(to: extent)
            if clampedIntensity >= 0.999 {
                result = croppedGraded
            } else {
                result = blend(original: image, filtered: croppedGraded, intensity: clampedIntensity)
                    .cropped(to: extent)
            }
        }

        // Apply independent grain: explicit override (0...1) or stock default scaled by filter intensity.
        let effectiveGrainAmount: Double
        if let grainOverride {
            effectiveGrainAmount = max(0.0, min(1.0, grainOverride))
        } else if style != .none {
            effectiveGrainAmount = Self.defaultGrainAmount(for: style) * clampedIntensity
        } else {
            effectiveGrainAmount = 0.0
        }

        // Map user-friendly 0...1 slider onto tasteful optical grain opacity 0...0.11.
        let grainOpacity = CGFloat(effectiveGrainAmount * 0.11)
        if grainOpacity > 1e-4 {
            result = applyFilmGrain(to: result, extent: extent, opacity: grainOpacity)
        }

        return result.cropped(to: extent)
    }

    // MARK: - Film Recipes

    /// Kodak Gold 200: warm golden highlights, sunny nostalgia, rich amber/yellows, gentle shadow warmth.
    private func applyKodakGold200(to image: CIImage) -> CIImage {
        var out = applyTemperatureAndTint(image, neutralTemp: 7250, neutralTint: -6)
        out = applyToneCurve(
            out,
            p0: CGPoint(x: 0.0, y: 0.025),
            p1: CGPoint(x: 0.25, y: 0.24),
            p2: CGPoint(x: 0.50, y: 0.52),
            p3: CGPoint(x: 0.75, y: 0.79),
            p4: CGPoint(x: 1.0, y: 0.985)
        )
        out = applyColorBalance(
            out,
            rScale: 1.05, gScale: 1.01, bScale: 0.91,
            rBias: 0.015, gBias: 0.008, bBias: -0.012
        )
        return applyColorControls(out, brightness: 0.01, contrast: 1.06, saturation: 1.12)
    }

    /// Kodak UltraMax 400: punchy consumer 400-speed color, crisp blues & reds, higher contrast.
    private func applyUltraMax400(to image: CIImage) -> CIImage {
        var out = applyTemperatureAndTint(image, neutralTemp: 6700, neutralTint: 4)
        out = applyToneCurve(
            out,
            p0: CGPoint(x: 0.0, y: 0.01),
            p1: CGPoint(x: 0.25, y: 0.215),
            p2: CGPoint(x: 0.50, y: 0.51),
            p3: CGPoint(x: 0.75, y: 0.805),
            p4: CGPoint(x: 1.0, y: 1.0)
        )
        out = applyColorBalance(
            out,
            rScale: 1.05, gScale: 0.99, bScale: 1.04,
            rBias: 0.004, gBias: -0.004, bBias: 0.006
        )
        return applyColorControls(out, brightness: 0.0, contrast: 1.14, saturation: 1.22)
    }

    /// Kodak Portra 400: creamy lifted shadows, gentle highlight roll-off, flattering pastel warmth.
    private func applyPortra400(to image: CIImage) -> CIImage {
        var out = applyTemperatureAndTint(image, neutralTemp: 6900, neutralTint: -8)
        out = applyToneCurve(
            out,
            p0: CGPoint(x: 0.0, y: 0.045),
            p1: CGPoint(x: 0.25, y: 0.275),
            p2: CGPoint(x: 0.50, y: 0.53),
            p3: CGPoint(x: 0.75, y: 0.775),
            p4: CGPoint(x: 1.0, y: 0.965)
        )
        out = applyColorBalance(
            out,
            rScale: 1.02, gScale: 1.00, bScale: 0.96,
            rBias: 0.012, gBias: 0.006, bBias: 0.004
        )
        return applyColorControls(out, brightness: 0.02, contrast: 0.95, saturation: 0.92)
    }

    /// Kodak Portra 800: richer low-light warmth in highlights with cool-cyan shadow depth.
    private func applyPortra800(to image: CIImage) -> CIImage {
        var out = applyTemperatureAndTint(image, neutralTemp: 7150, neutralTint: -10)
        out = applyToneCurve(
            out,
            p0: CGPoint(x: 0.0, y: 0.03),
            p1: CGPoint(x: 0.25, y: 0.245),
            p2: CGPoint(x: 0.50, y: 0.52),
            p3: CGPoint(x: 0.75, y: 0.80),
            p4: CGPoint(x: 1.0, y: 0.98)
        )
        out = applyColorBalance(
            out,
            rScale: 1.06, gScale: 1.01, bScale: 0.95,
            rBias: 0.004, gBias: 0.012, bBias: 0.016
        )
        return applyColorControls(out, brightness: 0.01, contrast: 1.09, saturation: 1.14)
    }

    /// Kodak Tri-X 400: classic high-contrast panchromatic black-and-white with deep blacks.
    private func applyTriX400(to image: CIImage) -> CIImage {
        var out = applyMonochromeMix(image, rWeight: 0.36, gWeight: 0.54, bWeight: 0.10)
        out = applyToneCurve(
            out,
            p0: CGPoint(x: 0.0, y: 0.015),
            p1: CGPoint(x: 0.25, y: 0.19),
            p2: CGPoint(x: 0.50, y: 0.50),
            p3: CGPoint(x: 0.75, y: 0.825),
            p4: CGPoint(x: 1.0, y: 0.99)
        )
        return applyColorControls(out, brightness: 0.0, contrast: 1.18, saturation: 0.0)
    }

    /// Kodak Ektachrome E100: crisp cool daylight slide film with vivid blues/greens and punchy contrast.
    private func applyEktachromeE100(to image: CIImage) -> CIImage {
        var out = applyTemperatureAndTint(image, neutralTemp: 5850, neutralTint: 6)
        out = applyToneCurve(
            out,
            p0: CGPoint(x: 0.0, y: 0.0),
            p1: CGPoint(x: 0.25, y: 0.205),
            p2: CGPoint(x: 0.50, y: 0.51),
            p3: CGPoint(x: 0.75, y: 0.815),
            p4: CGPoint(x: 1.0, y: 1.0)
        )
        out = applyColorBalance(
            out,
            rScale: 0.96, gScale: 1.02, bScale: 1.08,
            rBias: -0.008, gBias: 0.002, bBias: 0.012
        )
        return applyColorControls(out, brightness: 0.0, contrast: 1.16, saturation: 1.18)
    }

    // MARK: - CoreImage Primitives

    private func applyTemperatureAndTint(
        _ image: CIImage,
        neutralTemp: CGFloat,
        neutralTint: CGFloat
    ) -> CIImage {
        guard let filter = CIFilter(name: "CITemperatureAndTint") else { return image }
        filter.setValue(image, forKey: kCIInputImageKey)
        filter.setValue(CIVector(x: neutralTemp, y: neutralTint), forKey: "inputNeutral")
        filter.setValue(CIVector(x: 6500, y: 0), forKey: "inputTargetNeutral")
        return filter.outputImage ?? image
    }

    private func applyToneCurve(
        _ image: CIImage,
        p0: CGPoint,
        p1: CGPoint,
        p2: CGPoint,
        p3: CGPoint,
        p4: CGPoint
    ) -> CIImage {
        guard let filter = CIFilter(name: "CIToneCurve") else { return image }
        filter.setValue(image, forKey: kCIInputImageKey)
        filter.setValue(CIVector(cgPoint: p0), forKey: "inputPoint0")
        filter.setValue(CIVector(cgPoint: p1), forKey: "inputPoint1")
        filter.setValue(CIVector(cgPoint: p2), forKey: "inputPoint2")
        filter.setValue(CIVector(cgPoint: p3), forKey: "inputPoint3")
        filter.setValue(CIVector(cgPoint: p4), forKey: "inputPoint4")
        return filter.outputImage ?? image
    }

    private func applyColorBalance(
        _ image: CIImage,
        rScale: CGFloat,
        gScale: CGFloat,
        bScale: CGFloat,
        rBias: CGFloat,
        gBias: CGFloat,
        bBias: CGFloat
    ) -> CIImage {
        guard let filter = CIFilter(name: "CIColorMatrix") else { return image }
        filter.setValue(image, forKey: kCIInputImageKey)
        filter.setValue(CIVector(x: rScale, y: 0, z: 0, w: 0), forKey: "inputRVector")
        filter.setValue(CIVector(x: 0, y: gScale, z: 0, w: 0), forKey: "inputGVector")
        filter.setValue(CIVector(x: 0, y: 0, z: bScale, w: 0), forKey: "inputBVector")
        filter.setValue(CIVector(x: 0, y: 0, z: 0, w: 1), forKey: "inputAVector")
        filter.setValue(CIVector(x: rBias, y: gBias, z: bBias, w: 0), forKey: "inputBiasVector")
        return filter.outputImage ?? image
    }

    private func applyMonochromeMix(
        _ image: CIImage,
        rWeight: CGFloat,
        gWeight: CGFloat,
        bWeight: CGFloat
    ) -> CIImage {
        guard let filter = CIFilter(name: "CIColorMatrix") else { return image }
        let row = CIVector(x: rWeight, y: gWeight, z: bWeight, w: 0)
        filter.setValue(image, forKey: kCIInputImageKey)
        filter.setValue(row, forKey: "inputRVector")
        filter.setValue(row, forKey: "inputGVector")
        filter.setValue(row, forKey: "inputBVector")
        filter.setValue(CIVector(x: 0, y: 0, z: 0, w: 1), forKey: "inputAVector")
        return filter.outputImage ?? image
    }

    private func applyColorControls(
        _ image: CIImage,
        brightness: Double,
        contrast: Double,
        saturation: Double
    ) -> CIImage {
        guard let filter = CIFilter(name: "CIColorControls") else { return image }
        filter.setValue(image, forKey: kCIInputImageKey)
        filter.setValue(brightness, forKey: kCIInputBrightnessKey)
        filter.setValue(contrast, forKey: kCIInputContrastKey)
        filter.setValue(saturation, forKey: kCIInputSaturationKey)
        return filter.outputImage ?? image
    }

    private func applyFilmGrain(to image: CIImage, extent: CGRect, opacity: CGFloat) -> CIImage {
        guard opacity > 1e-4,
              let noiseGen = CIFilter(name: "CIRandomGenerator"),
              var noise = noiseGen.outputImage else {
            return image
        }

        // Convert RGB noise to subtle monochrome luminance grain with calibrated opacity.
        if let mono = CIFilter(name: "CIColorMatrix") {
            let luma = CIVector(x: 0.33, y: 0.34, z: 0.33, w: 0)
            mono.setValue(noise, forKey: kCIInputImageKey)
            mono.setValue(luma, forKey: "inputRVector")
            mono.setValue(luma, forKey: "inputGVector")
            mono.setValue(luma, forKey: "inputBVector")
            mono.setValue(CIVector(x: 0, y: 0, z: 0, w: opacity), forKey: "inputAVector")
            if let out = mono.outputImage {
                noise = out
            }
        }

        noise = noise.cropped(to: extent)

        guard let blend = CIFilter(name: "CISoftLightBlendMode") else {
            return image
        }
        blend.setValue(noise, forKey: kCIInputImageKey)
        blend.setValue(image, forKey: kCIInputBackgroundImageKey)
        return (blend.outputImage ?? image).cropped(to: extent)
    }

    private func blend(original: CIImage, filtered: CIImage, intensity: Double) -> CIImage {
        guard let dissolve = CIFilter(name: "CIDissolveTransition") else {
            return filtered
        }
        dissolve.setValue(original, forKey: kCIInputImageKey)
        dissolve.setValue(filtered, forKey: kCIInputTargetImageKey)
        dissolve.setValue(intensity, forKey: kCIInputTimeKey)
        return dissolve.outputImage ?? filtered
    }
}
