import ImageIO
import XCTest
@testable import PhotoBatchCore

final class ExifReaderTests: XCTestCase {
    private let reader = ExifReader()
    private let formatter = ExifFormatter()

    func testReadsStandardExifFromJPEGData() {
        let jpeg = TestImageFactory.makeJPEGData(exif: [
            kCGImagePropertyExifISOSpeedRatings: [3200],
            kCGImagePropertyExifFNumber: 9.0,
            kCGImagePropertyExifExposureTime: 1.0 / 400.0
        ])

        let metadata = reader.read(from: jpeg)
        XCTAssertEqual(metadata.iso, 3200)
        XCTAssertEqual(metadata.aperture ?? 0, 9.0, accuracy: 0.01)
        XCTAssertEqual(metadata.shutterSpeed ?? 0, 0.0025, accuracy: 0.0001)
    }

    func testReadsApexAndISOFallbacksFromJPEGData() {
        // ApertureValue = 4.0 -> f = 2^(4/2) = 4.0
        // ShutterSpeedValue = 7.0 -> t = 2^(-7) = 1/128
        let jpeg = TestImageFactory.makeJPEGData(exif: [
            kCGImagePropertyExifRecommendedExposureIndex: 800,
            kCGImagePropertyExifApertureValue: 4.0,
            kCGImagePropertyExifShutterSpeedValue: 7.0
        ])

        let metadata = reader.read(from: jpeg)
        XCTAssertEqual(metadata.iso, 800)
        XCTAssertEqual(metadata.aperture ?? 0, 4.0, accuracy: 0.02)
        XCTAssertEqual(metadata.shutterSpeed ?? 0, 1.0 / 128.0, accuracy: 0.0005)
    }

    func testSafeFallbacksForMissingCorruptAndInvalidMetadata() {
        // JPEG with no EXIF dictionary
        let noExifJPEG = TestImageFactory.makeJPEGData(exif: nil)
        XCTAssertEqual(reader.read(from: noExifJPEG), .empty)

        // Empty and corrupt data
        XCTAssertEqual(reader.read(from: Data()), .empty)
        XCTAssertEqual(reader.read(from: Data("not an image".utf8)), .empty)

        // Missing file URL
        let missingURL = URL(fileURLWithPath: "/nonexistent/path/to/photo-does-not-exist.jpg")
        XCTAssertEqual(reader.read(from: missingURL), .empty)

        // Invalid zero / negative / NaN values in raw property dictionary
        let badProperties: [CFString: Any] = [
            kCGImagePropertyExifDictionary: [
                kCGImagePropertyExifISOSpeedRatings: [0, -100],
                kCGImagePropertyExifFNumber: Double.nan,
                kCGImagePropertyExifExposureTime: -0.5
            ] as [CFString: Any]
        ]
        XCTAssertEqual(reader.parse(properties: badProperties), .empty)
    }

    func testFormatterRespectsLowercaseISOAndShowShutterUnit() {
        let metadata = ExifMetadata(iso: 3200, aperture: 9.0, shutterSpeed: 1.0 / 400.0)

        var polaroidPreset = BatchEditPreset.polaroidClassic
        polaroidPreset.lowercaseISO = true
        polaroidPreset.showShutterUnit = false
        XCTAssertEqual(
            formatter.items(from: metadata, preset: polaroidPreset),
            ["iso 3200", "f/9", "1/400"]
        )

        var uppercasePreset = polaroidPreset
        uppercasePreset.lowercaseISO = false
        uppercasePreset.showShutterUnit = true
        XCTAssertEqual(
            formatter.items(from: metadata, preset: uppercasePreset),
            ["ISO 3200", "f/9", "1/400s"]
        )
    }

    func testFormatterApertureAndShutterEdgeCases() {
        XCTAssertEqual(formatter.formatAperture(2.8), "f/2.8")
        XCTAssertEqual(formatter.formatAperture(1.4), "f/1.4")
        XCTAssertEqual(formatter.formatAperture(11.0), "f/11")

        XCTAssertEqual(formatter.formatShutterSpeed(1.0 / 60.0, showUnit: false), "1/60")
        XCTAssertEqual(formatter.formatShutterSpeed(1.0 / 60.0, showUnit: true), "1/60s")
        XCTAssertEqual(formatter.formatShutterSpeed(0.5, showUnit: true), "1/2s")
        XCTAssertEqual(formatter.formatShutterSpeed(0.6, showUnit: true), "0.6s")
        XCTAssertEqual(formatter.formatShutterSpeed(2.0, showUnit: false), "2")
        XCTAssertEqual(formatter.formatShutterSpeed(2.0, showUnit: true), "2s")
        XCTAssertEqual(formatter.formatShutterSpeed(1.5, showUnit: true), "1.5s")
    }

