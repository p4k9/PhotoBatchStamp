import CoreGraphics
import CoreImage
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Supported output file formats for batch export.
public enum ExportFormat: String, Codable, CaseIterable, Equatable, Hashable, Sendable {
    case jpeg
    case png
    case heif

    public var utType: UTType {
        switch self {
        case .jpeg: return .jpeg
        case .png: return .png
        case .heif: return .heic
        }
    }

    public var fileExtension: String {
        switch self {
        case .jpeg: return "jpg"
        case .png: return "png"
        case .heif: return "heic"
        }
    }

    public var displayName: String {
        switch self {
        case .jpeg: return "JPEG"
        case .png: return "PNG"
        case .heif: return "HEIF"
        }
    }

    public var supportsLossyQuality: Bool {
        switch self {
        case .jpeg, .heif: return true
        case .png: return false
        }
    }
}

/// Social & print export sizing/matting presets.
public enum ExportSizingPreset: String, Codable, CaseIterable, Equatable, Hashable, Sendable {
    /// Keep the full stamped resolution untouched.
    case original
    /// Fit stamped image onto a `1080×1350` (`4:5`) Instagram portrait mat without cropping borders.
    case instagramPortrait4x5
    /// Fit stamped image onto a `1080×1080` (`1:1`) square gallery mat.
    case instagramSquare1x1
    /// Fit stamped image onto a `1080×1920` (`9:16`) story mat.
    case story9x16
    /// Downscale proportionally so the long edge is at most `2048px`.
    case webLongEdge2048
    /// Downscale proportionally so the long edge is at most `3840px` (4K / print).
    case print4K

    public var displayName: String {
        switch self {
        case .original: return "Original Size"
        case .instagramPortrait4x5: return "Instagram 4:5 (1080×1350)"
        case .instagramSquare1x1: return "Square 1:1 (1080×1080)"
        case .story9x16: return "Story 9:16 (1080×1920)"
        case .webLongEdge2048: return "Web (2048px)"
        case .print4K: return "4K / Print (3840px)"
        }
    }

    /// Fixed matted canvas size for social aspect presets, or `nil` for proportional scaling/original.
    public var mattedCanvasSize: CGSize? {
        switch self {
        case .instagramPortrait4x5: return CGSize(width: 1080, height: 1350)
        case .instagramSquare1x1: return CGSize(width: 1080, height: 1080)
        case .story9x16: return CGSize(width: 1080, height: 1920)
        case .original, .webLongEdge2048, .print4K: return nil
        }
    }

    /// Maximum long-edge pixels for proportional downscale presets.
    public var maxLongEdge: CGFloat? {
        switch self {
        case .webLongEdge2048: return 2048
        case .print4K: return 3840
        case .original, .instagramPortrait4x5, .instagramSquare1x1, .story9x16: return nil
        }
    }
}

/// Configuration for exporting stamped images to disk.
public struct ExportOptions: Codable, Equatable, Hashable, Sendable {
    /// Output image encoding format.
    public var format: ExportFormat
    /// Lossy compression quality (`0.1...1.0`) for JPEG and HEIF.
    public var quality: Double
    /// Suffix appended to each output filename before the extension (e.g. `"_stamped"`).
    public var filenameSuffix: String
    /// Copies source EXIF/TIFF/GPS metadata to exported files with normalized orientation (`1`).
    public var preserveExifMetadata: Bool
    /// Overwrites an existing file at the destination path when `true`; otherwise appends a numeric suffix.
    public var overwriteExisting: Bool
    /// Optional social/print resize or aspect-ratio gallery mat preset.
    public var sizingPreset: ExportSizingPreset
    /// Mat fill color used for fixed-aspect social presets (e.g. `#FFFFFF` or `#141414`).
    public var matBackgroundHex: String

