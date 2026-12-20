import AppKit
import CoreGraphics
import CoreText
import Foundation

guard CommandLine.arguments.count >= 2 else {
    fputs("Usage: swift generate-icon.swift <output.iconset>\n", stderr)
    exit(1)
}

let iconsetPath = CommandLine.arguments[1]
let iconsetURL = URL(fileURLWithPath: iconsetPath, isDirectory: true)
try FileManager.default.createDirectory(at: iconsetURL, withIntermediateDirectories: true)

func renderIcon(size: Int) -> CGImage {
    let s = CGFloat(size)
    let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
    let ctx = CGContext(
        data: nil,
        width: size,
        height: size,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: colorSpace,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )!

    ctx.setAllowsAntialiasing(true)
    ctx.setShouldAntialias(true)

    // macOS rounded squircle-like background tile
    let margin = s * 0.08
    let tileRect = CGRect(x: margin, y: margin, width: s - margin * 2, height: s - margin * 2)
    let cornerRadius = tileRect.width * 0.225
    let tilePath = CGPath(roundedRect: tileRect, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil)

    ctx.saveGState()
    ctx.addPath(tilePath)
    ctx.clip()

    // Deep slate darkroom gradient background
    let bgGradient = CGGradient(
        colorsSpace: colorSpace,
        colors: [
            CGColor(red: 0.14, green: 0.16, blue: 0.20, alpha: 1.0),
            CGColor(red: 0.07, green: 0.08, blue: 0.11, alpha: 1.0)
        ] as CFArray,
        locations: [0.0, 1.0]
    )!
    ctx.drawLinearGradient(
        bgGradient,
        start: CGPoint(x: tileRect.midX, y: tileRect.maxY),
        end: CGPoint(x: tileRect.midX, y: tileRect.minY),
        options: []
    )
    ctx.restoreGState()

    // Subtle tile highlight stroke
    ctx.saveGState()
    ctx.addPath(tilePath)
    ctx.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.14))
    ctx.setLineWidth(max(1, s * 0.008))
    ctx.strokePath()
    ctx.restoreGState()

    // Crisp white Polaroid print card centered inside tile
    let cardW = tileRect.width * 0.66
    let cardH = tileRect.height * 0.74
    let cardRect = CGRect(
        x: tileRect.midX - cardW / 2,
        y: tileRect.midY - cardH / 2,
        width: cardW,
        height: cardH
    )
    let cardPath = CGPath(roundedRect: cardRect, cornerWidth: s * 0.025, cornerHeight: s * 0.025, transform: nil)

    ctx.saveGState()
    ctx.setShadow(
        offset: CGSize(width: 0, height: -s * 0.018),
        blur: s * 0.04,
        color: CGColor(red: 0, green: 0, blue: 0, alpha: 0.45)
    )
    ctx.addPath(cardPath)
    ctx.setFillColor(CGColor(red: 0.985, green: 0.982, blue: 0.972, alpha: 1.0))
    ctx.fillPath()
    ctx.restoreGState()

    // Photo window inside Polaroid card (thin top/sides, thicker bottom chin)
    let sidePad = cardW * 0.07
    let topPad = cardW * 0.07
    let chinH = cardH * 0.22
    let photoRect = CGRect(
        x: cardRect.minX + sidePad,
        y: cardRect.minY + chinH,
        width: cardW - sidePad * 2,
        height: cardH - chinH - topPad
    )
    let photoPath = CGPath(roundedRect: photoRect, cornerWidth: s * 0.01, cornerHeight: s * 0.01, transform: nil)

    ctx.saveGState()
    ctx.addPath(photoPath)
    ctx.clip()

    // Warm golden-hour sunset gradient inside the photo window (Kodak Gold vibe)
    let skyGradient = CGGradient(
        colorsSpace: colorSpace,
        colors: [
            CGColor(red: 0.16, green: 0.34, blue: 0.46, alpha: 1.0),
            CGColor(red: 0.90, green: 0.56, blue: 0.28, alpha: 1.0),
            CGColor(red: 0.98, green: 0.80, blue: 0.42, alpha: 1.0)
        ] as CFArray,
        locations: [0.0, 0.58, 1.0]
    )!
    ctx.drawLinearGradient(
        skyGradient,
        start: CGPoint(x: photoRect.midX, y: photoRect.maxY),
        end: CGPoint(x: photoRect.midX, y: photoRect.minY),
        options: []
    )

    // Minimalist aperture sun / lens circle in the photo
    let sunRadius = photoRect.width * 0.16
    let sunCenter = CGPoint(x: photoRect.midX + photoRect.width * 0.14, y: photoRect.midY + photoRect.height * 0.12)
    ctx.setFillColor(CGColor(red: 1.0, green: 0.94, blue: 0.78, alpha: 0.92))
    ctx.fillEllipse(in: CGRect(x: sunCenter.x - sunRadius, y: sunCenter.y - sunRadius, width: sunRadius * 2, height: sunRadius * 2))

    // Dark mountain silhouette foreground
    let mountain = CGMutablePath()
    mountain.move(to: CGPoint(x: photoRect.minX, y: photoRect.minY))
    mountain.addLine(to: CGPoint(x: photoRect.minX, y: photoRect.minY + photoRect.height * 0.34))
    mountain.addLine(to: CGPoint(x: photoRect.minX + photoRect.width * 0.36, y: photoRect.minY + photoRect.height * 0.58))
    mountain.addLine(to: CGPoint(x: photoRect.minX + photoRect.width * 0.64, y: photoRect.minY + photoRect.height * 0.32))
    mountain.addLine(to: CGPoint(x: photoRect.minX + photoRect.width * 0.84, y: photoRect.minY + photoRect.height * 0.46))
    mountain.addLine(to: CGPoint(x: photoRect.maxX, y: photoRect.minY + photoRect.height * 0.28))
    mountain.addLine(to: CGPoint(x: photoRect.maxX, y: photoRect.minY))
    mountain.closeSubpath()
    ctx.addPath(mountain)
    ctx.setFillColor(CGColor(red: 0.12, green: 0.15, blue: 0.19, alpha: 0.95))
    ctx.fillPath()
    ctx.restoreGState()

    // Crisp monochrome EXIF stamp marks in the Polaroid chin
    if size >= 64 {
        let fontSize = max(5.0, chinH * 0.30)
        let font = (NSFont(name: "Menlo-Bold", size: fontSize) ?? NSFont.monospacedSystemFont(ofSize: fontSize, weight: .bold)) as CTFont
        let attrs: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(red: 0.08, green: 0.08, blue: 0.08, alpha: 1.0)
        ]
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: "ISO 400  f/2.8", attributes: attrs))
        var ascent: CGFloat = 0
        var descent: CGFloat = 0
        var leading: CGFloat = 0
        let textW = CGFloat(CTLineGetTypographicBounds(line, &ascent, &descent, &leading))
        let textX = cardRect.midX - textW / 2.0
        let textY = cardRect.minY + (chinH - (ascent + descent)) / 2.0 + descent
        ctx.textMatrix = .identity
        ctx.textPosition = CGPoint(x: textX, y: textY)
        CTLineDraw(line, ctx)
    } else {
        // Minimalist bar for tiny 16px/32px sizes
        let barW = photoRect.width * 0.56
        let barH = max(1.5, chinH * 0.22)
        let barRect = CGRect(x: cardRect.midX - barW / 2, y: cardRect.minY + (chinH - barH) / 2, width: barW, height: barH)
        ctx.setFillColor(CGColor(red: 0.12, green: 0.12, blue: 0.12, alpha: 0.85))
        ctx.fill(barRect)
    }

    return ctx.makeImage()!
}

let specs: [(name: String, pixels: Int)] = [
    ("icon_16x16.png", 16),
    ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32),
    ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128),
    ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256),
    ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512),
    ("icon_512x512@2x.png", 1024)
]

for spec in specs {
    let cgImage = renderIcon(size: spec.pixels)
    let rep = NSBitmapImageRep(cgImage: cgImage)
    guard let pngData = rep.representation(using: .png, properties: [:]) else {
        fputs("Failed to encode \(spec.name)\n", stderr)
        exit(1)
    }
    let outURL = iconsetURL.appendingPathComponent(spec.name)
    try pngData.write(to: outURL)
}

print("Generated iconset at \(iconsetURL.path)")
