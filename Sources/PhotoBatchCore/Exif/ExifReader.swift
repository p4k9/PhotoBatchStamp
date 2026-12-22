import Foundation
import ImageIO

/// Reads EXIF exposure metadata (ISO, aperture, shutter speed) via `ImageIO` with safe fallbacks.
public struct ExifReader: Sendable {
    public init() {}

    /// Reads EXIF metadata from an image file URL. Returns `.empty` if the file cannot be read or has no EXIF.
    public func read(from url: URL) -> ExifMetadata {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else {
            return .empty
        }
        return read(from: source)
    }

    /// Reads EXIF metadata from encoded image data. Returns `.empty` if the data is invalid or has no EXIF.
    public func read(from data: Data) -> ExifMetadata {
        guard !data.isEmpty,
              let source = CGImageSourceCreateWithData(data as CFData, nil) else {
            return .empty
        }
        return read(from: source)
    }

    /// Reads EXIF metadata from an existing `CGImageSource`.
    public func read(from source: CGImageSource, imageIndex: Int = 0) -> ExifMetadata {
        let count = CGImageSourceGetCount(source)
        guard count > 0, imageIndex >= 0, imageIndex < count,
              let properties = CGImageSourceCopyPropertiesAtIndex(source, imageIndex, nil) as? [CFString: Any] else {
            return .empty
        }
        return parse(properties: properties)
    }

    /// Parses EXIF fields from a `CGImageSourceCopyPropertiesAtIndex` dictionary.
    public func parse(properties: [CFString: Any]) -> ExifMetadata {
        let exif = properties[kCGImagePropertyExifDictionary] as? [CFString: Any]
            ?? (properties[kCGImagePropertyExifDictionary] as? [String: Any]).map(Self.bridgeToCFKeys)
            ?? [:]
        let exifAux = properties[kCGImagePropertyExifAuxDictionary] as? [CFString: Any]
            ?? (properties[kCGImagePropertyExifAuxDictionary] as? [String: Any]).map(Self.bridgeToCFKeys)
            ?? [:]
        let tiff = properties[kCGImagePropertyTIFFDictionary] as? [CFString: Any]
            ?? (properties[kCGImagePropertyTIFFDictionary] as? [String: Any]).map(Self.bridgeToCFKeys)
            ?? [:]

        let iso = extractISO(from: exif, aux: exifAux)
        let aperture = extractAperture(from: exif)
        let shutterSpeed = extractShutterSpeed(from: exif)
        let captureDate = extractCaptureDate(from: exif, tiff: tiff)
        let cameraModel = extractCameraModel(from: tiff)
        let lensModel = extractLensModel(from: exif, aux: exifAux)
        let focalLengthMM = extractFocalLength(from: exif)

        return ExifMetadata(
            iso: iso,
            aperture: aperture,
            shutterSpeed: shutterSpeed,
            captureDate: captureDate,
            cameraModel: cameraModel,
            lensModel: lensModel,
            focalLengthMM: focalLengthMM
        )
    }

    // MARK: - Field Extraction with Fallbacks

    private func extractISO(from exif: [CFString: Any], aux: [CFString: Any]) -> Int? {
        // 1. Primary: EXIF ISOSpeedRatings (array of numbers or single number)
        if let ratings = exif[kCGImagePropertyExifISOSpeedRatings] {
            if let array = ratings as? [Any] {
                for element in array {
                    if let value = positiveInt(from: element) {
                        return value
                    }
                }
            } else if let value = positiveInt(from: ratings) {
                return value
            }
        }

        // 2. Fallback: EXIF ISOSpeed
        if let value = positiveInt(from: exif[kCGImagePropertyExifISOSpeed]) {
            return value
        }

        // 3. Fallback: EXIF RecommendedExposureIndex
        if let value = positiveInt(from: exif[kCGImagePropertyExifRecommendedExposureIndex]) {
            return value
        }

        // 4. Fallback: Aux dictionary (some cameras emit ISO under aux metadata)
        if let value = positiveInt(from: aux["ISO" as CFString]) {
            return value
        }

        return nil
    }

    private func extractAperture(from exif: [CFString: Any]) -> Double? {
        // 1. Primary: FNumber
        if let fNumber = positiveFiniteDouble(from: exif[kCGImagePropertyExifFNumber]) {
            return fNumber
        }

        // 2. Fallback: APEX ApertureValue -> f = 2^(apex / 2)
        if let apex = finiteDouble(from: exif[kCGImagePropertyExifApertureValue]) {
            let fNumber = pow(2.0, apex / 2.0)
            if fNumber.isFinite && fNumber > 0 {
                return fNumber
            }
        }

        return nil
    }

    private func extractShutterSpeed(from exif: [CFString: Any]) -> Double? {
        // 1. Primary: ExposureTime (seconds)
        if let exposureTime = positiveFiniteDouble(from: exif[kCGImagePropertyExifExposureTime]) {
            return exposureTime
        }

        // 2. Fallback: APEX ShutterSpeedValue -> t = 2^(-apex)
        if let apex = finiteDouble(from: exif[kCGImagePropertyExifShutterSpeedValue]) {
            let seconds = pow(2.0, -apex)
            if seconds.isFinite && seconds > 0 {
                return seconds
            }
        }

        return nil
    }

