import CoreGraphics
import CoreImage
import Foundation

/// Renders procedural analog film Light Leaks, subtle vintage Dust & Scratches,
/// and 90s point-and-shoot glowing 7-segment Quartz LED Date Stamps.
public struct AnalogOverlayRenderer: Sendable {
    public init() {}

    // MARK: - Light Leaks & Dust/Scratches

    public func applyAnalogOverlays(_ options: AnalogOverlayOptions, to image: CIImage) -> CIImage {
        guard !options.isIdentity else { return image }
        let extent = image.extent
        guard extent.width >= 4, extent.height >= 4 else { return image }

        var output = image

        if options.lightLeakIntensity > 1e-4 {
            output = applyLightLeak(
                style: options.lightLeakStyle,
                intensity: max(0.0, min(1.0, options.lightLeakIntensity)),
                seed: options.seed,
                to: output,
                extent: extent
            )
        }

        if options.dustIntensity > 1e-4 {
            output = applyDustAndScratches(
                intensity: max(0.0, min(1.0, options.dustIntensity)),
                seed: options.seed,
                to: output,
                extent: extent
            )
        }

        return output.cropped(to: extent)
    }

    private func applyLightLeak(
        style: LightLeakStyle,
        intensity: Double,
        seed: Int,
        to image: CIImage,
        extent: CGRect
    ) -> CIImage {
        // Render smooth organic light-leak gradient layer at compact resolution (up to 720px) and scale cleanly
        let scale = min(1.0, 720.0 / max(extent.width, extent.height))
        let w = max(32, Int((extent.width * scale).rounded()))
        let h = max(32, Int((extent.height * scale).rounded()))
        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()

        guard let ctx = CGContext(
            data: nil,
            width: w,
            height: h,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return image
        }

        ctx.clear(CGRect(x: 0, y: 0, width: w, height: h))
        ctx.setBlendMode(.screen)

        var rng = SeededPRNG(seed: UInt64(bitPattern: Int64(seed)) ^ 0xA51E_9C37)
        let fw = CGFloat(w)
        let fh = CGFloat(h)
        let diag = hypot(fw, fh)
        let jitterX = CGFloat(rng.nextUnit() - 0.5) * 0.14
        let jitterY = CGFloat(rng.nextUnit() - 0.5) * 0.18

        func drawBlob(
            center: CGPoint,
            radius: CGFloat,
            stretchX: CGFloat = 1.0,
            stretchY: CGFloat = 1.0,
            colors: [(CGFloat, CGFloat, CGFloat, CGFloat)]
        ) {
            let cgColors = colors.map {
                CGColor(srgbRed: $0.0, green: $0.1, blue: $0.2, alpha: $0.3 * CGFloat(intensity))
            } as CFArray
            let locations: [CGFloat] = colors.enumerated().map {
                CGFloat($0.offset) / CGFloat(max(1, colors.count - 1))
            }
            guard let gradient = CGGradient(colorsSpace: colorSpace, colors: cgColors, locations: locations) else {
                return
            }
            ctx.saveGState()
            ctx.translateBy(x: center.x, y: center.y)
            ctx.scaleBy(x: stretchX, y: stretchY)
            ctx.drawRadialGradient(
                gradient,
                startCenter: .zero,
                startRadius: 0,
                endCenter: .zero,
                endRadius: radius,
                options: [.drawsAfterEndLocation]
            )
            ctx.restoreGState()
        }

        switch style {
        case .warmEdge:
            // Vertical glowing amber/tangerine strip hugging the right/left film rebate
            let rightSide = (seed % 2 == 0)
            let edgeX = rightSide ? fw * (0.97 + jitterX * 0.25) : fw * (0.03 + jitterX * 0.25)
            drawBlob(
                center: CGPoint(x: edgeX, y: fh * (0.52 + jitterY)),
                radius: diag * 0.42,
                stretchX: 0.55,
                stretchY: 1.45,
                colors: [
                    (1.00, 0.72, 0.26, 0.85),
                    (0.98, 0.34, 0.08, 0.55),
                    (0.75, 0.08, 0.04, 0.18),
                    (0.0, 0.0, 0.0, 0.0)
                ]
            )
            drawBlob(
                center: CGPoint(x: edgeX, y: fh * (0.18 - jitterY * 0.6)),
                radius: diag * 0.26,
                stretchX: 0.75,
                stretchY: 1.1,
                colors: [
                    (1.00, 0.90, 0.52, 0.68),
                    (1.00, 0.45, 0.12, 0.28),
                    (0.0, 0.0, 0.0, 0.0)
                ]
            )

        case .crimsonFlare:
            // Deep ruby-crimson film-back leak sweeping across top-left & bottom-right
            drawBlob(
                center: CGPoint(x: fw * (0.08 + jitterX * 0.4), y: fh * (0.82 + jitterY * 0.4)),
                radius: diag * 0.48,
                stretchX: 1.15,
                stretchY: 0.78,
                colors: [
                    (1.00, 0.22, 0.16, 0.88),
                    (0.86, 0.07, 0.14, 0.46),
                    (0.0, 0.0, 0.0, 0.0)
                ]
            )
            drawBlob(
                center: CGPoint(x: fw * (0.94 - jitterX * 0.3), y: fh * (0.16 - jitterY * 0.3)),
                radius: diag * 0.32,
                stretchX: 0.9,
                stretchY: 0.9,
                colors: [
                    (1.00, 0.58, 0.18, 0.65),
                    (0.92, 0.14, 0.10, 0.26),
                    (0.0, 0.0, 0.0, 0.0)
                ]
            )

        case .rainbowPrism:
            // Vintage lens flare prism: warm gold, magenta, and cyan-blue spectral bands
            drawBlob(
                center: CGPoint(x: fw * (0.06 + jitterX * 0.3), y: fh * (0.65 + jitterY * 0.4)),
                radius: diag * 0.40,
                stretchX: 0.7,
                stretchY: 1.3,
                colors: [
                    (1.00, 0.78, 0.28, 0.75),
                    (0.96, 0.28, 0.52, 0.45),
                    (0.24, 0.58, 0.96, 0.22),
                    (0.0, 0.0, 0.0, 0.0)
                ]
            )
            drawBlob(
                center: CGPoint(x: fw * (0.92 - jitterX * 0.3), y: fh * (0.28 - jitterY * 0.3)),
                radius: diag * 0.34,
                stretchX: 0.85,
                stretchY: 1.15,
                colors: [
                    (0.32, 0.85, 0.98, 0.55),
                    (0.75, 0.32, 0.92, 0.26),
                    (0.0, 0.0, 0.0, 0.0)
                ]
            )

        case .subtleCorner:
            // Gentle honey-amber light kiss in top-right corner
            drawBlob(
                center: CGPoint(x: fw * (0.96 + jitterX * 0.2), y: fh * (0.92 + jitterY * 0.2)),
                radius: diag * 0.38,
                stretchX: 1.05,
                stretchY: 0.95,
                colors: [
                    (1.00, 0.80, 0.42, 0.72),
                    (0.96, 0.46, 0.14, 0.34),
                    (0.0, 0.0, 0.0, 0.0)
                ]
            )
        }

        guard let cgLeak = ctx.makeImage() else { return image }
        let leakCI = CIImage(cgImage: cgLeak)
            .transformed(by: CGAffineTransform(
                scaleX: extent.width / CGFloat(w),
                y: extent.height / CGFloat(h)
            ))
            .transformed(by: CGAffineTransform(translationX: extent.origin.x, y: extent.origin.y))
            .cropped(to: extent)

        guard let screen = CIFilter(name: "CIScreenBlendMode") else {
            return leakCI.composited(over: image)
        }
        screen.setValue(leakCI, forKey: kCIInputImageKey)
        screen.setValue(image, forKey: kCIInputBackgroundImageKey)
        return (screen.outputImage ?? image).cropped(to: extent)
    }

