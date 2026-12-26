import CoreGraphics
import Foundation

/// Where the EXIF / caption stamp is composited relative to the image.
public enum StampPlacement: String, Codable, Equatable, Hashable, CaseIterable, Sendable {
    /// Polaroid-style frame with thin top/side margins and a thicker bottom chin holding the stamp.
    case borderFrame
    /// Gallery frame with an optional uniform outer white mat, softly blurred photo mat, and crisp inner keyline.
    case blurMatFrame
    /// Authentic 35mm celluloid film strip border with sprocket holes, frame counters, and amber edge markings.
    case filmStripFrame
    /// Layered museum archival mat with double-bevel accent border and soft recessed inner shadow.
    case museumMatFrame
    /// Full-bleed image with the stamp optically burned into the bottom region.
    case burnedIn
}

/// Horizontal alignment of the bottom data stamp line.
public enum StampAlignment: String, Codable, Equatable, Hashable, CaseIterable, Sendable {
    case left
    case center
    case right

    public var displayName: String {
        switch self {
        case .left: return "Left"
        case .center: return "Center"
        case .right: return "Right"
        }
    }
}

/// CoreImage optical blend mode used for `.burnedIn` stamps.
public enum OpticalBlendMode: String, Codable, Equatable, Hashable, CaseIterable, Sendable {
    /// `CIScreenBlendMode` — soft photographic highlight burn.
    case screen
    /// `CIAdditionCompositing` — luminous additive optical stamp.
    case addition
    /// `CIMultiplyCompositing` — dark ink / shadow burn for bright scenes.
    case multiply
    /// Automatically selects `.screen` or `.multiply` by sampling local luminance in the bottom-center anchor.
    case auto
}

/// Incremental rotation and mirror deltas applied before stamping.
public struct RotationDelta: Codable, Equatable, Hashable, Sendable {
    /// Number of 90-degree clockwise turns (negative values rotate counter-clockwise).
    public var quarterTurns: Int
    /// Fine straightening delta in degrees (positive = clockwise).
    public var fineDegrees: Double
    /// Mirrors image horizontally (left ↔ right).
    public var flipHorizontal: Bool
    /// Mirrors image vertically (top ↔ bottom).
    public var flipVertical: Bool

    public static let zero = RotationDelta(quarterTurns: 0, fineDegrees: 0, flipHorizontal: false, flipVertical: false)

    public init(
        quarterTurns: Int = 0,
        fineDegrees: Double = 0,
        flipHorizontal: Bool = false,
        flipVertical: Bool = false
    ) {
        self.quarterTurns = quarterTurns
        self.fineDegrees = fineDegrees
        self.flipHorizontal = flipHorizontal
        self.flipVertical = flipVertical
    }

    private enum CodingKeys: String, CodingKey {
        case quarterTurns, fineDegrees, flipHorizontal, flipVertical
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.quarterTurns = try c.decodeIfPresent(Int.self, forKey: .quarterTurns) ?? 0
        self.fineDegrees = try c.decodeIfPresent(Double.self, forKey: .fineDegrees) ?? 0
        self.flipHorizontal = try c.decodeIfPresent(Bool.self, forKey: .flipHorizontal) ?? false
        self.flipVertical = try c.decodeIfPresent(Bool.self, forKey: .flipVertical) ?? false
    }

    /// Quarter turns normalized into the range `0..<4`.
    public var normalizedQuarterTurns: Int {
        let mod = quarterTurns % 4
        return mod >= 0 ? mod : mod + 4
    }

    /// Combined clockwise rotation in degrees.
    public var totalDegrees: Double {
        Double(normalizedQuarterTurns) * 90.0 + fineDegrees
    }

    /// Whether the rotation/flip produces no visual change.
    public var isIdentity: Bool {
        normalizedQuarterTurns == 0 && abs(fineDegrees) < 1e-6 && !flipHorizontal && !flipVertical
    }

    /// Returns a copy rotated 90 degrees clockwise.
    public func rotatedClockwise() -> RotationDelta {
        RotationDelta(
            quarterTurns: normalizedQuarterTurns + 1,
            fineDegrees: fineDegrees,
            flipHorizontal: flipHorizontal,
            flipVertical: flipVertical
        )
    }

