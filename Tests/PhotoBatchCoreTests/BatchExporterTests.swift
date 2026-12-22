import ImageIO
import XCTest
@testable import PhotoBatchCore

final class BatchExporterTests: XCTestCase {
    private var tempDir: URL!
    private let exporter = BatchExporter()
    private let exifReader = ExifReader()

    override func setUpWithError() throws {
        try super.setUpWithError()
        tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("PhotoBatchStampTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        if let tempDir {
            try? FileManager.default.removeItem(at: tempDir)
        }
        try super.tearDownWithError()
    }

    func testExportSingleJPEGPreservesExifAndDisambiguatesCollisions() throws {
        let inputURL = tempDir.appendingPathComponent("street_frame.jpg")
        let jpegData = TestImageFactory.makeJPEGData(
            width: 320,
            height: 240,
            exif: [
                kCGImagePropertyExifISOSpeedRatings: [1600],
                kCGImagePropertyExifFNumber: 2.8,
                kCGImagePropertyExifExposureTime: 1.0 / 250.0
            ]
        )
        try jpegData.write(to: inputURL)

        let outputDir = tempDir.appendingPathComponent("out", isDirectory: true)
        let options = ExportOptions(
            format: .jpeg,
            quality: 0.9,
            filenameSuffix: "_polaroid",
            preserveExifMetadata: true,
            overwriteExisting: false
        )

        let firstURL = try exporter.exportSingle(
            sourceURL: inputURL,
            outputDirectory: outputDir,
            preset: .polaroidClassic,
            options: options
        )
        XCTAssertEqual(firstURL.lastPathComponent, "street_frame_polaroid.jpg")
        XCTAssertTrue(FileManager.default.fileExists(atPath: firstURL.path))

        // Verify EXIF preserved in exported JPEG
        let exportedExif = exifReader.read(from: firstURL)
        XCTAssertEqual(exportedExif.iso, 1600)
        XCTAssertEqual(exportedExif.aperture ?? 0, 2.8, accuracy: 0.05)
        XCTAssertEqual(exportedExif.shutterSpeed ?? 0, 1.0 / 250.0, accuracy: 0.0005)

        // Second export without overwrite produces _2 suffix
        let secondURL = try exporter.exportSingle(
            sourceURL: inputURL,
            outputDirectory: outputDir,
            preset: .polaroidClassic,
            options: options
        )
        XCTAssertEqual(secondURL.lastPathComponent, "street_frame_polaroid_2.jpg")
        XCTAssertTrue(FileManager.default.fileExists(atPath: secondURL.path))

        // Strip EXIF option removes exposure metadata
        var strippedOptions = options
        strippedOptions.preserveExifMetadata = false
        strippedOptions.overwriteExisting = true
        let strippedURL = try exporter.exportSingle(
            sourceURL: inputURL,
            outputDirectory: outputDir,
            preset: .polaroidClassic,
            options: strippedOptions
        )
        XCTAssertEqual(strippedURL.lastPathComponent, "street_frame_polaroid.jpg")
        XCTAssertEqual(exifReader.read(from: strippedURL), .empty)
    }

    func testExportPNGFormatProducesValidImage() throws {
        let inputURL = tempDir.appendingPathComponent("sample.jpg")
        try TestImageFactory.makeJPEGData(width: 200, height: 150, exif: nil).write(to: inputURL)

        let outputDir = tempDir.appendingPathComponent("png_out", isDirectory: true)
        let outURL = try exporter.exportSingle(
            sourceURL: inputURL,
            outputDirectory: outputDir,
            preset: .burnedInOptical,
            options: ExportOptions(format: .png, filenameSuffix: "_burned")
        )

        XCTAssertEqual(outURL.lastPathComponent, "sample_burned.png")
        let source = try XCTUnwrap(CGImageSourceCreateWithURL(outURL as CFURL, nil))
        let image = try XCTUnwrap(CGImageSourceCreateImageAtIndex(source, 0, nil))
        XCTAssertEqual(image.width, 200)
        XCTAssertEqual(image.height, 150)
    }

    func testExportSinglePhotoToExactDestinationURL() throws {
        let inputURL = tempDir.appendingPathComponent("portrait.jpg")
        try TestImageFactory.makeJPEGData(
            width: 300,
            height: 200,
            exif: [kCGImagePropertyExifISOSpeedRatings: [200]]
        ).write(to: inputURL)

        let customDestination = tempDir
            .appendingPathComponent("custom_exports", isDirectory: true)
            .appendingPathComponent("my_favorite_print.jpg")

        let writtenURL = try exporter.exportSingle(
            sourceURL: inputURL,
            destinationURL: customDestination,
            preset: .polaroidClassic,
            options: ExportOptions(format: .jpeg, quality: 0.95)
        )

        XCTAssertEqual(writtenURL, customDestination)
        XCTAssertTrue(FileManager.default.fileExists(atPath: customDestination.path))
        XCTAssertEqual(exifReader.read(from: customDestination).iso, 200)
    }

