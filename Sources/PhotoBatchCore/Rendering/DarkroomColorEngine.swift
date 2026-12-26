import CoreGraphics
import CoreImage
import Foundation

/// GPU-accelerated CoreImage color engine executing RGB/Master spline Tone Curves
/// and the 6-band HSL Selective Color Mixer in a single hardware-interpolated 3D Color Cube LUT pass.
public struct DarkroomColorEngine: Sendable {
    public init() {}

    /// Applies `toneCurves` and `hslMixer` to `image` in a single `CIColorCubeWithColorSpace` pass.
    public func apply(
        toneCurves: ToneCurveChannels,
        hslMixer: HSLColorMixer,
        to image: CIImage
    ) -> CIImage {
        let hasCurves = !toneCurves.isIdentity
        let hasHSL = !hslMixer.isIdentity
        guard hasCurves || hasHSL else { return image }

        let dimension = 32
        let cubeData = buildCubeData(
            dimension: dimension,
            toneCurves: hasCurves ? toneCurves : nil,
            hslMixer: hasHSL ? hslMixer : nil
        )

        guard let filter = CIFilter(name: "CIColorCubeWithColorSpace") else {
            return image
        }
        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        filter.setValue(image, forKey: kCIInputImageKey)
        filter.setValue(dimension, forKey: "inputCubeDimension")
        filter.setValue(cubeData, forKey: "inputCubeData")
        filter.setValue(colorSpace, forKey: "inputColorSpace")
        return filter.outputImage ?? image
    }

    // MARK: - 3D Color Cube Construction

    private func buildCubeData(
        dimension: Int,
        toneCurves: ToneCurveChannels?,
        hslMixer: HSLColorMixer?
    ) -> Data {
        let count = dimension * dimension * dimension * 4
        var floats = [Float](repeating: 0, count: count)
        let denom = Double(dimension - 1)

        // Pre-sample 1D LUTs for tone curves so inner loop stays ultra-fast
        var masterLUT = [Double](repeating: 0, count: dimension)
        var redLUT = [Double](repeating: 0, count: dimension)
        var greenLUT = [Double](repeating: 0, count: dimension)
        var blueLUT = [Double](repeating: 0, count: dimension)

        if let curves = toneCurves {
            for i in 0..<dimension {
                let t = Double(i) / denom
                masterLUT[i] = curves.master.evaluate(at: t)
                redLUT[i] = curves.master.evaluate(at: curves.red.evaluate(at: t))
                greenLUT[i] = curves.master.evaluate(at: curves.green.evaluate(at: t))
                blueLUT[i] = curves.master.evaluate(at: curves.blue.evaluate(at: t))
            }
        } else {
            for i in 0..<dimension {
                let t = Double(i) / denom
                redLUT[i] = t
                greenLUT[i] = t
                blueLUT[i] = t
            }
        }

        // Pre-extract active HSL bands to skip zero-adjustment bands completely
        let activeBands: [(center: Double, halfWidth: Double, adj: HSLAdjustment)]
        if let mixer = hslMixer {
            activeBands = HSLColorBand.allCases.compactMap { band in
                let adj = mixer[band]
                return adj.isIdentity ? nil : (band.centerHueDegrees, band.featherHalfWidth, adj)
            }
        } else {
            activeBands = []
        }

        var idx = 0
        for bIndex in 0..<dimension {
            let bVal = blueLUT[bIndex]
            for gIndex in 0..<dimension {
                let gVal = greenLUT[gIndex]
                for rIndex in 0..<dimension {
                    var r = redLUT[rIndex]
                    var g = gVal
                    var b = bVal

                    if !activeBands.isEmpty {
                        (r, g, b) = applyHSL(r: r, g: g, b: b, bands: activeBands)
                    }

                    floats[idx] = Float(max(0.0, min(1.0, r)))
                    floats[idx + 1] = Float(max(0.0, min(1.0, g)))
                    floats[idx + 2] = Float(max(0.0, min(1.0, b)))
                    floats[idx + 3] = 1.0
                    idx += 4
                }
            }
        }

        return floats.withUnsafeBufferPointer { Data(buffer: $0) }
    }

    private func applyHSL(
        r: Double,
        g: Double,
        b: Double,
        bands: [(center: Double, halfWidth: Double, adj: HSLAdjustment)]
    ) -> (Double, Double, Double) {
        var (h, s, l) = rgbToHSL(r: r, g: g, b: b)

        // Smoothly attenuate near neutral grays so whites/blacks stay clean
        let chromaGate = min(1.0, s / 0.08)
        guard chromaGate > 1e-4 else {
            return (r, g, b)
        }

        var deltaH = 0.0
        var deltaS = 0.0
        var deltaL = 0.0

        for band in bands {
            var dist = abs(h - band.center)
            if dist > 180.0 { dist = 360.0 - dist }
            if dist < band.halfWidth {
                let weight = 0.5 * (1.0 + cos(.pi * dist / band.halfWidth)) * chromaGate
                deltaH += band.adj.hue * 36.0 * weight
                deltaS += band.adj.saturation * weight
                deltaL += band.adj.luminance * 0.32 * weight
            }
        }

        if abs(deltaH) < 1e-5 && abs(deltaS) < 1e-5 && abs(deltaL) < 1e-5 {
            return (r, g, b)
        }

        h = (h + deltaH).truncatingRemainder(dividingBy: 360.0)
        if h < 0 { h += 360.0 }

        if deltaS >= 0 {
            s = min(1.0, s + (1.0 - s) * deltaS * 0.85)
        } else {
            s = max(0.0, s * (1.0 + deltaS))
        }

        // Preserve highlight/shadow roll-off when shifting luminance
        let lumaEnv = 4.0 * l * (1.0 - l)
        l = max(0.0, min(1.0, l + deltaL * (0.35 + 0.65 * lumaEnv)))

        return hslToRGB(h: h, s: s, l: l)
    }

    private func rgbToHSL(r: Double, g: Double, b: Double) -> (Double, Double, Double) {
        let maxC = max(r, max(g, b))
        let minC = min(r, min(g, b))
        let l = (maxC + minC) * 0.5
        let d = maxC - minC
        if d < 1e-6 {
            return (0.0, 0.0, l)
        }
        let s = l > 0.5 ? d / (2.0 - maxC - minC) : d / (maxC + minC)
        var h: Double
        if maxC == r {
            h = (g - b) / d + (g < b ? 6.0 : 0.0)
        } else if maxC == g {
            h = (b - r) / d + 2.0
        } else {
            h = (r - g) / d + 4.0
        }
        h *= 60.0
        return (h, s, l)
    }

    private func hslToRGB(h: Double, s: Double, l: Double) -> (Double, Double, Double) {
        if s < 1e-6 {
            return (l, l, l)
        }
        let q = l < 0.5 ? l * (1.0 + s) : l + s - l * s
        let p = 2.0 * l - q
        let hk = h / 360.0

        func hue2rgb(_ tIn: Double) -> Double {
            var t = tIn
            if t < 0 { t += 1.0 }
            if t > 1 { t -= 1.0 }
            if t < 1.0 / 6.0 { return p + (q - p) * 6.0 * t }
            if t < 1.0 / 2.0 { return q }
            if t < 2.0 / 3.0 { return p + (q - p) * (2.0 / 3.0 - t) * 6.0 }
            return p
        }

        return (hue2rgb(hk + 1.0 / 3.0), hue2rgb(hk), hue2rgb(hk - 1.0 / 3.0))
    }
}
