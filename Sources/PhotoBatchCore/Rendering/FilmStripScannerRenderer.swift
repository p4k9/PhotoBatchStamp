import CoreGraphics
import CoreImage
import CoreText
import Foundation

/// High-authenticity 35mm film scan renderer producing physically proportioned Kodak KS-1870 sprocket
/// perforations with scanner backlight optical halation, cut-edge bevel shadows, continuous celluloid
/// emulsion grain & dust, camera/filed-enlarger film gates, neighbor frame peeks, and optically
/// bloomed factory edge markings + 35mm DX barcodes in both Horizontal and Vertical orientations.
public struct FilmStripScannerRenderer: Sendable {
    private let textRenderer: StampTextRenderer

    public init(textRenderer: StampTextRenderer = StampTextRenderer()) {
        self.textRenderer = textRenderer
    }

    /// Composites the complete authentic 35mm film strip scan onto `geometry.canvasSize`.
    public func render(
        adjustedImage: CIImage,
        geometry: StampAnchorGeometry,
        preset: BatchEditPreset
    ) -> CIImage {
        let canvasRect = CGRect(origin: .zero, size: geometry.canvasSize)
        let opts = preset.filmStripFrame
        let imgRect = geometry.imageRect
        let isVertical = opts.orientation.isVertical(for: imgRect.size)
        let seed = UInt64(max(1, opts.frameNumber)) &* 0x9E37_79B9_7F4A_7C15

        // 1. Rich celluloid film base with subtle scanner density falloff & chemical cast
        let baseColor = ColorHexParser.parse(opts.filmBaseColorHex, fallback: RGBAColor(red: 0.063, green: 0.055, blue: 0.047, alpha: 1.0))
        var composed = makeFilmBaseLayer(canvasRect: canvasRect, baseColor: baseColor, style: opts.baseStyle)

        // 2. Optional darkened, softly defocused neighbor frame slivers peeking past inter-frame bars
        if opts.showNeighborFramePeek {
            composed = compositeNeighborFramePeeks(
                adjustedImage: adjustedImage,
                over: composed,
                imageRect: imgRect,
                canvasRect: canvasRect,
                isVertical: isVertical
            )
        }

        // 3. Softly feathered camera gate or hand-filed darkroom negative carrier photo mount
        let gatedPhoto = makeGatedPhotoLayer(
            adjustedImage: adjustedImage,
            imageRect: imgRect,
            canvasRect: canvasRect,
            gateStyle: opts.gateStyle,
            seed: seed
        )
        composed = gatedPhoto.composited(over: composed).cropped(to: canvasRect)

        // 4. Continuous celluloid emulsion grain & subtle scanner glass dust over the entire strip
        if opts.rebateGrainStrength > 1e-3 {
            composed = applyRebateGrainAndDust(
                to: composed,
                canvasRect: canvasRect,
                imageRect: imgRect,
                strength: opts.rebateGrainStrength,
                seed: seed
            )
        }

        // 5. Optically bloomed factory film rebate markings & authentic 35mm DX edge barcode
        if opts.showEdgeMarkings || opts.showDXBarcode {
            if let markingsLayer = makeEdgeMarkingsLayer(
                geometry: geometry,
                preset: preset,
                isVertical: isVertical,
                seed: seed
            ) {
                composed = markingsLayer.composited(over: composed).cropped(to: canvasRect)
            }
        }

        // 6. Authentic Kodak KS-1870 sprocket perforations with optical backlight halation & physical cut edges
        if opts.showSprockets {
            composed = compositeAuthenticSprockets(
                over: composed,
                geometry: geometry,
                options: opts,
                isVertical: isVertical,
                seed: seed
            )
        }

        return composed.cropped(to: canvasRect)
    }

    // MARK: - 1. Film Base Layer

    private func makeFilmBaseLayer(
        canvasRect: CGRect,
        baseColor: RGBAColor,
        style: FilmBaseStyle
    ) -> CIImage {
        let base = CIImage(color: baseColor.ciColor).cropped(to: canvasRect)

        // Subtle organic scanner light falloff across the celluloid base (barely perceptible warmth/density variation)
        let center = CIVector(x: canvasRect.midX, y: canvasRect.midY)
        let outerR = hypot(canvasRect.width, canvasRect.height) * 0.62
        guard let radial = CIFilter(name: "CIRadialGradient") else { return base }

        let liftAlpha: CGFloat = (style == .vintageFaded) ? 0.14 : 0.07
        let innerTint: CIColor
        switch style {
        case .c41Negative, .vintageFaded:
            innerTint = CIColor(red: 0.22, green: 0.15, blue: 0.10, alpha: liftAlpha)
        case .bwSilver:
            innerTint = CIColor(red: 0.16, green: 0.17, blue: 0.18, alpha: liftAlpha)
        case .e6Slide:
            innerTint = CIColor(red: 0.10, green: 0.12, blue: 0.14, alpha: liftAlpha * 0.7)
        }

        radial.setValue(center, forKey: "inputCenter")
        radial.setValue(0.0, forKey: "inputRadius0")
        radial.setValue(outerR, forKey: "inputRadius1")
        radial.setValue(innerTint, forKey: "inputColor0")
        radial.setValue(CIColor(red: 0, green: 0, blue: 0, alpha: 0), forKey: "inputColor1")

        guard let grad = radial.outputImage?.cropped(to: canvasRect) else { return base }
        return grad.composited(over: base).cropped(to: canvasRect)
    }

