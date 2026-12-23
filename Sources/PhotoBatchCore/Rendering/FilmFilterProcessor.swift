import CoreGraphics
import CoreImage
import Foundation

/// Applies analog film-stock inspired color grading, optical halation, and organic grain via CoreImage.
public struct FilmFilterProcessor: Sendable {
    public init() {}

    /// Default analog grain amount (`0.0...1.0`) for each film stock when no explicit override is set.
    public static func defaultGrainAmount(for style: FilmStyleFilter) -> Double {
        switch style {
        case .none: return 0.0
        case .fujiVelvia: return 0.16
        case .fujiProvia: return 0.18
        case .ektachromeE100, .fujiRealaAce: return 0.20
        case .fujiAstia: return 0.22
        case .fujiEterna: return 0.26
        case .fujiClassicChrome, .fujiProNegHi: return 0.28
        case .fujiAcros: return 0.30
        case .kodakGold200: return 0.32
        case .fujiNostalgicNeg: return 0.34
        case .portra400: return 0.36
        case .fujiClassicNeg: return 0.42
        case .ultramax400: return 0.52
        case .ilfordHP5: return 0.60
        case .cinestill800T: return 0.64
        case .caffenol: return 0.66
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
            case .fujiClassicChrome:
                graded = applyFujiClassicChrome(to: image)
            case .fujiClassicNeg:
                graded = applyFujiClassicNeg(to: image)
            case .fujiVelvia:
                graded = applyFujiVelvia(to: image)
            case .fujiProvia:
                graded = applyFujiProvia(to: image)
            case .fujiAstia:
                graded = applyFujiAstia(to: image)
            case .fujiProNegHi:
                graded = applyFujiProNegHi(to: image)
            case .fujiEterna:
                graded = applyFujiEterna(to: image)
            case .fujiAcros:
                graded = applyFujiAcros(to: image, extent: extent)
            case .fujiNostalgicNeg:
                graded = applyFujiNostalgicNeg(to: image)
            case .fujiRealaAce:
                graded = applyFujiRealaAce(to: image, extent: extent)
            case .cinestill800T:
                graded = applyCineStill800T(to: image, extent: extent)
            case .ilfordHP5:
                graded = applyIlfordHP5(to: image)
            case .caffenol:
                graded = applyCaffenol(to: image)
            }

            let croppedGraded = graded.cropped(to: extent)
            if clampedIntensity >= 0.999 {
                result = croppedGraded
            } else {
                result = blend(original: image, filtered: croppedGraded, intensity: clampedIntensity)
                    .cropped(to: extent)
            }
        }

        let effectiveGrainAmount: Double
        if let grainOverride {
            effectiveGrainAmount = max(0.0, min(1.0, grainOverride))
        } else if style != .none {
            effectiveGrainAmount = Self.defaultGrainAmount(for: style) * clampedIntensity
        } else {
            effectiveGrainAmount = 0.0
        }

        let grainOpacity = CGFloat(effectiveGrainAmount * 0.11)
        if grainOpacity > 1e-4 {
            result = applyFilmGrain(to: result, extent: extent, opacity: grainOpacity)
        }

