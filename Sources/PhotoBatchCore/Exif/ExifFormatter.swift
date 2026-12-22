import Foundation

/// Formats `ExifMetadata` and optional caption strings according to a `BatchEditPreset`.
public struct ExifFormatter: Sendable {
    public init() {}

    /// Returns ordered, non-empty EXIF display tokens (optional camera/lens/focal length + ISO, aperture, shutter).
    public func items(from metadata: ExifMetadata, preset: BatchEditPreset) -> [String] {
        var tokens: [String] = []
        if preset.showCameraModel, let model = metadata.cameraModel, !model.isEmpty {
            tokens.append(model)
        }
        if preset.showLensModel, let lens = metadata.lensModel, !lens.isEmpty {
            tokens.append(lens)
        }
        if preset.showFocalLength, let focal = metadata.focalLengthMM, focal.isFinite, focal > 0 {
            tokens.append(formatFocalLength(focal))
        }
        if let iso = metadata.iso, iso > 0 {
            tokens.append(formatISO(iso, lowercase: preset.lowercaseISO))
        }
        if let aperture = metadata.aperture, aperture.isFinite, aperture > 0 {
            tokens.append(formatAperture(aperture))
        }
        if let shutter = metadata.shutterSpeed, shutter.isFinite, shutter > 0 {
            tokens.append(formatShutterSpeed(shutter, showUnit: preset.showShutterUnit))
        }
        return tokens
    }

    /// Formats optical focal length cleanly (`35mm`, `28.5mm`).
    public func formatFocalLength(_ mm: Double) -> String {
        let roundedTenth = (mm * 10.0).rounded() / 10.0
        if abs(roundedTenth - roundedTenth.rounded()) < 1e-4 {
            return "\(Int(roundedTenth.rounded()))mm"
        }
        return String(format: "%.1fmm", locale: Locale(identifier: "en_US_POSIX"), roundedTenth)
    }

    /// Formats ISO rating (`iso 3200` or `ISO 3200`).
    public func formatISO(_ iso: Int, lowercase: Bool) -> String {
        lowercase ? "iso \(iso)" : "ISO \(iso)"
    }

    /// Formats f-number cleanly (`f/9` for whole numbers, `f/2.8` for fractional stops).
    public func formatAperture(_ fNumber: Double) -> String {
        let roundedTenth = (fNumber * 10.0).rounded() / 10.0
        if abs(roundedTenth - roundedTenth.rounded()) < 1e-4 {
            return "f/\(Int(roundedTenth.rounded()))"
        }
        return String(format: "f/%.1f", locale: Locale(identifier: "en_US_POSIX"), roundedTenth)
    }

    /// Formats shutter speed cleanly (`1/400` or `1/400s`, `0.6` or `0.6s`, `2` or `2s`).
    public func formatShutterSpeed(_ seconds: Double, showUnit: Bool) -> String {
        let unit = showUnit ? "s" : ""
        if seconds >= 1.0 {
            let roundedTenth = (seconds * 10.0).rounded() / 10.0
            if abs(roundedTenth - roundedTenth.rounded()) < 1e-4 {
                return "\(Int(roundedTenth.rounded()))\(unit)"
            }
            return String(format: "%.1f%@", locale: Locale(identifier: "en_US_POSIX"), roundedTenth, unit)
        }

        let reciprocal = 1.0 / seconds
        // Use standard fractional notation for fast shutter speeds (<= 0.5s) or clean reciprocals.
        if seconds <= 0.501 || abs(reciprocal - reciprocal.rounded()) < 0.08 {
            let denominator = max(2, Int(reciprocal.rounded()))
            return "1/\(denominator)\(unit)"
        }

        let roundedTenth = (seconds * 10.0).rounded() / 10.0
        return String(format: "%.1f%@", locale: Locale(identifier: "en_US_POSIX"), roundedTenth, unit)
    }

    /// Trims optional caption text and returns `nil` if empty or whitespace-only.
    public func normalizedCaption(_ caption: String?) -> String? {
        guard let caption else { return nil }
        let trimmed = caption.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    /// Formats an EXIF capture date (or `preset.customDateOverride`) using the preset's date style
    /// when `preset.showCaptureDate` is enabled.
    public func formattedDate(from metadata: ExifMetadata, preset: BatchEditPreset) -> String? {
        guard preset.showCaptureDate,
              let date = preset.customDateOverride ?? metadata.captureDate else {
            return nil
        }
        return formatDate(date, style: preset.dateFormatStyle)
    }

    /// Formats a capture `Date` deterministically in UTC (matching EXIF wall-clock parsing).
    public func formatDate(_ date: Date, style: StampDateFormat) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = TimeZone(secondsFromGMT: 0)

        switch style {
        case .isoDate:
            formatter.dateFormat = "yyyy-MM-dd"
        case .slashMDY:
            formatter.dateFormat = "MM/dd/yyyy"
        case .mediumText:
            formatter.dateFormat = "MMM d, yyyy"
        case .slashYMD:
            formatter.dateFormat = "yyyy/MM/dd"
        case .dotDMY:
            formatter.dateFormat = "dd.MM.yyyy"
        }

        return formatter.string(from: date)
    }
}
