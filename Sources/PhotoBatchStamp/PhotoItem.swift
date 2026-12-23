import AppKit
import CoreGraphics
import Foundation
import PhotoBatchCore

enum WorkspaceMode: String, CaseIterable, Equatable, Hashable {
    case stamp
    case darkroom

    var displayName: String {
        switch self {
        case .stamp: return "Stamp"
        case .darkroom: return "Darkroom"
        }
    }
}

enum FilmstripFilter: String, CaseIterable, Equatable, Hashable {
    case all
    case picked
    case rated

    var displayName: String {
        switch self {
        case .all: return "All"
        case .picked: return "Picked"
        case .rated: return "Rated"
        }
    }
}

struct PerPhotoEdits: Equatable {
    var quarterTurns: Int
    var caption: String
    var crop: NormalizedCropRect?
    var dateOverride: Date?
}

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
    var isPicked: Bool
    var rating: Int

    init(
        id: UUID = UUID(),
        url: URL,
        exif: ExifMetadata,
        pixelSize: CGSize?,
        thumbnail: NSImage?,
        perPhotoQuarterTurns: Int = 0,
        perPhotoCaption: String = "",
        perPhotoCrop: NormalizedCropRect? = nil,
        perPhotoDateOverride: Date? = nil,
        isPicked: Bool = false,
        rating: Int = 0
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
        self.isPicked = isPicked
        self.rating = max(0, min(5, rating))
    }

    var perPhotoEdits: PerPhotoEdits {
        get {
            PerPhotoEdits(
                quarterTurns: perPhotoQuarterTurns,
                caption: perPhotoCaption,
                crop: perPhotoCrop,
                dateOverride: perPhotoDateOverride
            )
        }
        set {
            perPhotoQuarterTurns = newValue.quarterTurns
            perPhotoCaption = newValue.caption
            perPhotoCrop = newValue.crop
            perPhotoDateOverride = newValue.dateOverride
        }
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
            && lhs.isPicked == rhs.isPicked
            && lhs.rating == rhs.rating
    }
}