    func testFormatterOmitsMissingFieldsAndNormalizesCaption() {
        let partial = ExifMetadata(iso: 400, aperture: nil, shutterSpeed: 1.0 / 125.0)
        XCTAssertEqual(
            formatter.items(from: partial, preset: .polaroidClassic),
            ["ISO 400", "1/125"]
        )

        XCTAssertNil(formatter.normalizedCaption(nil))
        XCTAssertNil(formatter.normalizedCaption("   \n\t  "))
        XCTAssertEqual(formatter.normalizedCaption("  Street Frame  "), "Street Frame")
    }

    func testReadsCaptureDateFromExifAndFormatsStyles() throws {
        let jpeg = TestImageFactory.makeJPEGData(exif: [
            kCGImagePropertyExifISOSpeedRatings: [800],
            kCGImagePropertyExifDateTimeOriginal: "2026:12:19 23:45:12"
        ])

        let metadata = reader.read(from: jpeg)
        let date = try XCTUnwrap(metadata.captureDate)
        XCTAssertEqual(formatter.formatDate(date, style: .isoDate), "2026-12-19")
        XCTAssertEqual(formatter.formatDate(date, style: .slashMDY), "12/19/2026")
        XCTAssertEqual(formatter.formatDate(date, style: .mediumText), "Dec 19, 2026")
        XCTAssertEqual(formatter.formatDate(date, style: .slashYMD), "2026/12/19")
        XCTAssertEqual(formatter.formatDate(date, style: .dotDMY), "19.12.2026")

        // Custom date override replaces EXIF capture date and works even when EXIF date is absent
        let customDate = try XCTUnwrap(ExifReader.parseExifDateString("2025:07:04 12:00:00"))
        var overridePreset = BatchEditPreset.polaroidClassic
        overridePreset.showCaptureDate = true
        overridePreset.dateFormatStyle = .slashMDY
        overridePreset.customDateOverride = customDate
        XCTAssertEqual(formatter.formattedDate(from: metadata, preset: overridePreset), "07/04/2025")
        XCTAssertEqual(formatter.formattedDate(from: .empty, preset: overridePreset), "07/04/2025")

        // Fallback to TIFF DateTime when EXIF DateTimeOriginal is absent
        let tiffProps: [CFString: Any] = [
            kCGImagePropertyTIFFDictionary: [
                kCGImagePropertyTIFFDateTime: "2025:04:07 08:15:00"
            ] as [CFString: Any]
        ]
        let tiffDate = try XCTUnwrap(reader.parse(properties: tiffProps).captureDate)
        XCTAssertEqual(formatter.formatDate(tiffDate, style: .isoDate), "2025-04-07")

        // Safe fallback on zeroed / malformed dates
        XCTAssertNil(ExifReader.parseExifDateString("0000:00:00 00:00:00"))
        XCTAssertNil(ExifReader.parseExifDateString("invalid date"))
    }

    func testReadsExtendedCameraLensAndFocalLengthAndFormatsTokens() {
        let props: [CFString: Any] = [
            kCGImagePropertyTIFFDictionary: [
                kCGImagePropertyTIFFMake: "Leica Camera AG",
                kCGImagePropertyTIFFModel: "Leica Q3"
            ] as [CFString: Any],
            kCGImagePropertyExifDictionary: [
                kCGImagePropertyExifISOSpeedRatings: [800],
                kCGImagePropertyExifFNumber: 2.8,
                kCGImagePropertyExifExposureTime: 1.0 / 250.0,
                kCGImagePropertyExifLensModel: "Summilux 28mm f/1.7",
                kCGImagePropertyExifFocalLength: 28.0
            ] as [CFString: Any]
        ]

        let metadata = reader.parse(properties: props)
        XCTAssertEqual(metadata.cameraModel, "Leica Q3")
        XCTAssertEqual(metadata.lensModel, "Summilux 28mm f/1.7")
        XCTAssertEqual(metadata.focalLengthMM ?? 0, 28.0, accuracy: 0.01)

        // Hidden by default
        XCTAssertEqual(
            formatter.items(from: metadata, preset: .polaroidClassic),
            ["ISO 800", "f/2.8", "1/250"]
        )

        // Included when enabled
        var extendedPreset = BatchEditPreset.polaroidClassic
        extendedPreset.showCameraModel = true
        extendedPreset.showLensModel = true
        extendedPreset.showFocalLength = true
        XCTAssertEqual(
            formatter.items(from: metadata, preset: extendedPreset),
            ["Leica Q3", "Summilux 28mm f/1.7", "28mm", "ISO 800", "f/2.8", "1/250"]
        )
    }
}
