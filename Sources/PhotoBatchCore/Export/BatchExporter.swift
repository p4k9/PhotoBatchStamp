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

    public init(
        format: ExportFormat = .jpeg,
        quality: Double = 0.92,
        filenameSuffix: String = "_stamped",
        preserveExifMetadata: Bool = true,
        overwriteExisting: Bool = false
    ) {
        self.format = format
        self.quality = quality
        self.filenameSuffix = filenameSuffix
        self.preserveExifMetadata = preserveExifMetadata
        self.overwriteExisting = overwriteExisting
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
        let cgImage = try compositor.processImage(at: sourceURL, preset: preset)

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
}