    // MARK: - 2. Adjacent Neighbor Frame Peek

    private func compositeNeighborFramePeeks(
        adjustedImage: CIImage,
        over background: CIImage,
        imageRect: CGRect,
        canvasRect: CGRect,
        isVertical: Bool
    ) -> CIImage {
        let refEdge = min(imageRect.width, imageRect.height)
        let interFrameBar = max(5.0, (refEdge * 0.038).rounded())

        // Create a softly blurred, subtly darkened version of the photo for neighboring frame edges
        let norm = adjustedImage.transformed(
            by: CGAffineTransform(
                translationX: -adjustedImage.extent.origin.x,
                y: -adjustedImage.extent.origin.y
            )
        )
        var neighbor = norm
        if let controls = CIFilter(name: "CIColorControls") {
            controls.setValue(neighbor, forKey: kCIInputImageKey)
            controls.setValue(-0.18, forKey: kCIInputBrightnessKey)
            controls.setValue(0.85, forKey: kCIInputContrastKey)
            controls.setValue(0.72, forKey: kCIInputSaturationKey)
            if let out = controls.outputImage { neighbor = out }
        }
        if let blur = CIFilter(name: "CIGaussianBlur") {
            blur.setValue(neighbor.clampedToExtent(), forKey: kCIInputImageKey)
            blur.setValue(max(2.0, refEdge * 0.008), forKey: kCIInputRadiusKey)
            if let out = blur.outputImage { neighbor = out.cropped(to: norm.extent) }
        }

        var composed = background

        if isVertical {
            // Top & bottom neighbor slivers
            let sliverH = max(0, imageRect.minY - interFrameBar)
            guard sliverH >= 3 else { return composed }

            let botRect = CGRect(x: imageRect.minX, y: 0, width: imageRect.width, height: sliverH)
            let topRect = CGRect(x: imageRect.minX, y: imageRect.maxY + interFrameBar, width: imageRect.width, height: max(0, canvasRect.height - (imageRect.maxY + interFrameBar)))

            let botNeighbor = neighbor
                .transformed(by: CGAffineTransform(translationX: imageRect.minX, y: botRect.maxY - imageRect.height))
                .cropped(to: botRect)
            let topNeighbor = neighbor
                .transformed(by: CGAffineTransform(translationX: imageRect.minX, y: topRect.minY))
                .cropped(to: topRect)

            composed = botNeighbor.composited(over: composed)
            composed = topNeighbor.composited(over: composed)
        } else {
            // Left & right neighbor slivers
            let sliverW = max(0, imageRect.minX - interFrameBar)
            guard sliverW >= 3 else { return composed }

            let leftRect = CGRect(x: 0, y: imageRect.minY, width: sliverW, height: imageRect.height)
            let rightRect = CGRect(x: imageRect.maxX + interFrameBar, y: imageRect.minY, width: max(0, canvasRect.width - (imageRect.maxX + interFrameBar)), height: imageRect.height)

            let leftNeighbor = neighbor
                .transformed(by: CGAffineTransform(translationX: leftRect.maxX - imageRect.width, y: imageRect.minY))
                .cropped(to: leftRect)
            let rightNeighbor = neighbor
                .transformed(by: CGAffineTransform(translationX: rightRect.minX, y: imageRect.minY))
                .cropped(to: rightRect)

            composed = leftNeighbor.composited(over: composed)
            composed = rightNeighbor.composited(over: composed)
        }

        return composed.cropped(to: canvasRect)
    }

    // MARK: - 3. Physical Camera Gate / Filed Darkroom Carrier Mask

    private func makeGatedPhotoLayer(
        adjustedImage: CIImage,
        imageRect: CGRect,
        canvasRect: CGRect,
        gateStyle: FilmGateStyle,
        seed: UInt64
    ) -> CIImage {
        let positioned = adjustedImage.transformed(
            by: CGAffineTransform(
                translationX: imageRect.origin.x - adjustedImage.extent.origin.x,
                y: imageRect.origin.y - adjustedImage.extent.origin.y
            )
        )

        let w = max(1, Int(canvasRect.width.rounded()))
        let h = max(1, Int(canvasRect.height.rounded()))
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
            return positioned.cropped(to: imageRect)
        }