    private func applyDustAndScratches(
        intensity: Double,
        seed: Int,
        to image: CIImage,
        extent: CGRect
    ) -> CIImage {
        let maxDim: CGFloat = 1400.0
        let scale = min(1.0, maxDim / max(extent.width, extent.height))
        let w = max(64, Int((extent.width * scale).rounded()))
        let h = max(64, Int((extent.height * scale).rounded()))
        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()

        guard let ctx = CGContext(
            data: nil,
            width: w,
            height: h,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return image
        }

        ctx.clear(CGRect(x: 0, y: 0, width: w, height: h))
        ctx.setAllowsAntialiasing(true)
        ctx.setShouldAntialias(true)

        var rng = SeededPRNG(seed: UInt64(bitPattern: Int64(seed)) ^ 0xD057_5C2A)
        let fw = CGFloat(w)
        let fh = CGFloat(h)

        // 1. Microscopic bright negative dust specks
        let speckCount = Int(35 + intensity * 120)
        for _ in 0..<speckCount {
            let x = CGFloat(rng.nextUnit()) * fw
            let y = CGFloat(rng.nextUnit()) * fh
            let radius = CGFloat(0.45 + pow(rng.nextUnit(), 2.4) * 2.1)
            let alpha = CGFloat((0.18 + rng.nextUnit() * 0.52) * intensity)
            ctx.setFillColor(CGColor(srgbRed: 0.96, green: 0.94, blue: 0.90, alpha: alpha))
            ctx.fillEllipse(in: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2))
        }

