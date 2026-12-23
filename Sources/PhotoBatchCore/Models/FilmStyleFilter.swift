import Foundation

/// Grouping category for organizing film simulations in the UI.
public enum FilmStyleCategory: String, CaseIterable, Equatable, Hashable, Sendable {
    case original
    case kodak
    case fujifilm
    case specialty

    public var displayName: String {
        switch self {
        case .original: return "Original"
        case .kodak: return "Kodak-Inspired"
        case .fujifilm: return "Fujifilm-Inspired"
        case .specialty: return "Cult & Experimental"
        }
    }
}

/// Classic analog & darkroom film stocks used as color-grading inspiration.
public enum FilmStyleFilter: String, Codable, CaseIterable, Equatable, Hashable, Sendable {
    case none

    // MARK: - Kodak-Inspired
    case kodakGold200
    case ultramax400
    case portra400
    case portra800
    case triX400
    case ektachromeE100

    // MARK: - Fujifilm-Inspired
    case fujiClassicChrome
    case fujiClassicNeg
    case fujiVelvia
    case fujiProvia
    case fujiAstia
    case fujiProNegHi
    case fujiEterna
    case fujiAcros
    case fujiNostalgicNeg
    case fujiRealaAce

    // MARK: - Cult & Experimental
    case cinestill800T
    case ilfordHP5
    case caffenol

    public var category: FilmStyleCategory {
        switch self {
        case .none:
            return .original
        case .kodakGold200, .ultramax400, .portra400, .portra800, .triX400, .ektachromeE100:
            return .kodak
        case .fujiClassicChrome, .fujiClassicNeg, .fujiVelvia, .fujiProvia, .fujiAstia,
             .fujiProNegHi, .fujiEterna, .fujiAcros, .fujiNostalgicNeg, .fujiRealaAce:
            return .fujifilm
        case .cinestill800T, .ilfordHP5, .caffenol:
            return .specialty
        }
    }

    public var displayName: String {
        switch self {
        case .none: return "None"
        case .kodakGold200: return "Kodak Gold 200"
        case .ultramax400: return "UltraMax 400"
        case .portra400: return "Portra 400"
        case .portra800: return "Portra 800"
        case .triX400: return "Tri-X 400"
        case .ektachromeE100: return "Ektachrome E100"
        case .fujiClassicChrome: return "Classic Chrome"
        case .fujiClassicNeg: return "Classic Neg."
        case .fujiVelvia: return "Velvia (Vivid)"
        case .fujiProvia: return "Provia (Standard)"
        case .fujiAstia: return "Astia (Soft)"
        case .fujiProNegHi: return "PRO Neg. Hi"
        case .fujiEterna: return "ETERNA (Cinema)"
        case .fujiAcros: return "ACROS (B&W)"
        case .fujiNostalgicNeg: return "Nostalgic Neg."
        case .fujiRealaAce: return "REALA ACE"
        case .cinestill800T: return "CineStill 800T"
        case .ilfordHP5: return "Ilford HP5 Plus 400"
        case .caffenol: return "Caffenol"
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
        case .fujiClassicChrome: return "Muted editorial tones, cyan skies & deep shadows"
        case .fujiClassicNeg: return "Hard contrast, warm highlights & cool green shadows"
        case .fujiVelvia: return "High-saturation slide film with lush greens & reds"
        case .fujiProvia: return "Faithful daylight transparency with crisp neutrals"
        case .fujiAstia: return "Soft portrait roll-off with lively skin tones"
        case .fujiProNegHi: return "Subtle portrait palette with firmer shadow contrast"
        case .fujiEterna: return "Low-contrast cinema matte with cool teal depth"
        case .fujiAcros: return "Ultra-sharp, silky monochrome with fine micro-contrast"
        case .fujiNostalgicNeg: return "1970s amber highlights & rich shadow saturation"
        case .fujiRealaAce: return "True-to-life color accuracy with crisp hard highlights"
        case .cinestill800T: return "Cool tungsten night look with red-orange halation"
        case .ilfordHP5: return "Smooth British documentary B&W with forgiving grays"
        case .caffenol: return "Coffee-developed warm sepia silver-gelatin monochrome"
        }
    }

    public var isMonochrome: Bool {
        switch self {
        case .triX400, .fujiAcros, .ilfordHP5:
            return true
        default:
            return false
        }
    }

    public static func stocks(in category: FilmStyleCategory) -> [FilmStyleFilter] {
        allCases.filter { $0.category == category }
    }
}