    func testSocialAndWebExportSizingPresets() throws {
        let inputURL = tempDir.appendingPathComponent("landscape.jpg")
        try TestImageFactory.makeJPEGData(width: 2400, height: 1600, exif: nil).write(to: inputURL)

        let outDir = tempDir.appendingPathComponent("sized", isDirectory: true)

        // 1. Instagram 4:5 (1080x1350) with dark mat
        let igURL = try exporter.exportSingle(
            sourceURL: inputURL,
            outputDirectory: outDir,
            preset: .polaroidClassic,
            options: ExportOptions(
                format: .jpeg,
                filenameSuffix: "_ig45",
                sizingPreset: .instagramPortrait4x5,
                matBackgroundHex: "#141414"
            )
        )
        let igSrc = try XCTUnwrap(CGImageSourceCreateWithURL(igURL as CFURL, nil))
        let igCG = try XCTUnwrap(CGImageSourceCreateImageAtIndex(igSrc, 0, nil))
        XCTAssertEqual(igCG.width, 1080)
        XCTAssertEqual(igCG.height, 1350)
        let matCorner = TestImageFactory.samplePixelBottomLeft(in: igCG, x: 4, y: 4)
        XCTAssertLessThan(matCorner.r, 35, "Outer gallery mat should use custom dark matBackgroundHex")

        // 2. Web long edge 2048px proportional downscale
        let webURL = try exporter.exportSingle(
            sourceURL: inputURL,
            outputDirectory: outDir,
            preset: .burnedInOptical,
            options: ExportOptions(
                format: .jpeg,
                filenameSuffix: "_web",
                sizingPreset: .webLongEdge2048
            )
        )
        let webSrc = try XCTUnwrap(CGImageSourceCreateWithURL(webURL as CFURL, nil))
        let webCG = try XCTUnwrap(CGImageSourceCreateImageAtIndex(webSrc, 0, nil))
        XCTAssertEqual(webCG.width, 2048)
        XCTAssertEqual(webCG.height, 1365)
    }

    func testExportBatchProcessesMultipleItemsReportsProgressAndIsolatesFailures() async throws {
        let img1 = tempDir.appendingPathComponent("a.jpg")
        let img2 = tempDir.appendingPathComponent("b.jpg")
        let missing = tempDir.appendingPathComponent("missing.jpg")

        try TestImageFactory.makeJPEGData(
            width: 240,
            height: 180,
            exif: [kCGImagePropertyExifISOSpeedRatings: [400], kCGImagePropertyExifFNumber: 5.6]
        ).write(to: img1)
        try TestImageFactory.makeJPEGData(
            width: 240,
            height: 180,
            exif: [kCGImagePropertyExifISOSpeedRatings: [800], kCGImagePropertyExifFNumber: 4.0]
        ).write(to: img2)

        var overridePreset = BatchEditPreset.burnedInOptical
        overridePreset.rotation = RotationDelta(quarterTurns: 1)

        let items = [
            BatchItemInput(sourceURL: img1),
            BatchItemInput(sourceURL: img2, presetOverride: overridePreset),
            BatchItemInput(sourceURL: missing)
        ]

        final class ProgressRecorder: @unchecked Sendable {
            private let lock = NSLock()
            private var events: [BatchExportProgress] = []

            func append(_ progress: BatchExportProgress) {
                lock.lock()
                events.append(progress)
                lock.unlock()
            }

            var snapshot: [BatchExportProgress] {
                lock.lock()
                defer { lock.unlock() }
                return events
            }
        }

        let outputDir = tempDir.appendingPathComponent("batch_out", isDirectory: true)
        let recorder = ProgressRecorder()

        let summary = await exporter.exportBatch(
            items: items,
            outputDirectory: outputDir,
            defaultPreset: .polaroidClassic,
            options: ExportOptions(format: .jpeg, filenameSuffix: "_stamped"),
            maxConcurrentTasks: 2
        ) { progress in
            recorder.append(progress)
        }

        let progressEvents = recorder.snapshot

        XCTAssertFalse(summary.cancelled)
        XCTAssertEqual(summary.succeededCount, 2)
        XCTAssertEqual(summary.failedCount, 1)
        XCTAssertEqual(summary.results.count, 3)
        XCTAssertTrue(summary.results[0].succeeded)
        XCTAssertTrue(summary.results[1].succeeded)
        XCTAssertFalse(summary.results[2].succeeded)

        // Verify item 2 applied its 90-degree rotation override (240x180 -> 180x240 full-bleed)
        let out2URL = try XCTUnwrap(summary.results[1].outputURL)
        let src2 = try XCTUnwrap(CGImageSourceCreateWithURL(out2URL as CFURL, nil))
        let cg2 = try XCTUnwrap(CGImageSourceCreateImageAtIndex(src2, 0, nil))
        XCTAssertEqual(cg2.width, 180)
        XCTAssertEqual(cg2.height, 240)

        // Verify progress callback reached completion
        XCTAssertEqual(progressEvents.last?.completedCount, 3)
        XCTAssertEqual(progressEvents.last?.totalCount, 3)
        XCTAssertEqual(progressEvents.last?.fractionCompleted ?? 0, 1.0, accuracy: 0.001)
    }
}