        // 2. Delicate curved vintage lint fibers
        let fiberCount = Int(3 + intensity * 10)
        ctx.setLineCap(.round)
        for _ in 0..<fiberCount {
            let startX = CGFloat(rng.nextUnit()) * fw
            let startY = CGFloat(rng.nextUnit()) * fh
            let length = CGFloat(8.0 + rng.nextUnit() * 24.0)
            let angle = CGFloat(rng.nextUnit() * .pi * 2.0)
            let endX = startX + cos(angle) * length
            let endY = startY + sin(angle) * length
            let ctrlX = (startX + endX) * 0.5 + CGFloat(rng.nextUnit() - 0.5) * length * 0.7
            let ctrlY = (startY + endY) * 0.5 + CGFloat(rng.nextUnit() - 0.5) * length * 0.7
            let alpha = CGFloat((0.15 + rng.nextUnit() * 0.35) * intensity)

            ctx.setStrokeColor(CGColor(srgbRed: 0.95, green: 0.93, blue: 0.88, alpha: alpha))
            ctx.setLineWidth(CGFloat(0.55 + rng.nextUnit() * 0.65))
            ctx.beginPath()
            ctx.move(to: CGPoint(x: startX, y: startY))
            ctx.addQuadCurve(to: CGPoint(x: endX, y: endY), control: CGPoint(x: ctrlX, y: ctrlY))
            ctx.strokePath()
        }

        // 3. Subtle vertical 35mm transport roller hairline scratches (only when intensity > 0.25)
        if intensity > 0.25 {
            let scratchCount = Int(1 + (intensity - 0.25) * 4)
            for _ in 0..<scratchCount {
                let x = CGFloat(rng.nextUnit()) * fw
                let y0 = CGFloat(rng.nextUnit()) * fh * 0.4
                let y1 = y0 + fh * CGFloat(0.35 + rng.nextUnit() * 0.65)
                let alpha = CGFloat((0.06 + rng.nextUnit() * 0.14) * intensity)
                ctx.setStrokeColor(CGColor(srgbRed: 0.96, green: 0.94, blue: 0.90, alpha: alpha))
                ctx.setLineWidth(0.6)
                ctx.beginPath()
                ctx.move(to: CGPoint(x: x, y: y0))
                ctx.addLine(to: CGPoint(x: x + CGFloat(rng.nextUnit() - 0.5) * 2.0, y: min(fh, y1)))
                ctx.strokePath()
            }
        }

        guard let cgDust = ctx.makeImage() else { return image }
        let dustCI = CIImage(cgImage: cgDust)
            .transformed(by: CGAffineTransform(
                scaleX: extent.width / CGFloat(w),
                y: extent.height / CGFloat(h)
            ))
            .transformed(by: CGAffineTransform(translationX: extent.origin.x, y: extent.origin.y))
            .cropped(to: extent)