    public init(
        format: ExportFormat = .jpeg,
        quality: Double = 0.92,
        filenameSuffix: String = "_stamped",
        preserveExifMetadata: Bool = true,
        overwriteExisting: Bool = false,
        sizingPreset: ExportSizingPreset = .original,
        matBackgroundHex: String = "#FFFFFF"
    ) {
        self.format = format
        self.quality = quality
        self.filenameSuffix = filenameSuffix
        self.preserveExifMetadata = preserveExifMetadata
        self.overwriteExisting = overwriteExisting
        self.sizingPreset = sizingPreset
        self.matBackgroundHex = matBackgroundHex
    }
}

/// Input descriptor for a single image in a batch export job.
public struct BatchItemInput: Equatable, Hashable, Sendable {
    public let id: UUID
    public let sourceURL: URL
    public let presetOverride: BatchEditPreset?

    public init(id: UUID = UUID(), sourceURL: URL, presetOverride: BatchEditPreset? = nil) {
        self.id = id
        self.sourceURL = sourceURL
        self.presetOverride = presetOverride
    }
}

/// Live progress snapshot emitted during a batch export.
public struct BatchExportProgress: Equatable, Sendable {
    public let completedCount: Int
    public let totalCount: Int
    public let currentURL: URL?

    public var fractionCompleted: Double {
        guard totalCount > 0 else { return 1.0 }
        return Double(completedCount) / Double(totalCount)
    }

    public init(completedCount: Int, totalCount: Int, currentURL: URL?) {
        self.completedCount = completedCount
        self.totalCount = totalCount
        self.currentURL = currentURL
    }
}

/// Result of exporting a single photo.
public struct BatchItemResult: Equatable, Sendable {
    public let id: UUID
    public let sourceURL: URL
    public let outputURL: URL?
    public let errorDescription: String?

    public var succeeded: Bool {
        outputURL != nil && errorDescription == nil
    }

    public init(id: UUID, sourceURL: URL, outputURL: URL?, errorDescription: String?) {
        self.id = id
        self.sourceURL = sourceURL
        self.outputURL = outputURL
        self.errorDescription = errorDescription
    }
}

/// Final summary returned when a batch export finishes or is cancelled.
public struct BatchExportSummary: Equatable, Sendable {
    public let outputDirectory: URL
    public let results: [BatchItemResult]
    public let cancelled: Bool

    public var succeededCount: Int {
        results.filter(\.succeeded).count
    }

    public var failedCount: Int {
        results.filter { !$0.succeeded }.count
    }

    public var outputURLs: [URL] {
        results.compactMap(\.outputURL)
    }

    public init(outputDirectory: URL, results: [BatchItemResult], cancelled: Bool) {
        self.outputDirectory = outputDirectory
        self.results = results
        self.cancelled = cancelled
    }
}

/// Errors thrown while writing an exported image to disk.
public enum BatchExportError: Error, LocalizedError, Sendable {
    case destinationCreationFailed(URL)
    case destinationFinalizeFailed(URL)

    public var errorDescription: String? {
        switch self {
        case .destinationCreationFailed(let url):
            return "Could not create image destination at \(url.path)."
        case .destinationFinalizeFailed(let url):
            return "Failed to finalize encoded image at \(url.path)."
        }
    }
}

/// Exports single photos or concurrent batches stamped by `WatermarkCompositor`.
public final class BatchExporter: Sendable {
    private let compositor: WatermarkCompositor
    private let exifReader: ExifReader

    public init(
        compositor: WatermarkCompositor = WatermarkCompositor(),
        exifReader: ExifReader = ExifReader()
    ) {
        self.compositor = compositor
        self.exifReader = exifReader
    }