    /// Returns a copy rotated 90 degrees counter-clockwise.
    public func rotatedCounterClockwise() -> RotationDelta {
        RotationDelta(
            quarterTurns: normalizedQuarterTurns - 1,
            fineDegrees: fineDegrees,
            flipHorizontal: flipHorizontal,
            flipVertical: flipVertical
        )
    }
}

/// Non-destructive darkroom tonal, detail, split-toning, and optical adjustments applied via CoreImage.
public struct TonalAdjustments: Codable, Equatable, Hashable, Sendable {
    // MARK: - Light & Color
    /// Exposure adjustment in EV (`CIExposureAdjust`, default `0.0`).
    public var exposureEV: Double
    /// Brightness offset (`CIColorControls`, default `0.0`, typical `-0.4...0.4`).
    public var brightness: Double
    /// Contrast multiplier (`CIColorControls`, default `1.0`, typical `0.5...1.5`).
    public var contrast: Double
    /// Saturation multiplier (`CIColorControls`, default `1.0`, typical `0.0...2.0`).
    public var saturation: Double
    /// Vibrance boost (`CIVibrance`, default `0.0`, range `-1.0...1.0`, protects skin tones).
    public var vibrance: Double
    /// Color temperature delta in Kelvin (`CITemperatureAndTint`, default `0.0`, positive = warmer).
    public var temperatureDelta: Double
    /// White balance green-magenta tint shift (`CITemperatureAndTint`, default `0.0`, range `-100...100`, positive = magenta).
    public var tintDelta: Double
    /// Highlight recovery (`CIHighlightShadowAdjust`, default `1.0`, range `0.0...1.0`).
    public var highlights: Double
    /// Shadow lift (`CIHighlightShadowAdjust`, default `0.0`, range `-1.0...1.0`).
    public var shadows: Double
    /// White point push/pull (`-0.25...0.25`, default `0.0`).
    public var whites: Double
    /// Black point crush/lift (`-0.25...0.25`, default `0.0`).
    public var blacks: Double

    // MARK: - Snapseed-Style Detail & Optics
    /// Snapseed-inspired Structure / Clarity (midtone local micro-contrast, `-1.0...1.0`, default `0.0`).
    public var clarity: Double
    /// Luminance sharpening (`CISharpenLuminance`, `0.0...1.0`, default `0.0`).
    public var sharpness: Double
    /// Analog highlight halation / warm bloom intensity (`0.0...1.0`, default `0.0`).
    public var halation: Double
    /// Subtle optical lens vignette (`0.0...1.0`, default `0.0`).
    public var vignette: Double

    // MARK: - Split Toning
    /// Highlight split-tone hex color (default warm amber `#FFD199`).
    public var splitToneHighlightHex: String
    /// Highlight split-tone strength (`0.0...1.0`, default `0.0`).
    public var splitToneHighlightStrength: Double
    /// Shadow split-tone hex color (default cool teal `#4A7C89`).
    public var splitToneShadowHex: String
    /// Shadow split-tone strength (`0.0...1.0`, default `0.0`).
    public var splitToneShadowStrength: Double

    // MARK: - Tone Curves & 6-Band HSL Selective Color
    /// Independent Master (Luma), Red, Green, and Blue spline tone curves.
    public var toneCurves: ToneCurveChannels
    /// 6-band HSL selective color mixer (`Reds`, `Oranges`, `Yellows`, `Greens`, `Blues`, `Purples`).
    public var hslMixer: HSLColorMixer

    // MARK: - Auto Enhance
    /// Applies CoreImage's automatic tonal/white-balance enhancement pass before manual adjustments.
    public var autoEnhance: Bool

    public static let neutral = TonalAdjustments()

    public init(
        exposureEV: Double = 0.0,
        brightness: Double = 0.0,
        contrast: Double = 1.0,
        saturation: Double = 1.0,
        vibrance: Double = 0.0,
        temperatureDelta: Double = 0.0,
        tintDelta: Double = 0.0,
        highlights: Double = 1.0,
        shadows: Double = 0.0,
        whites: Double = 0.0,
        blacks: Double = 0.0,
        clarity: Double = 0.0,
        sharpness: Double = 0.0,
        halation: Double = 0.0,
        vignette: Double = 0.0,
        splitToneHighlightHex: String = "#FFD199",
        splitToneHighlightStrength: Double = 0.0,
        splitToneShadowHex: String = "#4A7C89",
        splitToneShadowStrength: Double = 0.0,
        toneCurves: ToneCurveChannels = .linear,
        hslMixer: HSLColorMixer = .neutral,
        autoEnhance: Bool = false
    ) {
        self.exposureEV = exposureEV
        self.brightness = brightness
        self.contrast = contrast
        self.saturation = saturation
        self.vibrance = vibrance
        self.temperatureDelta = temperatureDelta
        self.tintDelta = tintDelta
        self.highlights = highlights
        self.shadows = shadows
        self.whites = whites
        self.blacks = blacks
        self.clarity = clarity
        self.sharpness = sharpness
        self.halation = halation
        self.vignette = vignette
        self.splitToneHighlightHex = splitToneHighlightHex
        self.splitToneHighlightStrength = splitToneHighlightStrength
        self.splitToneShadowHex = splitToneShadowHex
        self.splitToneShadowStrength = splitToneShadowStrength
        self.toneCurves = toneCurves
        self.hslMixer = hslMixer
        self.autoEnhance = autoEnhance
    }

