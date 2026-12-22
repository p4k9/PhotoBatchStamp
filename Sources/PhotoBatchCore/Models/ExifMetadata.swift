import Foundation

/// Exposure, camera, and capture metadata extracted from an image's EXIF/TIFF payload.
public struct ExifMetadata: Codable, Equatable, Hashable, Sendable {
    /// Photographic ISO speed rating (e.g. `3200`).
    public var iso: Int?
    /// Lens f-number / aperture value (e.g. `2.8`, `9.0`).
    public var aperture: Double?
    /// Shutter exposure time in seconds (e.g. `0.0025` for `1/400`, or `2.0` for `2s`).
    public var shutterSpeed: Double?
    /// Capture date parsed from EXIF `DateTimeOriginal` (with fallbacks to `DateTimeDigitized` / TIFF `DateTime`).
    /// Stored preserving the camera's recorded calendar date/time in UTC to avoid timezone day-shift.
    public var captureDate: Date?
    /// Camera model name (e.g. `"Leica Q3"`, `"FUJIFILM X100VI"`).
    public var cameraModel: String?
    /// Lens model name (e.g. `"Summilux 28mm f/1.7"`).
    public var lensModel: String?
    /// Optical focal length in millimeters (e.g. `35.0`, `50.0`).
    public var focalLengthMM: Double?

    public static let empty = ExifMetadata(
        iso: nil,
        aperture: nil,
        shutterSpeed: nil,
        captureDate: nil,
        cameraModel: nil,
        lensModel: nil,
        focalLengthMM: nil
    )

    public init(
        iso: Int? = nil,
        aperture: Double? = nil,
        shutterSpeed: Double? = nil,
        captureDate: Date? = nil,
        cameraModel: String? = nil,
        lensModel: String? = nil,
        focalLengthMM: Double? = nil
    ) {
        self.iso = iso
        self.aperture = aperture
        self.shutterSpeed = shutterSpeed
        self.captureDate = captureDate
        self.cameraModel = cameraModel
        self.lensModel = lensModel
        self.focalLengthMM = focalLengthMM
    }

    /// True when no exposure, camera, or date metadata is available.
    public var isEmpty: Bool {
        iso == nil
            && aperture == nil
            && shutterSpeed == nil
            && captureDate == nil
            && cameraModel == nil
            && lensModel == nil
            && focalLengthMM == nil
    }
}