    /// Exports a single image URL directly to a caller-chosen file URL (e.g. from an `NSSavePanel`).
    public func exportSingle(
        sourceURL: URL,
        destinationURL: URL,
        preset: BatchEditPreset,
        options: ExportOptions = ExportOptions()
    ) throws -> URL {
        let parentDir = destinationURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: parentDir, withIntermediateDirectories: true)
        return try exportSingle(
            sourceURL: sourceURL,
            toDestinationURL: destinationURL,
            preset: preset,
            options: options
        )
    }

    /// Exports a single image URL to `outputDirectory` using `preset` and `options`.
    public func exportSingle(
        sourceURL: URL,
        outputDirectory: URL,
        preset: BatchEditPreset,
        options: ExportOptions = ExportOptions()
    ) throws -> URL {
        try FileManager.default.createDirectory(at: outputDirectory, withIntermediateDirectories: true)
        let destinationURL = resolveDestinationURL(
            for: sourceURL,
            in: outputDirectory,
            options: options
        )
        return try exportSingle(
            sourceURL: sourceURL,
            toDestinationURL: destinationURL,
            preset: preset,
            options: options
        )
    }

    private func exportSingle(
        sourceURL: URL,
        toDestinationURL destinationURL: URL,
        preset: BatchEditPreset,
        options: ExportOptions
    ) throws -> URL {
        let rawCGImage = try compositor.processImage(at: sourceURL, preset: preset)
        let cgImage = applyExportSizing(to: rawCGImage, options: options)

        var destinationProperties: [CFString: Any] = [:]
        if options.format.supportsLossyQuality {
            let clampedQuality = max(0.1, min(1.0, options.quality))
            destinationProperties[kCGImageDestinationLossyCompressionQuality] = clampedQuality
        }

        if options.preserveExifMetadata {
            let preserved = extractPreservedMetadata(from: sourceURL)
            for (key, value) in preserved {
                destinationProperties[key] = value
            }
        }

        // Pixels are already baked upright by CIImage(.applyOrientationProperty: true) + rotation deltas.
        destinationProperties[kCGImagePropertyOrientation] = 1

        guard let destination = CGImageDestinationCreateWithURL(
            destinationURL as CFURL,
            options.format.utType.identifier as CFString,
            1,
            nil
        ) else {
            throw BatchExportError.destinationCreationFailed(destinationURL)
        }

        CGImageDestinationAddImage(destination, cgImage, destinationProperties as CFDictionary)
        guard CGImageDestinationFinalize(destination) else {
            throw BatchExportError.destinationFinalizeFailed(destinationURL)
        }

        return destinationURL
    }

    /// Exports a batch of photos concurrently with bounded parallelism and live progress callbacks.
    public func exportBatch(
        items: [BatchItemInput],
        outputDirectory: URL,
        defaultPreset: BatchEditPreset,
        options: ExportOptions = ExportOptions(),
        maxConcurrentTasks: Int? = nil,
        onProgress: (@Sendable (BatchExportProgress) -> Void)? = nil
    ) async -> BatchExportSummary {
        guard !items.isEmpty else {
            onProgress?(BatchExportProgress(completedCount: 0, totalCount: 0, currentURL: nil))
            return BatchExportSummary(outputDirectory: outputDirectory, results: [], cancelled: false)
        }

        do {
            try FileManager.default.createDirectory(at: outputDirectory, withIntermediateDirectories: true)
        } catch {
            let failures = items.map {
                BatchItemResult(
                    id: $0.id,
                    sourceURL: $0.sourceURL,
                    outputURL: nil,
                    errorDescription: error.localizedDescription
                )
            }
            return BatchExportSummary(outputDirectory: outputDirectory, results: failures, cancelled: false)
        }

        let concurrency = max(1, maxConcurrentTasks ?? min(4, ProcessInfo.processInfo.activeProcessorCount))
        let total = items.count
        // Pre-reserve unique destination URLs upfront so concurrent tasks never race on identical basenames.
        var reservedPaths = Set<String>()
        let plannedDestinations: [URL] = items.map { item in
            resolveDestinationURL(
                for: item.sourceURL,
                in: outputDirectory,
                options: options,
                reservedPaths: &reservedPaths
            )
        }

        var orderedResults = [BatchItemResult?](repeating: nil, count: total)
        var completed = 0
        var nextIndex = 0
        var wasCancelled = false

        onProgress?(BatchExportProgress(completedCount: 0, totalCount: total, currentURL: items.first?.sourceURL))

        await withTaskGroup(of: (Int, BatchItemResult).self) { group in
            let initialBatch = min(concurrency, total)
            while nextIndex < initialBatch {
                let idx = nextIndex
                let item = items[idx]
                let destURL = plannedDestinations[idx]
                let effectivePreset = item.presetOverride ?? defaultPreset
                nextIndex += 1
                group.addTask {
                    if Task.isCancelled {
                        return (
                            idx,
                            BatchItemResult(
                                id: item.id,
                                sourceURL: item.sourceURL,
                                outputURL: nil,
                                errorDescription: "Cancelled"
                            )
                        )
                    }
                    do {
                        let outURL = try self.exportSingle(
                            sourceURL: item.sourceURL,
                            toDestinationURL: destURL,
                            preset: effectivePreset,
                            options: options
                        )
                        return (idx, BatchItemResult(id: item.id, sourceURL: item.sourceURL, outputURL: outURL, errorDescription: nil))
                    } catch {
                        return (idx, BatchItemResult(id: item.id, sourceURL: item.sourceURL, outputURL: nil, errorDescription: error.localizedDescription))
                    }
                }
            }

            while let (idx, result) = await group.next() {
                orderedResults[idx] = result
                completed += 1
                onProgress?(
                    BatchExportProgress(
                        completedCount: completed,
                        totalCount: total,
                        currentURL: result.sourceURL
                    )
                )

                if Task.isCancelled {
                    wasCancelled = true
                    group.cancelAll()
                    break
                }

                if nextIndex < total {
                    let submitIdx = nextIndex
                    let item = items[submitIdx]
                    let destURL = plannedDestinations[submitIdx]
                    let effectivePreset = item.presetOverride ?? defaultPreset
                    nextIndex += 1
                    group.addTask {
                        if Task.isCancelled {
                            return (
                                submitIdx,
                                BatchItemResult(
                                    id: item.id,
                                    sourceURL: item.sourceURL,
                                    outputURL: nil,
                                    errorDescription: "Cancelled"
                                )
                            )
                        }
                        do {
                            let outURL = try self.exportSingle(
                                sourceURL: item.sourceURL,
                                toDestinationURL: destURL,
                                preset: effectivePreset,
                                options: options
                            )
                            return (submitIdx, BatchItemResult(id: item.id, sourceURL: item.sourceURL, outputURL: outURL, errorDescription: nil))
                        } catch {
                            return (submitIdx, BatchItemResult(id: item.id, sourceURL: item.sourceURL, outputURL: nil, errorDescription: error.localizedDescription))
                        }
                    }
                }
            }
        }

        let finalizedResults = orderedResults.compactMap { $0 }
        return BatchExportSummary(
            outputDirectory: outputDirectory,
            results: finalizedResults,
            cancelled: wasCancelled || Task.isCancelled
        )
    }

    // MARK: - Helpers

    /// Resolves a destination file URL inside `outputDirectory`, disambiguating collisions if `overwriteExisting == false`.
    public func resolveDestinationURL(
        for sourceURL: URL,
        in outputDirectory: URL,
        options: ExportOptions
    ) -> URL {
        var reserved = Set<String>()
        return resolveDestinationURL(
            for: sourceURL,
            in: outputDirectory,
            options: options,
            reservedPaths: &reserved
        )
    }

    private func resolveDestinationURL(
        for sourceURL: URL,
        in outputDirectory: URL,
        options: ExportOptions,
        reservedPaths: inout Set<String>
    ) -> URL {
        let baseName = sourceURL.deletingPathExtension().lastPathComponent
        let sanitizedSuffix = options.filenameSuffix
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: ":", with: "-")
        let ext = options.format.fileExtension

        var candidate = outputDirectory.appendingPathComponent("\(baseName)\(sanitizedSuffix).\(ext)")
        if options.overwriteExisting {
            if !reservedPaths.contains(candidate.path) {
                reservedPaths.insert(candidate.path)
                return candidate
            }
        } else if !FileManager.default.fileExists(atPath: candidate.path) && !reservedPaths.contains(candidate.path) {
            reservedPaths.insert(candidate.path)
            return candidate
        }

        var counter = 2
        while (!options.overwriteExisting && FileManager.default.fileExists(atPath: candidate.path))
                || reservedPaths.contains(candidate.path) {
            candidate = outputDirectory.appendingPathComponent("\(baseName)\(sanitizedSuffix)_\(counter).\(ext)")
            counter += 1
        }
        reservedPaths.insert(candidate.path)
        return candidate
    }

    private func extractPreservedMetadata(from sourceURL: URL) -> [CFString: Any] {
        guard let source = CGImageSourceCreateWithURL(sourceURL as CFURL, nil),
              let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] else {
            return [:]
        }

        var preserved: [CFString: Any] = [:]
        if let exif = props[kCGImagePropertyExifDictionary] {
            preserved[kCGImagePropertyExifDictionary] = exif
        }
        if let exifAux = props[kCGImagePropertyExifAuxDictionary] {
            preserved[kCGImagePropertyExifAuxDictionary] = exifAux
        }
        if let gps = props[kCGImagePropertyGPSDictionary] {
            preserved[kCGImagePropertyGPSDictionary] = gps
        }
        if var tiff = props[kCGImagePropertyTIFFDictionary] as? [CFString: Any] {
            tiff[kCGImagePropertyTIFFOrientation] = 1
            preserved[kCGImagePropertyTIFFDictionary] = tiff
        }
        return preserved
    }

    /// Resizes or fits `image` onto a social/print mat according to `options.sizingPreset`.
    public func applyExportSizing(to image: CGImage, options: ExportOptions) -> CGImage {
        switch options.sizingPreset {
        case .original:
            return image

        case .instagramPortrait4x5, .instagramSquare1x1, .story9x16:
            guard let targetSize = options.sizingPreset.mattedCanvasSize else { return image }
            let targetW = Int(targetSize.width)
            let targetH = Int(targetSize.height)
            let srcW = CGFloat(image.width)
            let srcH = CGFloat(image.height)
            guard srcW > 0, srcH > 0 else { return image }

            // Subtle breathing margin (4%) so Polaroid frames sit cleanly on the gallery mat.
            let innerMargin = min(targetSize.width, targetSize.height) * 0.04
            let availW = targetSize.width - innerMargin * 2
            let availH = targetSize.height - innerMargin * 2
            let scale = min(availW / srcW, availH / srcH)
            let drawW = (srcW * scale).rounded()
            let drawH = (srcH * scale).rounded()
            let drawRect = CGRect(
                x: ((targetSize.width - drawW) / 2.0).rounded(),
                y: ((targetSize.height - drawH) / 2.0).rounded(),
                width: drawW,
                height: drawH
            )

            let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
            guard let ctx = CGContext(
                data: nil,
                width: targetW,
                height: targetH,
                bitsPerComponent: 8,
                bytesPerRow: 0,
                space: colorSpace,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else {
                return image
            }

            let matColor = ColorHexParser.parse(options.matBackgroundHex, fallback: .white)
            ctx.setFillColor(matColor.cgColor)
            ctx.fill(CGRect(x: 0, y: 0, width: targetW, height: targetH))
            ctx.interpolationQuality = .high
            ctx.draw(image, in: drawRect)
            return ctx.makeImage() ?? image

        case .webLongEdge2048, .print4K:
            guard let maxEdge = options.sizingPreset.maxLongEdge else { return image }
            let srcW = CGFloat(image.width)
            let srcH = CGFloat(image.height)
            let longEdge = max(srcW, srcH)
            guard longEdge > maxEdge, longEdge > 0 else { return image }

            let scale = maxEdge / longEdge
            let targetW = max(1, Int((srcW * scale).rounded()))
            let targetH = max(1, Int((srcH * scale).rounded()))
            let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
            guard let ctx = CGContext(
                data: nil,
                width: targetW,
                height: targetH,
                bitsPerComponent: 8,
                bytesPerRow: 0,
                space: colorSpace,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else {
                return image
            }

            ctx.interpolationQuality = .high
            ctx.draw(image, in: CGRect(x: 0, y: 0, width: targetW, height: targetH))
            return ctx.makeImage() ?? image
        }
    }
}