    private enum CodingKeys: String, CodingKey {
        case exposureEV, brightness, contrast, saturation, vibrance
        case temperatureDelta, tintDelta, highlights, shadows, whites, blacks
        case clarity, sharpness, halation, vignette
        case splitToneHighlightHex, splitToneHighlightStrength
        case splitToneShadowHex, splitToneShadowStrength
        case toneCurves, hslMixer
        case autoEnhance
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.exposureEV = try c.decodeIfPresent(Double.self, forKey: .exposureEV) ?? 0.0
        self.brightness = try c.decodeIfPresent(Double.self, forKey: .brightness) ?? 0.0
        self.contrast = try c.decodeIfPresent(Double.self, forKey: .contrast) ?? 1.0
        self.saturation = try c.decodeIfPresent(Double.self, forKey: .saturation) ?? 1.0
        self.vibrance = try c.decodeIfPresent(Double.self, forKey: .vibrance) ?? 0.0
        self.temperatureDelta = try c.decodeIfPresent(Double.self, forKey: .temperatureDelta) ?? 0.0
        self.tintDelta = try c.decodeIfPresent(Double.self, forKey: .tintDelta) ?? 0.0
        self.highlights = try c.decodeIfPresent(Double.self, forKey: .highlights) ?? 1.0
        self.shadows = try c.decodeIfPresent(Double.self, forKey: .shadows) ?? 0.0
        self.whites = try c.decodeIfPresent(Double.self, forKey: .whites) ?? 0.0
        self.blacks = try c.decodeIfPresent(Double.self, forKey: .blacks) ?? 0.0
        self.clarity = try c.decodeIfPresent(Double.self, forKey: .clarity) ?? 0.0
        self.sharpness = try c.decodeIfPresent(Double.self, forKey: .sharpness) ?? 0.0
        self.halation = try c.decodeIfPresent(Double.self, forKey: .halation) ?? 0.0
        self.vignette = try c.decodeIfPresent(Double.self, forKey: .vignette) ?? 0.0
        self.splitToneHighlightHex = try c.decodeIfPresent(String.self, forKey: .splitToneHighlightHex) ?? "#FFD199"
        self.splitToneHighlightStrength = try c.decodeIfPresent(Double.self, forKey: .splitToneHighlightStrength) ?? 0.0
        self.splitToneShadowHex = try c.decodeIfPresent(String.self, forKey: .splitToneShadowHex) ?? "#4A7C89"
        self.splitToneShadowStrength = try c.decodeIfPresent(Double.self, forKey: .splitToneShadowStrength) ?? 0.0
        self.toneCurves = try c.decodeIfPresent(ToneCurveChannels.self, forKey: .toneCurves) ?? .linear
        self.hslMixer = try c.decodeIfPresent(HSLColorMixer.self, forKey: .hslMixer) ?? .neutral
        self.autoEnhance = try c.decodeIfPresent(Bool.self, forKey: .autoEnhance) ?? false
    }

    /// True when all darkroom tonal, detail, split-tone, curve, HSL, and auto-enhance controls are at their neutral defaults.
    public var isIdentity: Bool {
        abs(exposureEV) < 1e-6
            && abs(brightness) < 1e-6
            && abs(contrast - 1.0) < 1e-6
            && abs(saturation - 1.0) < 1e-6
            && abs(vibrance) < 1e-6
            && abs(temperatureDelta) < 1e-6
            && abs(tintDelta) < 1e-6
            && abs(highlights - 1.0) < 1e-6
            && abs(shadows) < 1e-6
            && abs(whites) < 1e-6
            && abs(blacks) < 1e-6
            && abs(clarity) < 1e-6
            && abs(sharpness) < 1e-6
            && abs(halation) < 1e-6
            && abs(vignette) < 1e-6
            && abs(splitToneHighlightStrength) < 1e-6
            && abs(splitToneShadowStrength) < 1e-6
            && toneCurves.isIdentity
            && hslMixer.isIdentity
            && !autoEnhance
    }
}

