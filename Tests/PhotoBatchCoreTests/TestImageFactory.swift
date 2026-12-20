import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

enum TestImageFactory {
    /// Creates a solid sRGB `CGImage` with components in `[0.0, 1.0]`.
    static func makeSolidImage(
        width: Int,
        height: Int,
        red: CGFloat,
        green: CGFloat,
        blue: CGFloat,
        alpha: CGFloat = 1.0
    ) -> CGImage {
        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
        let context = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        context.setFillColor(red: red, green: green, blue: blue, alpha: alpha)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        return context.makeImage()!
    }

    /// Encodes a solid JPEG in memory with an optional EXIF dictionary attached.
    static func makeJPEGData(
        width: Int = 64,
        height: Int = 48,
        exif: [CFString: Any]? = nil
    ) -> Data {
        let image = makeSolidImage(width: width, height: height, red: 0.3, green: 0.4, blue: 0.5)
        let mutableData = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(
            mutableData,
            UTType.jpeg.identifier as CFString,
            1,
            nil
        ) else {
            fatalError("Failed to create JPEG CGImageDestination")
        }

        var properties: [CFString: Any] = [:]
        if let exif {
            properties[kCGImagePropertyExifDictionary] = exif
        }
        CGImageDestinationAddImage(destination, image, properties as CFDictionary)
        guard CGImageDestinationFinalize(destination) else {
            fatalError("Failed to finalize JPEG CGImageDestination")
        }
        return mutableData as Data
    }

    /// Renders a `CGImage` into a tightly packed RGBA8 buffer (row 0 = top of image, row height-1 = bottom).
    static func rgbaBytes(from image: CGImage) -> [UInt8] {
        let width = image.width
        let height = image.height
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
        let context = CGContext(
            data: &bytes,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        return bytes
    }

    /// Samples a single pixel using bottom-left CoreImage coordinates (`y == 0` is the bottom row).
    static func samplePixelBottomLeft(
        in image: CGImage,
        x: Int,
        y: Int
    ) -> (r: UInt8, g: UInt8, b: UInt8, a: UInt8) {
        let bytes = rgbaBytes(from: image)
        let clampedX = max(0, min(image.width - 1, x))
        let topDownY = max(0, min(image.height - 1, image.height - 1 - y))
        let offset = (topDownY * image.width + clampedX) * 4
        return (bytes[offset], bytes[offset + 1], bytes[offset + 2], bytes[offset + 3])
    }

    /// Computes average Rec. 709 luminance (`0...1`) inside a bottom-left rect.
    static func averageLuminance(of image: CGImage, inBottomLeftRect rect: CGRect) -> Double {
        let bytes = rgbaBytes(from: image)
        let width = image.width
        let height = image.height

        let minX = max(0, Int(floor(rect.minX)))
        let maxX = min(width, Int(ceil(rect.maxX)))
        let minY = max(0, Int(floor(rect.minY)))
        let maxY = min(height, Int(ceil(rect.maxY)))

        guard minX < maxX, minY < maxY else { return 0 }

        var sum = 0.0
        var count = 0
        for blY in minY..<maxY {
            let topDownY = height - 1 - blY
            for x in minX..<maxX {
                let offset = (topDownY * width + x) * 4
                let r = Double(bytes[offset]) / 255.0
                let g = Double(bytes[offset + 1]) / 255.0
                let b = Double(bytes[offset + 2]) / 255.0
                sum += 0.2126 * r + 0.7152 * g + 0.0722 * b
                count += 1
            }
        }
        return count > 0 ? sum / Double(count) : 0
    }

    /// Counts how many pixels differ between two same-sized images by more than `channelThreshold`.
    static func countDifferingPixels(
        between lhs: CGImage,
        and rhs: CGImage,
        channelThreshold: Int = 2
    ) -> Int {
        guard lhs.width == rhs.width, lhs.height == rhs.height else { return -1 }
        let a = rgbaBytes(from: lhs)
        let b = rgbaBytes(from: rhs)
        var differing = 0
        let pixelCount = lhs.width * lhs.height
        for i in 0..<pixelCount {
            let idx = i * 4
            let dr = abs(Int(a[idx]) - Int(b[idx]))
            let dg = abs(Int(a[idx + 1]) - Int(b[idx + 1]))
            let db = abs(Int(a[idx + 2]) - Int(b[idx + 2]))
            if dr > channelThreshold || dg > channelThreshold || db > channelThreshold {
                differing += 1
            }
        }
        return differing
    }
}
