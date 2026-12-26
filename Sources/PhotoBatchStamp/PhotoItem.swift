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

/// Controls whether Darkroom adjustments modify the shared batch preset or only the currently selected photo.
enum DarkroomEditScope: String, CaseIterable, Equatable, Hashable {
    case batch
    case singlePhoto

    var displayName: String {
        switch self {
        case .batch: return "All Photos"
        case .singlePhoto: return "This Photo"
        }
    }
}

/// One-click beginner-friendly refinement recipes that configure Darkroom sliders cleanly (fully undoable).
enum QuickRefineLook: String, CaseIterable, Identifiable {
    case balancedAuto
    case warmAnalog
    case crispStreet
    case moodyBW
    case nightGlow

    var id: String { rawValue }

    var title: String {
        switch self {
        case .balancedAuto: return "Auto Balance"
        case .warmAnalog: return "Warm Film"
        case .crispStreet: return "Crisp Street"
        case .moodyBW: return "Moody B&W"
        case .nightGlow: return "Night Glow"
        }
    }

    var icon: String {
        switch self {
        case .balancedAuto: return "wand.and.stars"
        case .warmAnalog: return "sun.horizon.fill"
        case .crispStreet: return "building.2.crop.circle"
        case .moodyBW: return "circle.lefthalf.filled"
        case .nightGlow: return "moon.stars.fill"
        }
    }

    var explanation: String {
        switch self {
        case .balancedAuto: return "Auto-balances exposure, contrast & gentle clarity"
        case .warmAnalog: return "Kodak Gold 200 warmth + subtle vignette & soft contrast"
        case .crispStreet: return "Fuji Classic Chrome + Snapseed Structure/Clarity & sharpness"
        case .moodyBW: return "Fuji ACROS B&W + crisp micro-contrast & deep blacks"
        case .nightGlow: return "CineStill 800T tungsten + warm highlight halation bloom"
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
    var darkroomOverride: PerPhotoDarkroomOverride?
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
    var perPhotoDarkroom: PerPhotoDarkroomOverride?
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
        perPhotoDarkroom: PerPhotoDarkroomOverride? = nil,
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
        self.perPhotoDarkroom = perPhotoDarkroom
        self.isPicked = isPicked
        self.rating = max(0, min(5, rating))
    }

    var perPhotoEdits: PerPhotoEdits {
        get {
            PerPhotoEdits(
                quarterTurns: perPhotoQuarterTurns,
                caption: perPhotoCaption,
                crop: perPhotoCrop,
                dateOverride: perPhotoDateOverride,
                darkroomOverride: perPhotoDarkroom
            )
        }
        set {
            perPhotoQuarterTurns = newValue.quarterTurns
            perPhotoCaption = newValue.caption
            perPhotoCrop = newValue.crop
            perPhotoDateOverride = newValue.dateOverride
            perPhotoDarkroom = newValue.darkroomOverride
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
            && lhs.perPhotoDarkroom == rhs.perPhotoDarkroom
            && lhs.isPicked == rhs.isPicked
            && lhs.rating == rhs.rating
    }
}