/// Geometry and color parameters for `.borderFrame` Polaroid-style framing.
public struct BorderFrameOptions: Codable, Equatable, Hashable, Sendable {
    /// Left and right margin ratio relative to the photo's shorter edge.
    public var sideBorderRatio: CGFloat
    /// Top margin ratio relative to the photo's shorter edge.
    public var topBorderRatio: CGFloat
    /// Bottom chin height ratio relative to the photo's shorter edge (thicker than sides).
    public var bottomBorderRatio: CGFloat
    /// Border fill color as hex (`#RRGGBB` or `#RRGGBBAA`).
    public var borderColorHex: String
    /// Vertical bias inside the chin (`0.0` = centered, positive moves slightly higher toward photo).
    public var anchorVerticalBias: CGFloat

    public init(
        sideBorderRatio: CGFloat = 0.028,
        topBorderRatio: CGFloat = 0.028,
        bottomBorderRatio: CGFloat = 0.125,
        borderColorHex: String = "#FFFFFF",
        anchorVerticalBias: CGFloat = 0.0
    ) {
        self.sideBorderRatio = sideBorderRatio
        self.topBorderRatio = topBorderRatio
        self.bottomBorderRatio = bottomBorderRatio
        self.borderColorHex = borderColorHex
        self.anchorVerticalBias = anchorVerticalBias
    }
}

/// Geometry and color parameters for `.blurMatFrame` gallery framing (optional uniform outer white mat + blurred photo mat + crisp keyline).
public struct BlurMatFrameOptions: Codable, Equatable, Hashable, Sendable {
    /// When `true`, adds a uniform-width outer mat around all four sides of the blurred photo mat.
    public var showOuterMat: Bool
    /// Legacy option; when `true` (and `showOuterMat == true`), expands the outer mat to a 1:1 square canvas. Defaults to `false` for equal margins on all sides.
    public var squareCanvas: Bool
    /// Uniform outer mat width ratio relative to the photo's shorter edge (applied equally to top, bottom, left, and right).
    public var outerMarginRatio: CGFloat
    /// Width of the softly blurred photo mat band around all 4 sides (relative to photo's shorter edge).
    public var blurBorderRatio: CGFloat
    /// Gaussian blur softness radius ratio relative to the photo's shorter edge.
    public var blurRadiusRatio: CGFloat
    /// Crisp inner keyline stroke thickness ratio relative to the photo's shorter edge (`0` hides keyline).
    public var keylineWidthRatio: CGFloat
    /// Outer gallery mat fill color as hex (`#RRGGBB`).
    public var outerBorderColorHex: String
    /// Crisp inner keyline color as hex (`#RRGGBB`).
    public var keylineColorHex: String

    public init(
        showOuterMat: Bool = true,
        squareCanvas: Bool = false,
        outerMarginRatio: CGFloat = 0.08,
        blurBorderRatio: CGFloat = 0.072,
        blurRadiusRatio: CGFloat = 0.022,
        keylineWidthRatio: CGFloat = 0.006,
        outerBorderColorHex: String = "#FFFFFF",
        keylineColorHex: String = "#E6E3DC"
    ) {
        self.showOuterMat = showOuterMat
        self.squareCanvas = squareCanvas
        self.outerMarginRatio = outerMarginRatio
        self.blurBorderRatio = blurBorderRatio
        self.blurRadiusRatio = blurRadiusRatio
        self.keylineWidthRatio = keylineWidthRatio
        self.outerBorderColorHex = outerBorderColorHex
        self.keylineColorHex = keylineColorHex
    }

