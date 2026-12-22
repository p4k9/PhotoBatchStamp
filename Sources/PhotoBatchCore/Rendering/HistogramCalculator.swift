import CoreGraphics
import CoreImage
import Foundation

/// Normalized 64-bin RGB and luminance histogram values (`0.0...1.0` per bin).
public struct ImageHistogram: Equatable, Sendable {
    public let red: [Double]
    public let green: [Double]
    public let blue: [Double]
    public let luminance: [Double]

    public var binCount: Int { luminance.count }

    public static let empty = ImageHistogram(red: [], green: [], blue: [], luminance: [])

    public init(red: [Double], green: [Double], blue: [Double], luminance: [Double]) {
        self.red = red
        self.green = green
        self.blue = blue
        self.luminance = luminance
    }
}

/// Computes compact RGB & luminance histograms from `CIImage` using CoreImage's `CIAreaHistogram`.
public final class HistogramCalculator: @unchecked Sendable {
    private let ciContext: CIContext

    public init(
        ciContext: CIContext = CIContext(options: [
            .workingColorSpace: CGColorSpace(name: CGColorSpace.sRGB) as Any,
            .outputColorSpace: CGColorSpace(name: CGColorSpace.sRGB) as Any
        ])
    ) {
        self.ciContext = ciContext
    }

    /// Computes a normalized histogram with `binCount` bins (default 64).
    public func compute(for image: CIImage, binCount: Int = 64) -> ImageHistogram {
        let bins = max(8, min(256, binCount))
        let extent = image.extent
        guard !extent.isEmpty, !extent.isInfinite,
              let filter = CIFilter(name: "CIAreaHistogram") else {
            return .empty
        }

        filter.setValue(image, forKey: kCIInputImageKey)
        filter.setValue(CIVector(cgRect: extent), forKey: kCIInputExtentKey)
        filter.setValue(bins, forKey: "inputCount")
        filter.setValue(1.0, forKey: kCIInputScaleKey)

        guard let output = filter.outputImage else {
            return .empty
        }

        var buffer = [Float](repeating: 0, count: bins * 4)
        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        ciContext.render(
            output,
            toBitmap: &buffer,
            rowBytes: bins * 4 * MemoryLayout<Float>.size,
            bounds: CGRect(x: 0, y: 0, width: bins, height: 1),
            format: .RGBAf,
            colorSpace: colorSpace
        )

        var rRaw = [Double](repeating: 0, count: bins)
        var gRaw = [Double](repeating: 0, count: bins)
        var bRaw = [Double](repeating: 0, count: bins)
        var lRaw = [Double](repeating: 0, count: bins)
        var peak = 1e-6

        for i in 0..<bins {
            let r = Double(max(0, buffer[i * 4]))
            let g = Double(max(0, buffer[i * 4 + 1]))
            let b = Double(max(0, buffer[i * 4 + 2]))
            let l = 0.2126 * r + 0.7152 * g + 0.0722 * b
            rRaw[i] = r
            gRaw[i] = g
            bRaw[i] = b
            lRaw[i] = l
            peak = max(peak, r, g, b, l)
        }

        // Apply gentle sqrt compression so shadow/midtone distributions stay readable even with bright white borders.
        func normalize(_ values: [Double]) -> [Double] {
            values.map { min(1.0, sqrt($0 / peak)) }
        }

        return ImageHistogram(
            red: normalize(rRaw),
            green: normalize(gRaw),
            blue: normalize(bRaw),
            luminance: normalize(lRaw)
        )
    }
}