        ctx.setFillColor(CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
        ctx.setAllowsAntialiasing(true)
        ctx.setShouldAntialias(true)

        let refEdge = min(imageRect.width, imageRect.height)
        ctx.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1))

        switch gateStyle {
        case .cameraGate:
            // Real 35mm camera gate: micro-rounded inner corners (Leica/Nikon/Contax film gate)
            let cornerR = max(2.0, refEdge * 0.0055)
            let path = CGPath(roundedRect: imageRect, cornerWidth: cornerR, cornerHeight: cornerR, transform: nil)
            ctx.addPath(path)
            ctx.fillPath()

        case .filedDarkroom:
            // Organic hand-filed darkroom negative carrier edge with subtle uneven roughness along all 4 sides
            var rng = StripPRNG(seed: seed ^ 0xF11E_D6A7)
            let roughAmp = max(1.2, refEdge * 0.0042)
            let stepsPerEdge = 36
            let path = CGMutablePath()

            func jitter(_ scale: CGFloat = 1.0) -> CGFloat {
                CGFloat(rng.nextUnit() - 0.5) * 2.0 * roughAmp * scale
            }

            // Bottom edge (left -> right)
            path.move(to: CGPoint(x: imageRect.minX + jitter(0.5), y: imageRect.minY + jitter(0.5)))
            for i in 1...stepsPerEdge {
                let t = CGFloat(i) / CGFloat(stepsPerEdge)
                path.addLine(to: CGPoint(x: imageRect.minX + imageRect.width * t, y: imageRect.minY + jitter()))
            }
            // Right edge (bottom -> top)
            for i in 1...stepsPerEdge {
                let t = CGFloat(i) / CGFloat(stepsPerEdge)
                path.addLine(to: CGPoint(x: imageRect.maxX + jitter(), y: imageRect.minY + imageRect.height * t))
            }
            // Top edge (right -> left)
            for i in 1...stepsPerEdge {
                let t = CGFloat(i) / CGFloat(stepsPerEdge)
                path.addLine(to: CGPoint(x: imageRect.maxX - imageRect.width * t, y: imageRect.maxY + jitter()))
            }
            // Left edge (top -> bottom)
            for i in 1..<stepsPerEdge {
                let t = CGFloat(i) / CGFloat(stepsPerEdge)
                path.addLine(to: CGPoint(x: imageRect.minX + jitter(), y: imageRect.maxY - imageRect.height * t))
            }
            path.closeSubpath()
            ctx.addPath(path)
            ctx.fillPath()
        }

        guard let maskCG = ctx.makeImage() else {
            return positioned.cropped(to: imageRect)
        }

        // Gently feather gate mask (~1.4px) to mimic physical optical shutter-gate emulsion roll-off
        var maskCI = CIImage(cgImage: maskCG)
        if let blur = CIFilter(name: "CIGaussianBlur") {
            let feather = max(0.8, min(2.6, refEdge * 0.0014))
            blur.setValue(maskCI.clampedToExtent(), forKey: kCIInputImageKey)
            blur.setValue(feather, forKey: kCIInputRadiusKey)
            if let out = blur.outputImage {
                maskCI = out.cropped(to: canvasRect)
            }
        }

        let clearCanvas = CIImage(color: CIColor(red: 0, green: 0, blue: 0, alpha: 0)).cropped(to: canvasRect)
        guard let blend = CIFilter(name: "CIBlendWithMask") else {
            return positioned.cropped(to: imageRect)
        }
        blend.setValue(positioned.cropped(to: canvasRect), forKey: kCIInputImageKey)
        blend.setValue(clearCanvas, forKey: kCIInputBackgroundImageKey)
        blend.setValue(maskCI, forKey: kCIInputMaskImageKey)
        return (blend.outputImage ?? positioned).cropped(to: canvasRect)
    }

    // MARK: - 4. Continuous Rebate Emulsion Grain & Scanner Micro Dust

    private func applyRebateGrainAndDust(
        to image: CIImage,
        canvasRect: CGRect,
        imageRect: CGRect,
        strength: Double,
        seed: UInt64
    ) -> CIImage {
        let clamped = max(0.0, min(1.0, strength))
        var output = image

        // Fine monochromatic film grain over the dark celluloid rebate (outside imageRect so we don't double-grain the photo)
        if let randomGen = CIFilter(name: "CIRandomGenerator")?.outputImage,
           let monoMatrix = CIFilter(name: "CIColorMatrix") {
            let noiseCrop = randomGen.cropped(to: canvasRect)
            let grainAlpha = CGFloat(0.032 + clamped * 0.055)
            monoMatrix.setValue(noiseCrop, forKey: kCIInputImageKey)
            monoMatrix.setValue(CIVector(x: 0.35, y: 0.35, z: 0.35, w: 0), forKey: "inputRVector")
            monoMatrix.setValue(CIVector(x: 0.35, y: 0.35, z: 0.35, w: 0), forKey: "inputGVector")
            monoMatrix.setValue(CIVector(x: 0.35, y: 0.35, z: 0.35, w: 0), forKey: "inputBVector")
            monoMatrix.setValue(CIVector(x: 0, y: 0, z: 0, w: grainAlpha), forKey: "inputAVector")
            if let grainCI = monoMatrix.outputImage?.cropped(to: canvasRect),
               let softLight = CIFilter(name: "CISoftLightBlendMode") {
                softLight.setValue(grainCI, forKey: kCIInputImageKey)
                softLight.setValue(output, forKey: kCIInputBackgroundImageKey)
                if let grained = softLight.outputImage?.cropped(to: canvasRect) {
                    output = grained
                }
            }
        }

        // Microscopic subtle white scanner glass dust flecks specifically on the celluloid rails
        let maxDim: CGFloat = 1200.0
        let scale = min(1.0, maxDim / max(canvasRect.width, canvasRect.height))
        let w = max(64, Int((canvasRect.width * scale).rounded()))
        let h = max(64, Int((canvasRect.height * scale).rounded()))
        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()

        if let ctx = CGContext(
            data: nil,
            width: w,
            height: h,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) {
            ctx.clear(CGRect(x: 0, y: 0, width: w, height: h))
            let scaledImgRect = CGRect(
                x: imageRect.minX * scale,
                y: imageRect.minY * scale,
                width: imageRect.width * scale,
                height: imageRect.height * scale
            )

            var rng = StripPRNG(seed: seed ^ 0xD057_35AA)
            let dustCount = Int(25 + clamped * 65)
            for _ in 0..<dustCount {
                let x = CGFloat(rng.nextUnit()) * CGFloat(w)
                let y = CGFloat(rng.nextUnit()) * CGFloat(h)
                // Keep scanner dust mainly on the celluloid rails/edges
                if scaledImgRect.insetBy(dx: 8, dy: 8).contains(CGPoint(x: x, y: y)) {
                    continue
                }
                let r = CGFloat(0.4 + pow(rng.nextUnit(), 2.6) * 1.45)
                let alpha = CGFloat((0.10 + rng.nextUnit() * 0.28) * clamped)
                ctx.setFillColor(CGColor(srgbRed: 0.92, green: 0.89, blue: 0.84, alpha: alpha))
                ctx.fillEllipse(in: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
            }

            if let dustCG = ctx.makeImage() {
                let dustCI = CIImage(cgImage: dustCG)
                    .transformed(by: CGAffineTransform(scaleX: canvasRect.width / CGFloat(w), y: canvasRect.height / CGFloat(h)))
                    .cropped(to: canvasRect)
                output = dustCI.composited(over: output).cropped(to: canvasRect)
            }
        }

        return output.cropped(to: canvasRect)
    }

    // MARK: - 5. Authentic Kodak KS-1870 Scanned Sprocket Perforations + Optical Halation

    private func compositeAuthenticSprockets(
        over background: CIImage,
        geometry: StampAnchorGeometry,
        options: FilmStripFrameOptions,
        isVertical: Bool,
        seed: UInt64
    ) -> CIImage {
        let canvasRect = CGRect(origin: .zero, size: geometry.canvasSize)
        let imgRect = geometry.imageRect
        let w = max(1, Int(canvasRect.width.rounded()))
        let h = max(1, Int(canvasRect.height.rounded()))
        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()

        // Compute exact Kodak KS-1870 sprocket hole rectangles
        // Real 35mm standard: 8 perforations per 36mm full frame (4.75mm pitch),
        // hole size 1.98mm along-strip × 2.80mm across-rail (aspect 0.707), 0.50mm corner radius.
        let holes = computeSprocketHoles(
            canvasSize: geometry.canvasSize,
            imageRect: imgRect,
            isVertical: isVertical,
            seed: seed
        )
        guard !holes.isEmpty else { return background }

        var composed = background

        // PASS A: Real Scanner Backlight Optical Halation (soft white/warm glow bleeding onto dark celluloid around holes!)
        if options.sprocketBacking == .scannerBacklight, options.backlightBloom > 1e-3 {
            if let bloomMaskCtx = CGContext(
                data: nil,
                width: w,
                height: h,
                bitsPerComponent: 8,
                bytesPerRow: 0,
                space: colorSpace,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) {
                bloomMaskCtx.clear(CGRect(x: 0, y: 0, width: w, height: h))
                let bloomTint = options.baseStyle == .bwSilver
                    ? CGColor(srgbRed: 0.90, green: 0.92, blue: 0.96, alpha: 1.0)
                    : CGColor(srgbRed: 1.00, green: 0.90, blue: 0.76, alpha: 1.0)
                bloomMaskCtx.setFillColor(bloomTint)

                for hole in holes {
                    let expanded = hole.rect.insetBy(dx: -hole.cornerRadius * 0.12, dy: -hole.cornerRadius * 0.12)
                    let path = CGPath(roundedRect: expanded, cornerWidth: hole.cornerRadius, cornerHeight: hole.cornerRadius, transform: nil)
                    bloomMaskCtx.addPath(path)
                    bloomMaskCtx.fillPath()
                }

                if let rawMaskCG = bloomMaskCtx.makeImage() {
                    let rawCI = CIImage(cgImage: rawMaskCG)
                    let refEdge = min(imgRect.width, imgRect.height)
                    let bloomStrength = CGFloat(max(0.0, min(1.0, options.backlightBloom)))

                    // Dual-radius optical bloom: tight intense edge scatter + wider subtle scanner lamp flare
                    let radii: [(radius: CGFloat, alpha: CGFloat)] = [
                        (max(2.5, refEdge * 0.0065), 0.52 * bloomStrength),
                        (max(6.0, refEdge * 0.018), 0.24 * bloomStrength)
                    ]

                    for pass in radii {
                        if let blur = CIFilter(name: "CIGaussianBlur") {
                            blur.setValue(rawCI, forKey: kCIInputImageKey)
                            blur.setValue(pass.radius, forKey: kCIInputRadiusKey)
                            if let blurred = blur.outputImage?.cropped(to: canvasRect),
                               let matrix = CIFilter(name: "CIColorMatrix") {
                                matrix.setValue(blurred, forKey: kCIInputImageKey)
                                matrix.setValue(CIVector(x: 1, y: 0, z: 0, w: 0), forKey: "inputRVector")
                                matrix.setValue(CIVector(x: 0, y: 1, z: 0, w: 0), forKey: "inputGVector")
                                matrix.setValue(CIVector(x: 0, y: 0, z: 1, w: 0), forKey: "inputBVector")
                                matrix.setValue(CIVector(x: 0, y: 0, z: 0, w: pass.alpha), forKey: "inputAVector")
                                if let halo = matrix.outputImage?.cropped(to: canvasRect),
                                   let screen = CIFilter(name: "CIScreenBlendMode") {
                                    screen.setValue(halo, forKey: kCIInputImageKey)
                                    screen.setValue(composed, forKey: kCIInputBackgroundImageKey)
                                    composed = (screen.outputImage ?? composed).cropped(to: canvasRect)
                                }
                            }
                        }
                    }
                }
            }
        }

        // PASS B: Physical Cut Sprocket Cavities (gradient scanner backlight, inner cut-edge shadow, polyester specular rim)
        guard let ctx = CGContext(
            data: nil,
            width: w,
            height: h,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return composed
        }

        ctx.clear(CGRect(x: 0, y: 0, width: w, height: h))
        ctx.setAllowsAntialiasing(true)
        ctx.setShouldAntialias(true)

        var rng = StripPRNG(seed: seed ^ 0x590C_BE71)

        for hole in holes {
            let r = hole.rect
            let cr = hole.cornerRadius
            let path = CGPath(roundedRect: r, cornerWidth: cr, cornerHeight: cr, transform: nil)

            ctx.saveGState()
            ctx.addPath(path)
            ctx.clip()

            // 1. Soft scanner lamp / flatbed backing gradient (never flat digital white)
            let gradColors: [CGColor]
            if options.sprocketBacking == .scannerBacklight {
                // Subtle warm-neutral scanner light-table luminance falloff toward cut edge
                let centerWhite: CGFloat = 0.97 + CGFloat(rng.nextUnit() * 0.025)
                gradColors = [
                    CGColor(srgbRed: centerWhite, green: centerWhite * 0.995, blue: centerWhite * 0.985, alpha: 1.0),
                    CGColor(srgbRed: 0.90, green: 0.89, blue: 0.86, alpha: 1.0),
                    CGColor(srgbRed: 0.72, green: 0.70, blue: 0.67, alpha: 1.0)
                ]
            } else {
                // Matte dark flatbed cover with subtle soft sheen
                gradColors = [
                    CGColor(srgbRed: 0.16, green: 0.165, blue: 0.175, alpha: 1.0),
                    CGColor(srgbRed: 0.12, green: 0.125, blue: 0.135, alpha: 1.0),
                    CGColor(srgbRed: 0.08, green: 0.085, blue: 0.092, alpha: 1.0)
                ]
            }

            if let radial = CGGradient(colorsSpace: colorSpace, colors: gradColors as CFArray, locations: [0.0, 0.76, 1.0]) {
                let center = CGPoint(x: r.midX, y: r.midY)
                let radius = hypot(r.width, r.height) * 0.56
                ctx.drawRadialGradient(
                    radial,
                    startCenter: center,
                    startRadius: 0,
                    endCenter: center,
                    endRadius: radius,
                    options: [.drawsAfterEndLocation]
                )
            }

            // 2. Physical celluloid punch-cut inner bevel shadow (offset slightly toward top-left)
            let bevelWidth = max(1.2, min(r.width, r.height) * 0.055)
            ctx.setStrokeColor(CGColor(srgbRed: 0.02, green: 0.02, blue: 0.02, alpha: options.sprocketBacking == .scannerBacklight ? 0.55 : 0.82))
            ctx.setLineWidth(bevelWidth * 1.45)
            let shadowRect = r.offsetBy(dx: bevelWidth * 0.35, dy: -bevelWidth * 0.35)
            ctx.addPath(CGPath(roundedRect: shadowRect, cornerWidth: cr, cornerHeight: cr, transform: nil))
            ctx.strokePath()

            // 3. Delicate polyester film-edge catchlight on opposite cut edge
            ctx.setStrokeColor(CGColor(srgbRed: 1.0, green: 0.96, blue: 0.90, alpha: options.sprocketBacking == .scannerBacklight ? 0.45 : 0.18))
            ctx.setLineWidth(max(0.8, bevelWidth * 0.65))
            let catchRect = r.offsetBy(dx: -bevelWidth * 0.25, dy: bevelWidth * 0.25)
            ctx.addPath(CGPath(roundedRect: catchRect, cornerWidth: cr, cornerHeight: cr, transform: nil))
            ctx.strokePath()

            // 4. Occasional microscopic scanner glass dust speck inside perforation cavity
            if options.rebateGrainStrength > 0.2, rng.nextUnit() > 0.55 {
                let dx = r.minX + r.width * CGFloat(0.12 + rng.nextUnit() * 0.76)
                let dy = r.minY + r.height * CGFloat(0.12 + rng.nextUnit() * 0.76)
                let dr = max(0.6, min(r.width, r.height) * CGFloat(0.018 + rng.nextUnit() * 0.025))
                ctx.setFillColor(CGColor(srgbRed: 0.14, green: 0.13, blue: 0.12, alpha: 0.28))
                ctx.fillEllipse(in: CGRect(x: dx - dr, y: dy - dr, width: dr * 2, height: dr * 2))
            }

            ctx.restoreGState()

            // Soft dark outer cut lip separating the hole from the optical bloom
            ctx.setStrokeColor(CGColor(srgbRed: 0.03, green: 0.03, blue: 0.03, alpha: 0.42))
            ctx.setLineWidth(max(0.9, min(r.width, r.height) * 0.025))
            ctx.addPath(path)
            ctx.strokePath()
        }

        guard let holesCG = ctx.makeImage() else { return composed }
        var holesCI = CIImage(cgImage: holesCG)
        // Micro-soften (~0.45px) so sprocket edges match real optical scan acuity instead of synthetic vector aliasing
        if let softBlur = CIFilter(name: "CIGaussianBlur") {
            softBlur.setValue(holesCI, forKey: kCIInputImageKey)
            softBlur.setValue(0.45, forKey: kCIInputRadiusKey)
            if let softened = softBlur.outputImage?.cropped(to: canvasRect) {
                holesCI = softened
            }
        }

        return holesCI.composited(over: composed).cropped(to: canvasRect)
    }

    private struct SprocketHole {
        let rect: CGRect
        let cornerRadius: CGFloat
    }

    private func computeSprocketHoles(
        canvasSize: CGSize,
        imageRect: CGRect,
        isVertical: Bool,
        seed: UInt64
    ) -> [SprocketHole] {
        var rng = StripPRNG(seed: seed ^ 0x1870_3535)
        var holes: [SprocketHole] = []

        if !isVertical {
            // Horizontal strip: top & bottom rails
            let railH = imageRect.minY
            // Real 35mm KS-1870: hole height ≈ 51% of rail height (2.80mm / 5.5mm), width ≈ 0.71 × height (1.98mm)
            let holeH = max(10.0, railH * 0.50)
            let holeW = holeH * 0.71
            // 8 perforations across 36mm frame -> pitch ≈ imageRect.width / 7.6 (authentic Kodak 4.75mm pitch)
            let pitch = max(holeW * 2.15, imageRect.width / 7.85)
            let cornerR = max(2.2, holeW * 0.27)

            // Outer celluloid lip ≈ 15% of rail height (real 35mm outer edge lip is ~0.95mm)
            let bottomY = railH * 0.145
            let topY = imageRect.maxY + railH - bottomY - holeH

            let count = Int(ceil(canvasSize.width / pitch)) + 2
            let centerOffset = canvasSize.width * 0.5
            let halfSpan = CGFloat(count - 1) * pitch * 0.5

            for i in 0..<count {
                let jitterX = CGFloat(rng.nextUnit() - 0.5) * 0.8
                let jitterY = CGFloat(rng.nextUnit() - 0.5) * 0.6
                let cx = centerOffset - halfSpan + CGFloat(i) * pitch + jitterX
                let hx = cx - holeW * 0.5
                guard hx + holeW > -4 && hx < canvasSize.width + 4 else { continue }

                holes.append(SprocketHole(rect: CGRect(x: hx, y: bottomY + jitterY, width: holeW, height: holeH), cornerRadius: cornerR))
                holes.append(SprocketHole(rect: CGRect(x: hx, y: topY - jitterY, width: holeW, height: holeH), cornerRadius: cornerR))
            }
        } else {
            // Vertical strip: left & right rails (rotated 90°)
            let railW = imageRect.minX
            let holeW = max(10.0, railW * 0.50)
            let holeH = holeW * 0.71
            let pitch = max(holeH * 2.15, imageRect.height / 7.85)
            let cornerR = max(2.2, holeH * 0.27)

            let leftX = railW * 0.145
            let rightX = imageRect.maxX + railW - leftX - holeW

            let count = Int(ceil(canvasSize.height / pitch)) + 2
            let centerOffset = canvasSize.height * 0.5
            let halfSpan = CGFloat(count - 1) * pitch * 0.5

            for i in 0..<count {
                let jitterY = CGFloat(rng.nextUnit() - 0.5) * 0.8
                let jitterX = CGFloat(rng.nextUnit() - 0.5) * 0.6
                let cy = centerOffset - halfSpan + CGFloat(i) * pitch + jitterY
                let hy = cy - holeH * 0.5
                guard hy + holeH > -4 && hy < canvasSize.height + 4 else { continue }

                holes.append(SprocketHole(rect: CGRect(x: leftX + jitterX, y: hy, width: holeW, height: holeH), cornerRadius: cornerR))
                holes.append(SprocketHole(rect: CGRect(x: rightX - jitterX, y: hy, width: holeW, height: holeH), cornerRadius: cornerR))
            }
        }

        return holes
    }

    // MARK: - 6. Optically Exposed Factory Edge Markings + 35mm DX Edge Barcode

    private func makeEdgeMarkingsLayer(
        geometry: StampAnchorGeometry,
        preset: BatchEditPreset,
        isVertical: Bool,
        seed: UInt64
    ) -> CIImage? {
        let canvasRect = CGRect(origin: .zero, size: geometry.canvasSize)
        let w = max(1, Int(canvasRect.width.rounded()))
        let h = max(1, Int(canvasRect.height.rounded()))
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
            return nil
        }

        ctx.clear(CGRect(x: 0, y: 0, width: w, height: h))
        ctx.setAllowsAntialiasing(true)
        ctx.setShouldAntialias(true)

        let opts = preset.filmStripFrame
        let imgRect = geometry.imageRect
        let markColor = ColorHexParser.parse(opts.markingColorHex, fallback: RGBAColor(red: 0.94, green: 0.64, blue: 0.23, alpha: 1.0))
        let stockName = resolvedStockLabel(for: preset)
        let emulCode = emulsionCode(for: preset.filmFilter)
        let frameNum = max(1, opts.frameNumber)

        if !isVertical {
            let railH = imgRect.minY
            let fontSize = max(8.0, (railH * 0.165).rounded())
            let boldFont = textRenderer.resolveFont(named: "Menlo-Bold", size: fontSize)
            let regFont = textRenderer.resolveFont(named: "Menlo-Regular", size: max(7.0, (fontSize * 0.9).rounded()))

            // Top rebate inner strip (between photo top edge and top sprocket row)
            let topTrackY = imgRect.maxY + railH * 0.085
            if opts.showEdgeMarkings {
                drawLine("\(emulCode)   \(stockName)", font: boldFont, color: markColor.cgColor, at: CGPoint(x: imgRect.minX + 6, y: topTrackY), in: ctx)
                drawCenteredLine("▲  \(frameNum)", font: boldFont, color: markColor.cgColor, centerX: imgRect.minX + imgRect.width * 0.52, baselineY: topTrackY, in: ctx)
                drawRightLine("\(frameNum)A  ▲", font: boldFont, color: markColor.cgColor, rightX: imgRect.maxX - 6, baselineY: topTrackY, in: ctx)
            }

            // Bottom rebate inner strip (between bottom sprocket row and photo bottom edge)
            // Keep clean if user has enabled a custom EXIF data stamp on this rail!
            let botTrackY = railH * 0.70
            if !preset.showDataStamp {
                if opts.showEdgeMarkings {
                    drawLine("\(frameNum)", font: boldFont, color: markColor.cgColor, at: CGPoint(x: imgRect.minX + 8, y: botTrackY), in: ctx)
                    drawRightLine("\(stockName)   \(frameNum)A", font: regFont, color: markColor.cgColor, rightX: imgRect.maxX - 8, baselineY: botTrackY, in: ctx)
                }
                if opts.showDXBarcode {
                    let dxWidth = imgRect.width * 0.28
                    let dxHeight = max(3.5, railH * 0.095)
                    let dxRect = CGRect(
                        x: imgRect.minX + imgRect.width * 0.16,
                        y: botTrackY + fontSize * 0.12,
                        width: dxWidth,
                        height: dxHeight
                    )
                    drawDXBarcode(in: dxRect, color: markColor.cgColor, seed: seed, context: ctx)
                }
            }
        } else {
            // Vertical 35mm scan: draw rotated 90° factory markings along left & right inner rebate tracks
            let railW = imgRect.minX
            let fontSize = max(8.0, (railW * 0.165).rounded())
            let boldFont = textRenderer.resolveFont(named: "Menlo-Bold", size: fontSize)

            if opts.showEdgeMarkings {
                // Left rail text (running bottom -> top)
                ctx.saveGState()
                ctx.translateBy(x: imageRectXLeftTrack(imgRect: imgRect, railW: railW), y: imgRect.minY + 12)
                ctx.rotate(by: .pi / 2.0)
                drawLine("\(emulCode)   \(stockName)       ▲ \(frameNum)       \(frameNum)A ▲", font: boldFont, color: markColor.cgColor, at: .zero, in: ctx)
                ctx.restoreGState()

                // Right rail text (running bottom -> top), leaving upper-middle clear for DX barcode
                ctx.saveGState()
                ctx.translateBy(x: imgRect.maxX + railW * 0.22, y: imgRect.minY + 12)
                ctx.rotate(by: .pi / 2.0)
                drawLine("\(frameNum)   \(stockName)", font: boldFont, color: markColor.cgColor, at: .zero, in: ctx)
                ctx.restoreGState()

                ctx.saveGState()
                ctx.translateBy(x: imgRect.maxX + railW * 0.22, y: imgRect.maxY - fontSize * 3.5)
                ctx.rotate(by: .pi / 2.0)
                drawLine("\(frameNum)A", font: boldFont, color: markColor.cgColor, at: .zero, in: ctx)
                ctx.restoreGState()
            }

            if opts.showDXBarcode {
                ctx.saveGState()
                ctx.translateBy(x: imgRect.maxX + railW * 0.16, y: imgRect.minY + imgRect.height * 0.66)
                ctx.rotate(by: .pi / 2.0)
                let dxLen = min(imgRect.height * 0.26, max(40, imgRect.height * 0.24))
                let dxH = max(3.5, railW * 0.095)
                let dxRect = CGRect(x: -dxLen * 0.5, y: -dxH * 0.5, width: dxLen, height: dxH)
                drawDXBarcode(in: dxRect, color: markColor.cgColor, seed: seed, context: ctx)
                ctx.restoreGState()
            }
        }

        guard let sharpCG = ctx.makeImage() else { return nil }
        let sharpCI = CIImage(cgImage: sharpCG)

        // Authentic optical emulsion exposure glow (real factory edge imprints have slight softness + warm bloom!)
        let refEdge = min(imgRect.width, imgRect.height)
        var coreCI = sharpCI
        if let microSoften = CIFilter(name: "CIGaussianBlur") {
            microSoften.setValue(sharpCI, forKey: kCIInputImageKey)
            microSoften.setValue(max(0.45, min(1.2, refEdge * 0.0006)), forKey: kCIInputRadiusKey)
            if let softened = microSoften.outputImage?.cropped(to: canvasRect) {
                coreCI = softened
            }
        }

        let bloomFactor = CGFloat(max(0.0, min(1.0, opts.backlightBloom)))
        guard bloomFactor > 0.02, let bloomBlur = CIFilter(name: "CIGaussianBlur") else {
            return coreCI
        }

        bloomBlur.setValue(sharpCI, forKey: kCIInputImageKey)
        bloomBlur.setValue(max(2.0, refEdge * 0.0055), forKey: kCIInputRadiusKey)
        guard let glowRaw = bloomBlur.outputImage?.cropped(to: canvasRect),
              let alphaMat = CIFilter(name: "CIColorMatrix") else {
            return coreCI
        }
        alphaMat.setValue(glowRaw, forKey: kCIInputImageKey)
        alphaMat.setValue(CIVector(x: 1, y: 0, z: 0, w: 0), forKey: "inputRVector")
        alphaMat.setValue(CIVector(x: 0, y: 1, z: 0, w: 0), forKey: "inputGVector")
        alphaMat.setValue(CIVector(x: 0, y: 0, z: 1, w: 0), forKey: "inputBVector")
        alphaMat.setValue(CIVector(x: 0, y: 0, z: 0, w: 0.72 * bloomFactor), forKey: "inputAVector")
        guard let glow = alphaMat.outputImage?.cropped(to: canvasRect) else {
            return coreCI
        }

        return coreCI.composited(over: glow).cropped(to: canvasRect)
    }

    private func imageRectXLeftTrack(imgRect: CGRect, railW: CGFloat) -> CGFloat {
        imgRect.minX - railW * 0.14
    }

    /// Draws an authentic 35mm DX optical edge barcode (clocking track + binary emulsion data bars).
    private func drawDXBarcode(in rect: CGRect, color: CGColor, seed: UInt64, context ctx: CGContext) {
        ctx.setFillColor(color)
        var rng = StripPRNG(seed: seed ^ 0xD8_B4C0)
        let cellCount = 28
        let cellW = rect.width / CGFloat(cellCount)
        let rowH = rect.height * 0.42
        let gapY = rect.height - rowH * 2.0

        for i in 0..<cellCount {
            let x = rect.minX + CGFloat(i) * cellW
            // Top clocking track: alternating sync bars
            if i % 2 == 0 {
                ctx.fill(CGRect(x: x, y: rect.minY + rowH + gapY, width: cellW * 0.72, height: rowH))
            }
            // Bottom data track: deterministic DX film-speed/type bit pattern
            let isStartOrEnd = (i == 0 || i == 1 || i == cellCount - 1)
            if isStartOrEnd || rng.nextUnit() > 0.44 {
                let barW = (rng.nextUnit() > 0.65) ? cellW * 0.85 : cellW * 0.58
                ctx.fill(CGRect(x: x, y: rect.minY, width: barW, height: rowH))
            }
        }
    }

    private func resolvedStockLabel(for preset: BatchEditPreset) -> String {
        let custom = preset.filmStripFrame.customStockLabel.trimmingCharacters(in: .whitespacesAndNewlines)
        if !custom.isEmpty {
            return custom.uppercased()
        }
        switch preset.filmFilter {
        case .none: return "SAFETY FILM 400"
        case .fujiClassicChrome: return "FUJI CHROME 400"
        case .fujiClassicNeg: return "FUJI SUPERIA 400"
        case .fujiVelvia: return "FUJICHROME VELVIA 50"
        case .fujiProvia: return "FUJICHROME PROVIA 100F"
        case .fujiAstia: return "FUJICHROME ASTIA 100F"
        case .fujiProNegHi: return "FUJI PRO 400H"
        case .fujiEterna: return "FUJI ETERNA 500T"
        case .fujiAcros: return "FUJI NEOPAN ACROS 100"
        case .fujiNostalgicNeg: return "FUJI NOSTALGIC NEG"
        case .fujiRealaAce: return "FUJICOLOR REALA 100"
        case .kodakGold200: return "KODAK GOLD 200"
        case .ultramax400: return "KODAK GC 400"
        case .portra400: return "KODAK PORTRA 400"
        case .portra800: return "KODAK PORTRA 800"
        case .triX400: return "KODAK 400TX"
        case .ektachromeE100: return "KODAK EKTACHROME E100"
        case .cinestill800T: return "CINESTILL 800T"
        case .ilfordHP5: return "ILFORD HP5 PLUS"
        case .caffenol: return "CAFFENOL-C 400"
        }
    }

    private func emulsionCode(for filter: FilmStyleFilter) -> String {
        switch filter {
        case .none: return "5063"
        case .kodakGold200: return "GB 200-6"
        case .ultramax400: return "GC 400-8"
        case .portra400: return "6031"
        case .portra800: return "6042"
        case .triX400: return "5063"
        case .ektachromeE100: return "E100G"
        case .cinestill800T: return "5219"
        case .ilfordHP5: return "HP5+"
        case .caffenol: return "CF-01"
        case .fujiClassicChrome, .fujiVelvia, .fujiProvia, .fujiAstia: return "RVP-100"
        case .fujiAcros: return "ACROS"
        default: return "CN-16"
        }
    }

    // MARK: - CoreText Drawing Helpers

    private func drawLine(_ text: String, font: CTFont, color: CGColor, at origin: CGPoint, in ctx: CGContext) {
        let attr = NSAttributedString(string: text, attributes: [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): color
        ])
        let line = CTLineCreateWithAttributedString(attr)
        ctx.textMatrix = .identity
        ctx.textPosition = origin
        CTLineDraw(line, ctx)
    }

    private func drawCenteredLine(_ text: String, font: CTFont, color: CGColor, centerX: CGFloat, baselineY: CGFloat, in ctx: CGContext) {
        let attr = NSAttributedString(string: text, attributes: [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): color
        ])
        let line = CTLineCreateWithAttributedString(attr)
        let w = CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil))
        ctx.textMatrix = .identity
        ctx.textPosition = CGPoint(x: centerX - w * 0.5, y: baselineY)
        CTLineDraw(line, ctx)
    }

    private func drawRightLine(_ text: String, font: CTFont, color: CGColor, rightX: CGFloat, baselineY: CGFloat, in ctx: CGContext) {
        let attr = NSAttributedString(string: text, attributes: [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): color
        ])
        let line = CTLineCreateWithAttributedString(attr)
        let w = CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil))
        ctx.textMatrix = .identity
        ctx.textPosition = CGPoint(x: rightX - w, y: baselineY)
        CTLineDraw(line, ctx)
    }
}

private struct StripPRNG {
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