    private enum CodingKeys: String, CodingKey {
        case showOuterMat, squareCanvas, outerMarginRatio, blurBorderRatio
        case blurRadiusRatio, keylineWidthRatio, outerBorderColorHex, keylineColorHex
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.showOuterMat = try c.decodeIfPresent(Bool.self, forKey: .showOuterMat) ?? true
        self.squareCanvas = try c.decodeIfPresent(Bool.self, forKey: .squareCanvas) ?? false
        self.outerMarginRatio = try c.decodeIfPresent(CGFloat.self, forKey: .outerMarginRatio) ?? 0.08
        self.blurBorderRatio = try c.decodeIfPresent(CGFloat.self, forKey: .blurBorderRatio) ?? 0.072
        self.blurRadiusRatio = try c.decodeIfPresent(CGFloat.self, forKey: .blurRadiusRatio) ?? 0.022
        self.keylineWidthRatio = try c.decodeIfPresent(CGFloat.self, forKey: .keylineWidthRatio) ?? 0.006
        self.outerBorderColorHex = try c.decodeIfPresent(String.self, forKey: .outerBorderColorHex) ?? "#FFFFFF"
        self.keylineColorHex = try c.decodeIfPresent(String.self, forKey: .keylineColorHex) ?? "#E6E3DC"
    }
}

/// Optical compositing parameters for full-bleed `.burnedIn` stamps.
public struct BurnedInOptions: Codable, Equatable, Hashable, Sendable {
    /// Optical blend mode (`.screen`, `.addition`, `.multiply`, or `.auto`).
    public var blendMode: OpticalBlendMode
    /// Master stamp opacity (`0.0...1.0`).
    public var opacity: CGFloat
    /// Distance from bottom edge to the bottom of the stamp block as a ratio of the shorter edge.
    public var bottomInsetRatio: CGFloat
    /// Subtle optical glow blur radius as a ratio of the shorter edge (`0` disables glow).
    public var glowRadiusRatio: CGFloat
    /// Opacity of the blurred glow halo (`0.0...1.0`).
    public var glowOpacity: CGFloat
    /// Rec. 709 luminance threshold (`0.0...1.0`) used by `.auto` to switch from light burn to `.multiply`.
    public var autoLuminanceThreshold: Double

    public init(
        blendMode: OpticalBlendMode = .auto,
        opacity: CGFloat = 0.88,
        bottomInsetRatio: CGFloat = 0.042,
        glowRadiusRatio: CGFloat = 0.006,
        glowOpacity: CGFloat = 0.35,
        autoLuminanceThreshold: Double = 0.55
    ) {
        self.blendMode = blendMode
        self.opacity = opacity
        self.bottomInsetRatio = bottomInsetRatio
        self.glowRadiusRatio = glowRadiusRatio
        self.glowOpacity = glowOpacity
        self.autoLuminanceThreshold = autoLuminanceThreshold
    }
}

/// Complete batch editing and EXIF stamping preset.
public struct BatchEditPreset: Codable, Equatable, Hashable, Sendable {
    /// Rotation deltas applied to the source image.
    public var rotation: RotationDelta
    /// Optional normalized crop rectangle applied after rotation and before stamping.
    public var crop: NormalizedCropRect?
    /// Basic tonal adjustments applied to the source image.
    public var tonalAdjustments: TonalAdjustments
    /// Film-stock inspired color grading style filter.
    public var filmFilter: FilmStyleFilter
    /// Blending strength for `filmFilter` (`0.0...1.0`).
    public var filmFilterIntensity: Double
    /// Optional explicit film grain amount (`0.0...1.0`). When `nil`, uses the selected film stock's natural default.
    public var filmGrainAmount: Double?
    /// Procedural film light leaks and subtle analog dust & hair scratches overlay.
    public var analogOverlays: AnalogOverlayOptions
    /// Retro 90s point-and-shoot glowing 7-segment LED quartz date burned into the bottom-right photo corner.
    public var quartzDate: QuartzDateOptions

    // MARK: - Typography & EXIF Styling
    /// PostScript or family font name (falls back safely to system font when unavailable).
    public var fontName: String
    /// Font size as a ratio of the photo's shorter edge.
    public var fontSizeRatio: CGFloat
    /// Spacing between EXIF items expressed as a multiplier of the computed font size.
    public var exifItemSpacing: CGFloat
    /// Renders `iso 3200` when `true`, or `ISO 3200` when `false`.
    public var lowercaseISO: Bool
    /// Appends `s` to shutter speed (`1/400s`) when `true`, or omits it (`1/400`) when `false`.
    public var showShutterUnit: Bool
    /// Includes camera model (e.g. `Leica Q3`) in the EXIF data strip when available.
    public var showCameraModel: Bool
    /// Includes focal length (e.g. `35mm`) in the EXIF data strip when available.
    public var showFocalLength: Bool
    /// Includes lens model in the EXIF data strip when available.
    public var showLensModel: Bool
    /// Stamp text color in hex (`#RRGGBB` or `#RRGGBBAA`).
    public var textColorHex: String

