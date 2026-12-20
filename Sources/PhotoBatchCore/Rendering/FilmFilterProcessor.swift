import CoreGraphics
import CoreImage
import Foundation

/// Applies analog film-stock inspired color grading and organic grain via CoreImage.
public struct FilmFilterProcessor: Sendable {
    public init() {}

    /// Applies `style` at `intensity` (`0.0...1.0`) to `image`, preserving its exact extent.
    public func apply(
        _ style: FilmStyleFilter,
        intensity: Double = 1.0,
        to image: CIImage
    ) -> CIImage {
        let clampedIntensity = max(0.0, min(1.0, intensity))
        guard style != .none, clampedIntensity > 1e-4 else {
            return image
        }

        let extent = image.extent
        let graded: CIImage

        switch style {
        case .none:
            return image
        case .kodakGold200:
            graded = applyKodakGold200(to: image, extent: extent)
        case .ultramax400:
            graded = applyUltraMax400(to: image, extent: extent)
        case .portra400:
            graded = applyPortra400(to: image, extent: extent)
        case .portra800:
            graded = applyPortra800(to: image, extent: extent)
        case .triX400:
            graded = applyTriX400(to: image, extent: extent)
        case .ektachromeE100:
            graded = applyEktachromeE100(to: image, extent: extent)
        }

        let croppedGraded = graded.cropped(to: extent)
        if clampedIntensity >= 0.999 {
            return croppedGraded
        }

        return blend(original: image, filtered: croppedGraded, intensity: clampedIntensity)
            .cropped(to: extent)
    }

    // MARK: - Film Recipes

    /// Kodak Gold 200: warm golden highlights, sunny nostalgia, rich amber/yellows, gentle shadow warmth.
    private func applyKodakGold200(to image: CIImage, extent: CGRect) -> CIImage {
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
        out = applyColorControls(out, brightness: 0.01, contrast: 1.06, saturation: 1.12)
        out = applyFilmGrain(to: out, extent: extent, opacity: 0.032)
        return out
    }

    /// Kodak UltraMax 400: punchy consumer 400-speed color, crisp blues & reds, higher contrast, medium grain.
    private func applyUltraMax400(to image: CIImage, extent: CGRect) -> CIImage {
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
        out = applyColorControls(out, brightness: 0.0, contrast: 1.14, saturation: 1.22)
        out = applyFilmGrain(to: out, extent: extent, opacity: 0.052)
        return out
    }

    /// Kodak Portra 400: creamy lifted shadows, gentle highlight roll-off, flattering pastel warmth, fine grain.
    private func applyPortra400(to image: CIImage, extent: CGRect) -> CIImage {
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
        out = applyColorControls(out, brightness: 0.02, contrast: 0.95, saturation: 0.92)
        out = applyFilmGrain(to: out, extent: extent, opacity: 0.036)
        return out
    }

    /// Kodak Portra 800: richer low-light warmth in highlights with cool-cyan shadow depth & noticeable 800 grain.
    private func applyPortra800(to image: CIImage, extent: CGRect) -> CIImage {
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
        out = applyColorControls(out, brightness: 0.01, contrast: 1.09, saturation: 1.14)
        out = applyFilmGrain(to: out, extent: extent, opacity: 0.068)
        return out
    }

    /// Kodak Tri-X 400: classic high-contrast panchromatic black-and-white with deep blacks and tactile grain.
    private func applyTriX400(to image: CIImage, extent: CGRect) -> CIImage {
        // Panchromatic red-weighted luminance conversion (brightens skin, deepens blue skies).
        var out = applyMonochromeMix(image, rWeight: 0.36, gWeight: 0.54, bWeight: 0.10)
        out = applyToneCurve(
            out,
            p0: CGPoint(x: 0.0, y: 0.015),
            p1: CGPoint(x: 0.25, y: 0.19),
            p2: CGPoint(x: 0.50, y: 0.50),
            p3: CGPoint(x: 0.75, y: 0.825),
            p4: CGPoint(x: 1.0, y: 0.99)
        )
        out = applyColorControls(out, brightness: 0.0, contrast: 1.18, saturation: 0.0)
        out = applyFilmGrain(to: out, extent: extent, opacity: 0.072)
        return out
    }

    /// Kodak Ektachrome E100: crisp cool daylight slide film with vivid blues/greens, punchy contrast, ultra-fine grain.
    private func applyEktachromeE100(to image: CIImage, extent: CGRect) -> CIImage {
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
        out = applyColorControls(out, brightness: 0.0, contrast: 1.16, saturation: 1.18)
        out = applyFilmGrain(to: out, extent: extent, opacity: 0.020)
        return out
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
