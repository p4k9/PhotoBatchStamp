import Foundation

/// Classic analog film stocks used as color-grading inspiration.
public enum FilmStyleFilter: String, Codable, CaseIterable, Equatable, Hashable, Sendable {
    case none
    case kodakGold200
    case ultramax400
    case portra400
    case portra800
    case triX400
    case ektachromeE100

    public var displayName: String {
        switch self {
        case .none: return "None"
        case .kodakGold200: return "Kodak Gold 200"
        case .ultramax400: return "UltraMax 400"
        case .portra400: return "Portra 400"
        case .portra800: return "Portra 800"
        case .triX400: return "Tri-X 400"
        case .ektachromeE100: return "Ektachrome E100"
        }
    }

    public var subtitle: String {
        switch self {
        case .none: return "Original colors"
        case .kodakGold200: return "Warm golden nostalgia & amber highlights"
        case .ultramax400: return "Punchy saturation, crisp blues & reds"
        case .portra400: return "Soft highlight roll-off & warm pastel tones"
        case .portra800: return "Rich low-light warmth with cool shadow depth"
        case .triX400: return "Classic high-contrast monochrome & grain"
        case .ektachromeE100: return "Cool daylight slide film with vivid contrast"
        }
    }

    public var isMonochrome: Bool {
        self == .triX400
    }
}