    // MARK: - Caption, Date, Visibility, Alignment & Placement
    /// When `false`, hides the entire text/EXIF/caption/date stamp while still applying edits and borders.
    public var showDataStamp: Bool
    /// Horizontal alignment for the data stamp (`left`, `center` default, or `right`).
    public var stampAlignment: StampAlignment
    /// Optional caption displayed on the single bottom stamp line.
    public var captionText: String?
    /// When `true`, renders the EXIF capture date (or `customDateOverride`) on the stamp line.
    public var showCaptureDate: Bool
    /// Optional custom date overriding EXIF capture date (stored in UTC calendar coordinates).
    public var customDateOverride: Date?
    /// Display format used when `showCaptureDate` is enabled.
    public var dateFormatStyle: StampDateFormat
    /// Placement strategy: Polaroid `.borderFrame`, `.blurMatFrame`, 35mm `.filmStripFrame`, `.museumMatFrame`, or full-bleed `.burnedIn`.
    public var placement: StampPlacement
    /// Options applied when `placement == .borderFrame`.
    public var borderFrame: BorderFrameOptions
    /// Options applied when `placement == .blurMatFrame`.
    public var blurMatFrame: BlurMatFrameOptions
    /// Options applied when `placement == .filmStripFrame`.
    public var filmStripFrame: FilmStripFrameOptions
    /// Options applied when `placement == .museumMatFrame`.
    public var museumMatFrame: MuseumMatFrameOptions
    /// Options applied when `placement == .burnedIn`.
    public var burnedIn: BurnedInOptions

    public init(
        rotation: RotationDelta = .zero,
        crop: NormalizedCropRect? = nil,
        tonalAdjustments: TonalAdjustments = .neutral,
        filmFilter: FilmStyleFilter = .none,
        filmFilterIntensity: Double = 1.0,
        filmGrainAmount: Double? = nil,
        analogOverlays: AnalogOverlayOptions = .none,
        quartzDate: QuartzDateOptions = .disabled,
        fontName: String = "Menlo-Regular",
        fontSizeRatio: CGFloat = 0.030,
        exifItemSpacing: CGFloat = 1.8,
        lowercaseISO: Bool = false,
        showShutterUnit: Bool = false,
        showCameraModel: Bool = false,
        showFocalLength: Bool = false,
        showLensModel: Bool = false,
        textColorHex: String = "#000000",
        showDataStamp: Bool = true,
        stampAlignment: StampAlignment = .center,
        captionText: String? = nil,
        showCaptureDate: Bool = false,
        customDateOverride: Date? = nil,
        dateFormatStyle: StampDateFormat = .isoDate,
        placement: StampPlacement = .borderFrame,
        borderFrame: BorderFrameOptions = BorderFrameOptions(),
        blurMatFrame: BlurMatFrameOptions = BlurMatFrameOptions(),
        filmStripFrame: FilmStripFrameOptions = FilmStripFrameOptions(),
        museumMatFrame: MuseumMatFrameOptions = MuseumMatFrameOptions(),
        burnedIn: BurnedInOptions = BurnedInOptions()
    ) {
        self.rotation = rotation
        self.crop = crop
        self.tonalAdjustments = tonalAdjustments
        self.filmFilter = filmFilter
        self.filmFilterIntensity = filmFilterIntensity
        self.filmGrainAmount = filmGrainAmount
        self.analogOverlays = analogOverlays
        self.quartzDate = quartzDate
        self.fontName = fontName
        self.fontSizeRatio = fontSizeRatio
        self.exifItemSpacing = exifItemSpacing
        self.lowercaseISO = lowercaseISO
        self.showShutterUnit = showShutterUnit
        self.showCameraModel = showCameraModel
        self.showFocalLength = showFocalLength
        self.showLensModel = showLensModel
        self.textColorHex = textColorHex
        self.showDataStamp = showDataStamp
        self.stampAlignment = stampAlignment
        self.captionText = captionText
        self.showCaptureDate = showCaptureDate
        self.customDateOverride = customDateOverride
        self.dateFormatStyle = dateFormatStyle
        self.placement = placement
        self.borderFrame = borderFrame
        self.blurMatFrame = blurMatFrame
        self.filmStripFrame = filmStripFrame
        self.museumMatFrame = museumMatFrame
        self.burnedIn = burnedIn
    }