    private func extractCaptureDate(from exif: [CFString: Any], tiff: [CFString: Any]) -> Date? {
        let candidates: [Any?] = [
            exif[kCGImagePropertyExifDateTimeOriginal],
            exif[kCGImagePropertyExifDateTimeDigitized],
            tiff[kCGImagePropertyTIFFDateTime]
        ]

        for candidate in candidates {
            if let date = candidate as? Date {
                return date
            }
            if let raw = candidate as? String, let parsed = Self.parseExifDateString(raw) {
                return parsed
            }
        }
        return nil
    }

    /// Parses standard EXIF date strings (`"yyyy:MM:dd HH:mm:ss"`) preserving camera-recorded calendar date in UTC.
    public static func parseExifDateString(_ raw: String) -> Date? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.hasPrefix("0000") else { return nil }

        let formats = [
            "yyyy:MM:dd HH:mm:ss",
            "yyyy:MM:dd HH:mm:ss.SSS",
            "yyyy-MM-dd HH:mm:ss",
            "yyyy-MM-dd'T'HH:mm:ss",
            "yyyy:MM:dd",
            "yyyy-MM-dd"
        ]

        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = TimeZone(secondsFromGMT: 0)

        for format in formats {
            formatter.dateFormat = format
            if let date = formatter.date(from: trimmed) {
                return date
            }
        }

        let iso = ISO8601DateFormatter()
        if let date = iso.date(from: trimmed) {
            return date
        }
        return nil
    }

    private func extractCameraModel(from tiff: [CFString: Any]) -> String? {
        let model = cleanedString(from: tiff[kCGImagePropertyTIFFModel])
        let make = cleanedString(from: tiff[kCGImagePropertyTIFFMake])
        if let model {
            if let make, !model.localizedCaseInsensitiveContains(make) {
                // Keep concise brand prefix only if short and distinct (e.g. "Canon" + "EOS R5")
                let firstWord = make.split(separator: " ").first.map(String.init) ?? make
                if !model.localizedCaseInsensitiveContains(firstWord) {
                    return "\(firstWord) \(model)"
                }
            }
            return model
        }
        return make
    }

    private func extractLensModel(from exif: [CFString: Any], aux: [CFString: Any]) -> String? {
        if let lens = cleanedString(from: exif[kCGImagePropertyExifLensModel]) {
            return lens
        }
        if let auxLens = cleanedString(from: aux[kCGImagePropertyExifAuxLensModel]) {
            return auxLens
        }
        return nil
    }

    private func extractFocalLength(from exif: [CFString: Any]) -> Double? {
        if let focal = positiveFiniteDouble(from: exif[kCGImagePropertyExifFocalLength]) {
            return focal
        }
        if let focal35 = positiveFiniteDouble(from: exif[kCGImagePropertyExifFocalLenIn35mmFilm]) {
            return focal35
        }
        return nil
    }

    private func cleanedString(from raw: Any?) -> String? {
        guard let str = raw as? String else { return nil }
        let trimmed = str.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    // MARK: - Safe Numeric Parsing

    private func positiveInt(from raw: Any?) -> Int? {
        guard let raw else { return nil }
        if let intVal = raw as? Int {
            return intVal > 0 ? intVal : nil
        }
        if let number = raw as? NSNumber {
            let doubleVal = number.doubleValue
            guard doubleVal.isFinite && doubleVal > 0 else { return nil }
            let rounded = Int(doubleVal.rounded())
            return rounded > 0 ? rounded : nil
        }
        if let str = raw as? String, let doubleVal = Double(str.trimmingCharacters(in: .whitespacesAndNewlines)) {
            guard doubleVal.isFinite && doubleVal > 0 else { return nil }
            let rounded = Int(doubleVal.rounded())
            return rounded > 0 ? rounded : nil
        }
        return nil
    }

    private func finiteDouble(from raw: Any?) -> Double? {
        guard let raw else { return nil }
        if let doubleVal = raw as? Double {
            return doubleVal.isFinite ? doubleVal : nil
        }
        if let number = raw as? NSNumber {
            let val = number.doubleValue
            return val.isFinite ? val : nil
        }
        if let str = raw as? String, let val = Double(str.trimmingCharacters(in: .whitespacesAndNewlines)) {
            return val.isFinite ? val : nil
        }
        return nil
    }

    private func positiveFiniteDouble(from raw: Any?) -> Double? {
        guard let val = finiteDouble(from: raw), val > 0 else {
            return nil
        }
        return val
    }

    private static func bridgeToCFKeys(_ dict: [String: Any]) -> [CFString: Any] {
        var result: [CFString: Any] = [:]
        result.reserveCapacity(dict.count)
        for (key, value) in dict {
            result[key as CFString] = value
        }
        return result
    }
}
