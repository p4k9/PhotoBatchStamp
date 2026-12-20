import CoreGraphics
import CoreImage
import Foundation

/// Parsed sRGB color components in `[0.0, 1.0]`.
public struct RGBAColor: Equatable, Hashable, Sendable {
    public let red: CGFloat
    public let green: CGFloat
    public let blue: CGFloat
    public let alpha: CGFloat

    public init(red: CGFloat, green: CGFloat, blue: CGFloat, alpha: CGFloat = 1.0) {
        self.red = max(0, min(1, red))
        self.green = max(0, min(1, green))
        self.blue = max(0, min(1, blue))
        self.alpha = max(0, min(1, alpha))
    }

    /// Rec. 709 relative luminance in `[0.0, 1.0]`.
    public var relativeLuminance: Double {
        0.2126 * Double(red) + 0.7152 * Double(green) + 0.0722 * Double(blue)
    }

    public var cgColor: CGColor {
        CGColor(
            colorSpace: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
            components: [red, green, blue, alpha]
        ) ?? CGColor(red: red, green: green, blue: blue, alpha: alpha)
    }

    public var ciColor: CIColor {
        CIColor(red: red, green: green, blue: blue, alpha: alpha)
    }

    public static let white = RGBAColor(red: 1, green: 1, blue: 1, alpha: 1)
    public static let charcoal = RGBAColor(red: 0.11, green: 0.11, blue: 0.11, alpha: 1)
}

/// Parses CSS-style hex color strings (`#RGB`, `#RRGGBB`, `#RRGGBBAA`) with safe fallbacks.
public enum ColorHexParser {
    /// Parses a hex string, returning `nil` if malformed.
    public static func parse(_ hex: String) -> RGBAColor? {
        var cleaned = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.hasPrefix("#") {
            cleaned.removeFirst()
        }

        let expanded: String
        switch cleaned.count {
        case 3:
            expanded = cleaned.map { "\($0)\($0)" }.joined() + "FF"
        case 4:
            expanded = cleaned.map { "\($0)\($0)" }.joined()
        case 6:
            expanded = cleaned + "FF"
        case 8:
            expanded = cleaned
        default:
            return nil
        }

        guard let value = UInt64(expanded, radix: 16) else {
            return nil
        }

        let r = CGFloat((value >> 24) & 0xFF) / 255.0
        let g = CGFloat((value >> 16) & 0xFF) / 255.0
        let b = CGFloat((value >> 8) & 0xFF) / 255.0
        let a = CGFloat(value & 0xFF) / 255.0
        return RGBAColor(red: r, green: g, blue: b, alpha: a)
    }

    /// Parses a hex string, falling back to `fallback` if malformed.
    public static func parse(_ hex: String, fallback: RGBAColor) -> RGBAColor {
        parse(hex) ?? fallback
    }
}