        return result.cropped(to: extent)
    }

    /// Applies warm red-orange analog highlight halation bloom around bright light sources.
    public func applyHalation(to image: CIImage, extent: CGRect, strength: Double) -> CIImage {
        let clamped = max(0.0, min(1.0, strength))
        guard clamped > 1e-4 else { return image }

        // Isolate highlights above ~0.72 luminance by shifting down and scaling up.
        guard let isolate = CIFilter(name: "CIColorMatrix") else { return image }
        let gain: CGFloat = 3.2
        let bias: CGFloat = -2.25
        isolate.setValue(image, forKey: kCIInputImageKey)
        isolate.setValue(CIVector(x: gain, y: 0, z: 0, w: 0), forKey: "inputRVector")
        isolate.setValue(CIVector(x: 0, y: gain, z: 0, w: 0), forKey: "inputGVector")
        isolate.setValue(CIVector(x: 0, y: 0, z: gain, w: 0), forKey: "inputBVector")
        isolate.setValue(CIVector(x: 0, y: 0, z: 0, w: 1), forKey: "inputAVector")
        isolate.setValue(CIVector(x: bias, y: bias, z: bias, w: 0), forKey: "inputBiasVector")
        guard var brightMask = isolate.outputImage?.cropped(to: extent) else { return image }

        // Clamp negatives to 0 before tinting & blurring.
        if let clampFilter = CIFilter(name: "CIColorClamp") {
            clampFilter.setValue(brightMask, forKey: kCIInputImageKey)
            clampFilter.setValue(CIVector(x: 0, y: 0, z: 0, w: 0), forKey: "inputMinComponents")
            clampFilter.setValue(CIVector(x: 1, y: 1, z: 1, w: 1), forKey: "inputMaxComponents")
            if let clampedMask = clampFilter.outputImage {
                brightMask = clampedMask
            }
        }

        // Tint highlight glow warm red-orange (classic anti-halation backing scatter).
        let glowIntensity = CGFloat(clamped * 0.65)
        if let tint = CIFilter(name: "CIColorMatrix") {
            tint.setValue(brightMask, forKey: kCIInputImageKey)
            tint.setValue(CIVector(x: 0.98 * glowIntensity, y: 0.25 * glowIntensity, z: 0, w: 0), forKey: "inputRVector")
            tint.setValue(CIVector(x: 0.24 * glowIntensity, y: 0.14 * glowIntensity, z: 0, w: 0), forKey: "inputGVector")
            tint.setValue(CIVector(x: 0.04 * glowIntensity, y: 0.02 * glowIntensity, z: 0.02 * glowIntensity, w: 0), forKey: "inputBVector")
            tint.setValue(CIVector(x: 0, y: 0, z: 0, w: 1), forKey: "inputAVector")
            if let tinted = tint.outputImage {
                brightMask = tinted
            }
        }

        // Gaussian blur scaled proportionally to image resolution.
        let radius = max(4.0, min(extent.width, extent.height) * CGFloat(0.012 + clamped * 0.016))
        if let blur = CIFilter(name: "CIGaussianBlur") {
            blur.setValue(brightMask.clampedToExtent(), forKey: kCIInputImageKey)
            blur.setValue(radius, forKey: kCIInputRadiusKey)
            if let blurred = blur.outputImage?.cropped(to: extent) {
                brightMask = blurred
            }
        }

        guard let screen = CIFilter(name: "CIScreenBlendMode") else { return image }
        screen.setValue(brightMask, forKey: kCIInputImageKey)
        screen.setValue(image, forKey: kCIInputBackgroundImageKey)
        return (screen.outputImage ?? image).cropped(to: extent)
    }

    // MARK: - Kodak-Inspired Recipes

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

    // MARK: - Fujifilm-Inspired Recipes

    /// Classic Chrome: editorial documentary look—muted reds, subtle cyan skies, deep shadow contrast.
    private func applyFujiClassicChrome(to image: CIImage) -> CIImage {
        var out = applyTemperatureAndTint(image, neutralTemp: 6300, neutralTint: -6)
        out = applyToneCurve(
            out,
            p0: CGPoint(x: 0.0, y: 0.015),
            p1: CGPoint(x: 0.25, y: 0.205),
            p2: CGPoint(x: 0.50, y: 0.50),
            p3: CGPoint(x: 0.75, y: 0.785),
            p4: CGPoint(x: 1.0, y: 0.97)
        )
        out = applyColorBalance(
            out,
            rScale: 0.96, gScale: 1.01, bScale: 1.03,
            rBias: 0.004, gBias: 0.006, bBias: 0.008
        )
        return applyColorControls(out, brightness: 0.0, contrast: 1.10, saturation: 0.78)
    }

    /// Classic Neg.: Superia-inspired hard contrast, warm highlights, and cool green/teal shadows.
    private func applyFujiClassicNeg(to image: CIImage) -> CIImage {
        var out = applyTemperatureAndTint(image, neutralTemp: 6800, neutralTint: -12)
        out = applyToneCurve(
            out,
            p0: CGPoint(x: 0.0, y: 0.01),
            p1: CGPoint(x: 0.25, y: 0.195),
            p2: CGPoint(x: 0.50, y: 0.51),
            p3: CGPoint(x: 0.75, y: 0.81),
            p4: CGPoint(x: 1.0, y: 0.985)
        )
        out = applyColorBalance(
            out,
            rScale: 1.04, gScale: 1.00, bScale: 0.94,
            rBias: -0.006, gBias: 0.015, bBias: 0.012
        )
        return applyColorControls(out, brightness: 0.0, contrast: 1.15, saturation: 0.94)
    }

    /// Velvia: high-saturation slide transparency with lush greens, crimson reds, and crisp deep blacks.
    private func applyFujiVelvia(to image: CIImage) -> CIImage {
        var out = applyTemperatureAndTint(image, neutralTemp: 6550, neutralTint: 6)
        out = applyToneCurve(
            out,
            p0: CGPoint(x: 0.0, y: 0.0),
            p1: CGPoint(x: 0.25, y: 0.20),
            p2: CGPoint(x: 0.50, y: 0.515),
            p3: CGPoint(x: 0.75, y: 0.825),
            p4: CGPoint(x: 1.0, y: 1.0)
        )
        out = applyColorBalance(
            out,
            rScale: 1.04, gScale: 1.03, bScale: 1.02,
            rBias: 0.002, gBias: -0.004, bBias: 0.004
        )
        out = applyVibrance(out, amount: 0.35)
        return applyColorControls(out, brightness: 0.0, contrast: 1.14, saturation: 1.32)
    }

    /// Provia: crisp, faithful daylight standard transparency film.
    private func applyFujiProvia(to image: CIImage) -> CIImage {
        var out = applyToneCurve(
            image,
            p0: CGPoint(x: 0.0, y: 0.005),
            p1: CGPoint(x: 0.25, y: 0.235),
            p2: CGPoint(x: 0.50, y: 0.51),
            p3: CGPoint(x: 0.75, y: 0.79),
            p4: CGPoint(x: 1.0, y: 0.995)
        )
        out = applyVibrance(out, amount: 0.12)
        return applyColorControls(out, brightness: 0.005, contrast: 1.06, saturation: 1.06)
    }

    /// Astia: smooth portrait stock with soft highlight roll-off and flattering natural skin tones.
    private func applyFujiAstia(to image: CIImage) -> CIImage {
        var out = applyTemperatureAndTint(image, neutralTemp: 6680, neutralTint: 4)
        out = applyToneCurve(
            out,
            p0: CGPoint(x: 0.0, y: 0.025),
            p1: CGPoint(x: 0.25, y: 0.26),
            p2: CGPoint(x: 0.50, y: 0.52),
            p3: CGPoint(x: 0.75, y: 0.78),
            p4: CGPoint(x: 1.0, y: 0.975)
        )
        out = applyVibrance(out, amount: 0.18)
        return applyColorControls(out, brightness: 0.015, contrast: 0.96, saturation: 1.04)
    }

    /// PRO Neg. Hi: understated portrait negative with firmer shadow contrast.
    private func applyFujiProNegHi(to image: CIImage) -> CIImage {
        var out = applyTemperatureAndTint(image, neutralTemp: 6580, neutralTint: -2)
        out = applyToneCurve(
            out,
            p0: CGPoint(x: 0.0, y: 0.015),
            p1: CGPoint(x: 0.25, y: 0.215),
            p2: CGPoint(x: 0.50, y: 0.505),
            p3: CGPoint(x: 0.75, y: 0.785),
            p4: CGPoint(x: 1.0, y: 0.97)
        )
        out = applyColorBalance(
            out,
            rScale: 1.01, gScale: 1.00, bScale: 0.98,
            rBias: 0.004, gBias: 0.002, bBias: 0.002
        )
        return applyColorControls(out, brightness: 0.0, contrast: 1.10, saturation: 0.88)
    }

    /// ETERNA: low-contrast, desaturated cinema film with lifted matte shadows and subtle teal tone.
    private func applyFujiEterna(to image: CIImage) -> CIImage {
        var out = applyTemperatureAndTint(image, neutralTemp: 6220, neutralTint: -8)
        out = applyToneCurve(
            out,
            p0: CGPoint(x: 0.0, y: 0.06),
            p1: CGPoint(x: 0.25, y: 0.285),
            p2: CGPoint(x: 0.50, y: 0.51),
            p3: CGPoint(x: 0.75, y: 0.745),
            p4: CGPoint(x: 1.0, y: 0.935)
        )
        out = applyColorBalance(
            out,
            rScale: 0.96, gScale: 1.01, bScale: 1.02,
            rBias: -0.004, gBias: 0.010, bBias: 0.014
        )
        return applyColorControls(out, brightness: 0.01, contrast: 0.85, saturation: 0.72)
    }

    /// ACROS: ultra-sharp silky monochrome with rich micro-contrast and deep tonal separation.
    private func applyFujiAcros(to image: CIImage, extent: CGRect) -> CIImage {
        var out = applyMonochromeMix(image, rWeight: 0.30, gWeight: 0.59, bWeight: 0.11)
        out = applyToneCurve(
            out,
            p0: CGPoint(x: 0.0, y: 0.005),
            p1: CGPoint(x: 0.25, y: 0.205),
            p2: CGPoint(x: 0.50, y: 0.505),
            p3: CGPoint(x: 0.75, y: 0.815),
            p4: CGPoint(x: 1.0, y: 0.995)
        )
        out = applyColorControls(out, brightness: 0.0, contrast: 1.14, saturation: 0.0)
        // Signature ACROS micro-acuity
        if let unsharp = CIFilter(name: "CIUnsharpMask") {
            unsharp.setValue(out, forKey: kCIInputImageKey)
            unsharp.setValue(1.4, forKey: kCIInputRadiusKey)
            unsharp.setValue(0.35, forKey: kCIInputIntensityKey)
            if let crisp = unsharp.outputImage?.cropped(to: extent) {
                out = crisp
            }
        }
        return out
    }

    /// Nostalgic Neg.: 1970s American New Color—warm amber highlights with rich shadow saturation.
    private func applyFujiNostalgicNeg(to image: CIImage) -> CIImage {
        var out = applyTemperatureAndTint(image, neutralTemp: 7350, neutralTint: -6)
        out = applyToneCurve(
            out,
            p0: CGPoint(x: 0.0, y: 0.025),
            p1: CGPoint(x: 0.25, y: 0.235),
            p2: CGPoint(x: 0.50, y: 0.515),
            p3: CGPoint(x: 0.75, y: 0.78),
            p4: CGPoint(x: 1.0, y: 0.96)
        )
        out = applyColorBalance(
            out,
            rScale: 1.06, gScale: 1.02, bScale: 0.90,
            rBias: 0.018, gBias: 0.008, bBias: -0.014
        )
        return applyColorControls(out, brightness: 0.01, contrast: 1.04, saturation: 1.10)
    }

    /// REALA ACE: true-to-life color accuracy with crisp hard highlight gradation.
    private func applyFujiRealaAce(to image: CIImage, extent: CGRect) -> CIImage {
        var out = applyTemperatureAndTint(image, neutralTemp: 6460, neutralTint: 0)
        out = applyToneCurve(
            out,
            p0: CGPoint(x: 0.0, y: 0.008),
            p1: CGPoint(x: 0.25, y: 0.22),
            p2: CGPoint(x: 0.50, y: 0.505),
            p3: CGPoint(x: 0.75, y: 0.81),
            p4: CGPoint(x: 1.0, y: 0.995)
        )
        out = applyColorControls(out, brightness: 0.0, contrast: 1.10, saturation: 1.04)
        if let unsharp = CIFilter(name: "CIUnsharpMask") {
            unsharp.setValue(out, forKey: kCIInputImageKey)
            unsharp.setValue(1.8, forKey: kCIInputRadiusKey)
            unsharp.setValue(0.22, forKey: kCIInputIntensityKey)
            if let crisp = unsharp.outputImage?.cropped(to: extent) {
                out = crisp
            }
        }
        return out
    }

    // MARK: - Cult & Experimental Recipes

    /// CineStill 800T: cool tungsten night-street film with signature warm red-orange highlight halation.
    private func applyCineStill800T(to image: CIImage, extent: CGRect) -> CIImage {
        var out = applyTemperatureAndTint(image, neutralTemp: 5250, neutralTint: -6)
        out = applyToneCurve(
            out,
            p0: CGPoint(x: 0.0, y: 0.02),
            p1: CGPoint(x: 0.25, y: 0.22),
            p2: CGPoint(x: 0.50, y: 0.51),
            p3: CGPoint(x: 0.75, y: 0.805),
            p4: CGPoint(x: 1.0, y: 0.985)
        )
        out = applyColorBalance(
            out,
            rScale: 0.96, gScale: 1.01, bScale: 1.08,
            rBias: -0.008, gBias: 0.006, bBias: 0.016
        )
        out = applyColorControls(out, brightness: 0.0, contrast: 1.12, saturation: 1.10)
        out = applyHalation(to: out, extent: extent, strength: 0.55)
        return out
    }

    /// Ilford HP5 Plus 400: classic British documentary B&W with smooth forgiving midtone grays.
    private func applyIlfordHP5(to image: CIImage) -> CIImage {
        var out = applyMonochromeMix(image, rWeight: 0.29, gWeight: 0.58, bWeight: 0.13)
        out = applyToneCurve(
            out,
            p0: CGPoint(x: 0.0, y: 0.035),
            p1: CGPoint(x: 0.25, y: 0.26),
            p2: CGPoint(x: 0.50, y: 0.51),
            p3: CGPoint(x: 0.75, y: 0.775),
            p4: CGPoint(x: 1.0, y: 0.97)
        )
        return applyColorControls(out, brightness: 0.01, contrast: 1.03, saturation: 0.0)
    }

    /// Caffenol: coffee-developed DIY darkroom monochrome with warm espresso-sepia stain & creamy highlights.
    private func applyCaffenol(to image: CIImage) -> CIImage {
        var out = applyMonochromeMix(image, rWeight: 0.33, gWeight: 0.55, bWeight: 0.12)
        out = applyToneCurve(
            out,
            p0: CGPoint(x: 0.0, y: 0.03),
            p1: CGPoint(x: 0.25, y: 0.215),
            p2: CGPoint(x: 0.50, y: 0.51),
            p3: CGPoint(x: 0.75, y: 0.80),
            p4: CGPoint(x: 1.0, y: 0.965)
        )
        // Warm coffee-stain silver-gelatin split: rich espresso shadows -> warm sepia midtones -> creamy parchment whites.
        out = applyColorBalance(
            out,
            rScale: 1.06, gScale: 0.95, bScale: 0.78,
            rBias: 0.032, gBias: 0.018, bBias: 0.002
        )
        return applyColorControls(out, brightness: 0.005, contrast: 1.12, saturation: 1.0)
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

    private func applyVibrance(_ image: CIImage, amount: Double) -> CIImage {
        guard let filter = CIFilter(name: "CIVibrance") else { return image }
        filter.setValue(image, forKey: kCIInputImageKey)
        filter.setValue(amount, forKey: "inputAmount")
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
