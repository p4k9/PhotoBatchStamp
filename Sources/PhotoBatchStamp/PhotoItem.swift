import AppKit
import CoreGraphics
import Foundation
import PhotoBatchCore

struct PhotoItem: Identifiable, Equatable {
    let id: UUID
    let url: URL
    let filename: String
    let exif: ExifMetadata
    let pixelSize: CGSize?
    var thumbnail: NSImage?
    var perPhotoQuarterTurns: Int
    var perPhotoCaption: String
    var perPhotoCrop: NormalizedCropRect?
    var perPhotoDateOverride: Date?

    init(
        id: UUID = UUID(),
        url: URL,
        exif: ExifMetadata,
        pixelSize: CGSize?,
        thumbnail: NSImage?,
        perPhotoQuarterTurns: Int = 0,
        perPhotoCaption: String = "",
        perPhotoCrop: NormalizedCropRect? = nil,
        perPhotoDateOverride: Date? = nil
    ) {
        self.id = id
        self.url = url
        self.filename = url.lastPathComponent
        self.exif = exif
        self.pixelSize = pixelSize
        self.thumbnail = thumbnail
        self.perPhotoQuarterTurns = perPhotoQuarterTurns
        self.perPhotoCaption = perPhotoCaption
        self.perPhotoCrop = perPhotoCrop
        self.perPhotoDateOverride = perPhotoDateOverride
    }

    static func == (lhs: PhotoItem, rhs: PhotoItem) -> Bool {
        lhs.id == rhs.id
            && lhs.url == rhs.url
            && lhs.exif == rhs.exif
            && lhs.pixelSize == rhs.pixelSize
            && lhs.perPhotoQuarterTurns == rhs.perPhotoQuarterTurns
            && lhs.perPhotoCaption == rhs.perPhotoCaption
            && lhs.perPhotoCrop == rhs.perPhotoCrop
            && lhs.perPhotoDateOverride == rhs.perPhotoDateOverride
    }
}