    private enum CodingKeys: String, CodingKey {
        case rotation, crop, tonalAdjustments, filmFilter, filmFilterIntensity, filmGrainAmount
        case analogOverlays, quartzDate
        case fontName, fontSizeRatio, exifItemSpacing, lowercaseISO, showShutterUnit
        case showCameraModel, showFocalLength, showLensModel, textColorHex
        case showDataStamp, stampAlignment
        case captionText, showCaptureDate, customDateOverride, dateFormatStyle
        case placement, borderFrame, blurMatFrame, filmStripFrame, museumMatFrame, burnedIn
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.rotation = try c.decodeIfPresent(RotationDelta.self, forKey: .rotation) ?? .zero
        self.crop = try c.decodeIfPresent(NormalizedCropRect.self, forKey: .crop)
        self.tonalAdjustments = try c.decodeIfPresent(TonalAdjustments.self, forKey: .tonalAdjustments) ?? .neutral
        self.filmFilter = try c.decodeIfPresent(FilmStyleFilter.self, forKey: .filmFilter) ?? .none
        self.filmFilterIntensity = try c.decodeIfPresent(Double.self, forKey: .filmFilterIntensity) ?? 1.0
        self.filmGrainAmount = try c.decodeIfPresent(Double.self, forKey: .filmGrainAmount)
        self.analogOverlays = try c.decodeIfPresent(AnalogOverlayOptions.self, forKey: .analogOverlays) ?? .none
        self.quartzDate = try c.decodeIfPresent(QuartzDateOptions.self, forKey: .quartzDate) ?? .disabled
        self.fontName = try c.decodeIfPresent(String.self, forKey: .fontName) ?? "Menlo-Regular"
        self.fontSizeRatio = try c.decodeIfPresent(CGFloat.self, forKey: .fontSizeRatio) ?? 0.030
        self.exifItemSpacing = try c.decodeIfPresent(CGFloat.self, forKey: .exifItemSpacing) ?? 1.8
        self.lowercaseISO = try c.decodeIfPresent(Bool.self, forKey: .lowercaseISO) ?? false
        self.showShutterUnit = try c.decodeIfPresent(Bool.self, forKey: .showShutterUnit) ?? false
        self.showCameraModel = try c.decodeIfPresent(Bool.self, forKey: .showCameraModel) ?? false
        self.showFocalLength = try c.decodeIfPresent(Bool.self, forKey: .showFocalLength) ?? false
        self.showLensModel = try c.decodeIfPresent(Bool.self, forKey: .showLensModel) ?? false
        self.textColorHex = try c.decodeIfPresent(String.self, forKey: .textColorHex) ?? "#000000"
        self.showDataStamp = try c.decodeIfPresent(Bool.self, forKey: .showDataStamp) ?? true
        self.stampAlignment = try c.decodeIfPresent(StampAlignment.self, forKey: .stampAlignment) ?? .center
        self.captionText = try c.decodeIfPresent(String.self, forKey: .captionText)
        self.showCaptureDate = try c.decodeIfPresent(Bool.self, forKey: .showCaptureDate) ?? false
        self.customDateOverride = try c.decodeIfPresent(Date.self, forKey: .customDateOverride)
        self.dateFormatStyle = try c.decodeIfPresent(StampDateFormat.self, forKey: .dateFormatStyle) ?? .isoDate
        self.placement = try c.decodeIfPresent(StampPlacement.self, forKey: .placement) ?? .borderFrame
        self.borderFrame = try c.decodeIfPresent(BorderFrameOptions.self, forKey: .borderFrame) ?? BorderFrameOptions()
        self.blurMatFrame = try c.decodeIfPresent(BlurMatFrameOptions.self, forKey: .blurMatFrame) ?? BlurMatFrameOptions()
        self.filmStripFrame = try c.decodeIfPresent(FilmStripFrameOptions.self, forKey: .filmStripFrame) ?? FilmStripFrameOptions()
        self.museumMatFrame = try c.decodeIfPresent(MuseumMatFrameOptions.self, forKey: .museumMatFrame) ?? MuseumMatFrameOptions()
        self.burnedIn = try c.decodeIfPresent(BurnedInOptions.self, forKey: .burnedIn) ?? BurnedInOptions()
    }