        guard let screen = CIFilter(name: "CIScreenBlendMode") else {
            return dustCI.composited(over: image)
        }
        screen.setValue(dustCI, forKey: kCIInputImageKey)
        screen.setValue(image, forKey: kCIInputBackgroundImageKey)
        return (screen.outputImage ?? image).cropped(to: extent)
    }

    // MARK: - 90s Point-and-Shoot Glowing 7-Segment Quartz LED Date Stamp

    public func applyQuartzDateStamp(
        _ options: QuartzDateOptions,
        date: Date?,
        to image: CIImage
    ) -> CIImage {
        guard options.enabled else { return image }
        let extent = image.extent
        guard extent.width >= 32, extent.height >= 32 else { return image }

        let targetDate = date ?? Date()
        let text = formatQuartzDate(targetDate, format: options.format)

        let canvasW = max(1, Int(extent.width.rounded()))
        let canvasH = max(1, Int(extent.height.rounded()))
        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()

        guard let ctx = CGContext(
            data: nil,
            width: canvasW,
            height: canvasH,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return image
        }

        ctx.clear(CGRect(x: 0, y: 0, width: canvasW, height: canvasH))
        ctx.setAllowsAntialiasing(true)
        ctx.setShouldAntialias(true)

        let refEdge = min(extent.width, extent.height)
        let digitH = max(10.0, (refEdge * 0.036).rounded())
        let digitW = digitH * 0.56
        let segThick = max(1.6, digitH * 0.13)
        let charGap = digitW * 0.34
        let spaceW = digitW * 0.58
        let apostropheW = digitW * 0.34

        // Measure total string width
        var totalWidth: CGFloat = 0
        let chars = Array(text)
        for (i, ch) in chars.enumerated() {
            switch ch {
            case " ": totalWidth += spaceW
            case "'": totalWidth += apostropheW
            default: totalWidth += digitW
            }
            if i + 1 < chars.count {
                totalWidth += charGap
            }
        }

        // Classic bottom-right 90s point-and-shoot placement
        let insetRight = max(12.0, (refEdge * 0.055).rounded())
        let insetBottom = max(10.0, (refEdge * 0.048).rounded())
        let originX = max(8.0, extent.width - insetRight - totalWidth)
        let originY = insetBottom

        let led = options.color.rgbColor
        let coreColor = CGColor(
            srgbRed: min(1.0, led.red * 1.05),
            green: min(1.0, led.green * 1.12),
            blue: min(1.0, led.blue + 0.12),
            alpha: CGFloat(max(0.2, min(1.0, options.opacity)))
        )
        ctx.setFillColor(coreColor)

        // Slight italic shear (classic Contax T2 / Olympus mju II quartz back look)
        ctx.saveGState()
        ctx.translateBy(x: originX, y: originY)
        ctx.concatenate(CGAffineTransform(a: 1.0, b: 0.0, c: 0.08, d: 1.0, tx: 0, ty: 0))

        var cursorX: CGFloat = 0
        for ch in chars {
            switch ch {
            case " ":
                cursorX += spaceW + charGap
            case "'":
                // Small glowing LED apostrophe in top-right
                let tickRect = CGRect(
                    x: cursorX + apostropheW * 0.3,
                    y: digitH - segThick * 2.2,
                    width: segThick * 1.05,
                    height: segThick * 2.0
                )
                ctx.fill(tickRect)
                cursorX += apostropheW + charGap
            default:
                drawSevenSegmentDigit(
                    ch,
                    in: CGRect(x: cursorX, y: 0, width: digitW, height: digitH),
                    thickness: segThick,
                    context: ctx
                )
                cursorX += digitW + charGap
            }
        }
        ctx.restoreGState()

        guard let cgDigits = ctx.makeImage() else { return image }
        let sharpLED = CIImage(cgImage: cgDigits)
            .transformed(by: CGAffineTransform(translationX: extent.origin.x, y: extent.origin.y))
            .cropped(to: extent)

        // Composite warm optical glow via Screen, then crisp glowing LED core over it so digits stay crisp even on bright daylight surfaces
        var result = image
        let glowStrength = max(0.0, min(1.0, options.glowIntensity))
        if glowStrength > 1e-3, let blur = CIFilter(name: "CIGaussianBlur") {
            let bloomTint = CIImage(color: CIColor(red: led.red, green: led.green * 0.65, blue: led.blue * 0.35, alpha: 1.0))
                .cropped(to: extent)
            let tintedSource: CIImage
            if let srcIn = CIFilter(name: "CISourceInCompositing") {
                srcIn.setValue(bloomTint, forKey: kCIInputImageKey)
                srcIn.setValue(sharpLED, forKey: kCIInputBackgroundImageKey)
                tintedSource = (srcIn.outputImage ?? sharpLED).cropped(to: extent)
            } else {
                tintedSource = sharpLED
            }

            let radius = max(2.0, refEdge * 0.009 * CGFloat(0.5 + glowStrength))
            blur.setValue(tintedSource, forKey: kCIInputImageKey)
            blur.setValue(radius, forKey: kCIInputRadiusKey)
            if let blurred = blur.outputImage?.cropped(to: extent),
               let alphaMatrix = CIFilter(name: "CIColorMatrix") {
                alphaMatrix.setValue(blurred, forKey: kCIInputImageKey)
                alphaMatrix.setValue(CIVector(x: 1, y: 0, z: 0, w: 0), forKey: "inputRVector")
                alphaMatrix.setValue(CIVector(x: 0, y: 1, z: 0, w: 0), forKey: "inputGVector")
                alphaMatrix.setValue(CIVector(x: 0, y: 0, z: 1, w: 0), forKey: "inputBVector")
                alphaMatrix.setValue(CIVector(x: 0, y: 0, z: 0, w: CGFloat(glowStrength * 1.15)), forKey: "inputAVector")
                if let glowLayer = alphaMatrix.outputImage?.cropped(to: extent),
                   let screen = CIFilter(name: "CIScreenBlendMode") {
                    screen.setValue(glowLayer, forKey: kCIInputImageKey)
                    screen.setValue(result, forKey: kCIInputBackgroundImageKey)
                    result = (screen.outputImage ?? result).cropped(to: extent)
                }
            }
        }

        return sharpLED.composited(over: result).cropped(to: extent)
    }

    public func formatQuartzDate(_ date: Date, format: QuartzDateFormat) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        let comps = calendar.dateComponents([.year, .month, .day], from: date)
        let yy = String(format: "%02d", (comps.year ?? 2026) % 100)
        let mm = String(format: "%02d", comps.month ?? 1)
        let dd = String(format: "%02d", comps.day ?? 1)

        switch format {
        case .yyMMdd: return "'\(yy) \(mm) \(dd)"
        case .mmDDyy: return "\(mm) \(dd) '\(yy)"
        case .ddMMyy: return "\(dd) \(mm) '\(yy)"
        }
    }

    // 7-segment bitmask: [A(top), B(topRight), C(botRight), D(bot), E(botLeft), F(topLeft), G(mid)]
    private func drawSevenSegmentDigit(_ ch: Character, in rect: CGRect, thickness t: CGFloat, context ctx: CGContext) {
        let mask: UInt8
        switch ch {
        case "0": mask = 0b0111111
        case "1": mask = 0b0000110
        case "2": mask = 0b1011011
        case "3": mask = 0b1001111
        case "4": mask = 0b1100110
        case "5": mask = 0b1101101
        case "6": mask = 0b1111101
        case "7": mask = 0b0000111
        case "8": mask = 0b1111111
        case "9": mask = 0b1101111
        default: return
        }

        let gap = t * 0.28
        let halfH = rect.height * 0.5
        let x0 = rect.minX
        let x1 = rect.maxX
        let y0 = rect.minY
        let yMid = rect.minY + halfH
        let y1 = rect.maxY

        func fillHSeg(yCenter: CGFloat) {
            let r = CGRect(
                x: x0 + t * 0.65 + gap,
                y: yCenter - t * 0.5,
                width: max(1, rect.width - t * 1.3 - gap * 2),
                height: t
            )
            ctx.addPath(CGPath(roundedRect: r, cornerWidth: t * 0.42, cornerHeight: t * 0.42, transform: nil))
            ctx.fillPath()
        }

        func fillVSeg(xCenter: CGFloat, yStart: CGFloat, yEnd: CGFloat) {
            let r = CGRect(
                x: xCenter - t * 0.5,
                y: yStart + gap,
                width: t,
                height: max(1, (yEnd - yStart) - gap * 2)
            )
            ctx.addPath(CGPath(roundedRect: r, cornerWidth: t * 0.42, cornerHeight: t * 0.42, transform: nil))
            ctx.fillPath()
        }

        if (mask & 0b0000001) != 0 { fillHSeg(yCenter: y1 - t * 0.5) } // A top
        if (mask & 0b0000010) != 0 { fillVSeg(xCenter: x1 - t * 0.5, yStart: yMid + t * 0.25, yEnd: y1 - t * 0.5) } // B top-right
        if (mask & 0b0000100) != 0 { fillVSeg(xCenter: x1 - t * 0.5, yStart: y0 + t * 0.5, yEnd: yMid - t * 0.25) } // C bot-right
        if (mask & 0b0001000) != 0 { fillHSeg(yCenter: y0 + t * 0.5) } // D bottom
        if (mask & 0b0010000) != 0 { fillVSeg(xCenter: x0 + t * 0.5, yStart: y0 + t * 0.5, yEnd: yMid - t * 0.25) } // E bot-left
        if (mask & 0b0100000) != 0 { fillVSeg(xCenter: x0 + t * 0.5, yStart: yMid + t * 0.25, yEnd: y1 - t * 0.5) } // F top-left
        if (mask & 0b1000000) != 0 { fillHSeg(yCenter: yMid) } // G middle
    }
}

/// Deterministic XorShift64* PRNG so procedural light leaks & dust remain 100% stable across slider drags.
private struct SeededPRNG {
    private var state: UInt64

    init(seed: UInt64) {
        self.state = seed == 0 ? 0x9E37_79B9_7F4A_7C15 : seed
    }

    mutating func nextUInt64() -> UInt64 {
        state ^= state >> 12
        state ^= state << 25
        state ^= state >> 27
        return state &* 0x2545_F491_4F6C_DD1D
    }

    mutating func nextUnit() -> Double {
        Double(nextUInt64() >> 11) / Double(1 << 53)
    }
}