    /// Classic Polaroid-style preset with thin sides, thicker chin, Menlo-Regular, uppercase ISO, and black ink text.
    public static let polaroidClassic = BatchEditPreset(
        rotation: .zero,
        crop: nil,
        tonalAdjustments: .neutral,
        filmFilter: .none,
        filmFilterIntensity: 1.0,
        fontName: "Menlo-Regular",
        fontSizeRatio: 0.030,
        exifItemSpacing: 1.8,
        lowercaseISO: false,
        showShutterUnit: false,
        textColorHex: "#000000",
        captionText: nil,
        showCaptureDate: false,
        dateFormatStyle: .isoDate,
        placement: .borderFrame,
        borderFrame: BorderFrameOptions(
            sideBorderRatio: 0.028,
            topBorderRatio: 0.028,
            bottomBorderRatio: 0.125,
            borderColorHex: "#FFFFFF",
            anchorVerticalBias: 0.0
        ),
        burnedIn: BurnedInOptions()
    )

    /// Gallery Blur Mat preset: optional uniform outer white border, softly blurred photo mat, thin off-white keyline, and clean stamp-free presentation.
    public static let galleryBlurMat = BatchEditPreset(
        rotation: .zero,
        crop: nil,
        tonalAdjustments: .neutral,
        filmFilter: .none,
        filmFilterIntensity: 1.0,
        fontName: "Menlo-Regular",
        fontSizeRatio: 0.028,
        exifItemSpacing: 1.8,
        lowercaseISO: false,
        showShutterUnit: false,
        textColorHex: "#000000",
        showDataStamp: false,
        stampAlignment: .center,
        captionText: nil,
        showCaptureDate: false,
        dateFormatStyle: .isoDate,
        placement: .blurMatFrame,
        borderFrame: BorderFrameOptions(),
        blurMatFrame: BlurMatFrameOptions(
            showOuterMat: true,
            squareCanvas: false,
            outerMarginRatio: 0.08,
            blurBorderRatio: 0.072,
            blurRadiusRatio: 0.022,
            keylineWidthRatio: 0.006,
            outerBorderColorHex: "#FFFFFF",
            keylineColorHex: "#E6E3DC"
        ),
        burnedIn: BurnedInOptions()
    )

    /// 35mm Film Strip preset with authentic celluloid sprocket rails and amber film edge markings.
    public static let filmStrip35mm = BatchEditPreset(
        fontName: "Menlo-Regular",
        fontSizeRatio: 0.024,
        exifItemSpacing: 1.6,
        lowercaseISO: false,
        showShutterUnit: false,
        textColorHex: "#F2A83B",
        showDataStamp: false,
        stampAlignment: .center,
        placement: .filmStripFrame,
        filmStripFrame: FilmStripFrameOptions()
    )

    /// Archival Museum Double-Bevel Mat preset with generous rag white mat and subtle recessed shadow.
    public static let museumArchival = BatchEditPreset(
        fontName: "Menlo-Regular",
        fontSizeRatio: 0.025,
        exifItemSpacing: 1.8,
        lowercaseISO: false,
        showShutterUnit: false,
        textColorHex: "#2B2926",
        showDataStamp: true,
        stampAlignment: .center,
        placement: .museumMatFrame,
        museumMatFrame: MuseumMatFrameOptions()
    )

    /// Full-bleed optical burned-in preset with Menlo-Regular, uppercase ISO, automatic luminance-aware blend mode, and subtle glow.
    public static let burnedInOptical = BatchEditPreset(
        rotation: .zero,
        crop: nil,
        tonalAdjustments: .neutral,
        filmFilter: .none,
        filmFilterIntensity: 1.0,
        fontName: "Menlo-Regular",
        fontSizeRatio: 0.028,
        exifItemSpacing: 1.6,
        lowercaseISO: false,
        showShutterUnit: true,
        textColorHex: "#FFF4E0",
        captionText: nil,
        showCaptureDate: false,
        dateFormatStyle: .isoDate,
        placement: .burnedIn,
        borderFrame: BorderFrameOptions(),
        burnedIn: BurnedInOptions(
            blendMode: .auto,
            opacity: 0.88,
            bottomInsetRatio: 0.042,
            glowRadiusRatio: 0.006,
            glowOpacity: 0.38,
            autoLuminanceThreshold: 0.55
        )
    )
}
