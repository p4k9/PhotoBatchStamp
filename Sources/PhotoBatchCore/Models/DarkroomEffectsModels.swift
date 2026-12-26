import CoreGraphics
import Foundation

// MARK: - 35mm Film Strip & Museum Double-Bevel Mat Frame Options

/// Geometry and styling options for `.filmStripFrame` (authentic 35mm celluloid strip with sprockets & edge markings).
public struct FilmStripFrameOptions: Codable, Equatable, Hashable, Sendable {
    /// Height ratio of the top & bottom celluloid sprocket rails relative to the photo's shorter edge.
    public var railHeightRatio: CGFloat
    /// Renders classic rounded-rectangle 35mm sprocket perforations along the celluloid rails.
    public var showSprockets: Bool
    /// Renders glowing amber film-stock edge imprint & frame number (`14A`, `KODAK PORTRA 400`, etc.).
    public var showEdgeMarkings: Bool
    /// Starting 35mm roll frame counter number (e.g. `14` -> `14A`).
    public var frameNumber: Int
    /// Celluloid film base color hex (default rich film black `#111113`).
    public var filmBaseColorHex: String
    /// Film edge rebate imprint color hex (default warm amber `#F2A83B`).
    public var markingColorHex: String

    public init(
        railHeightRatio: CGFloat = 0.145,
        showSprockets: Bool = true,
        showEdgeMarkings: Bool = true,
        frameNumber: Int = 14,
        filmBaseColorHex: String = "#111113",
        markingColorHex: String = "#F2A83B"
    ) {
        self.railHeightRatio = railHeightRatio
        self.showSprockets = showSprockets
        self.showEdgeMarkings = showEdgeMarkings
        self.frameNumber = frameNumber
        self.filmBaseColorHex = filmBaseColorHex
        self.markingColorHex = markingColorHex
    }

    private enum CodingKeys: String, CodingKey {
        case railHeightRatio, showSprockets, showEdgeMarkings, frameNumber, filmBaseColorHex, markingColorHex
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.railHeightRatio = try c.decodeIfPresent(CGFloat.self, forKey: .railHeightRatio) ?? 0.145
        self.showSprockets = try c.decodeIfPresent(Bool.self, forKey: .showSprockets) ?? true
        self.showEdgeMarkings = try c.decodeIfPresent(Bool.self, forKey: .showEdgeMarkings) ?? true
        self.frameNumber = try c.decodeIfPresent(Int.self, forKey: .frameNumber) ?? 14
        self.filmBaseColorHex = try c.decodeIfPresent(String.self, forKey: .filmBaseColorHex) ?? "#111113"
        self.markingColorHex = try c.decodeIfPresent(String.self, forKey: .markingColorHex) ?? "#F2A83B"
    }
}

/// Geometry and archival styling options for `.museumMatFrame` (double-bevel gallery mat with recessed inner shadow).
public struct MuseumMatFrameOptions: Codable, Equatable, Hashable, Sendable {
    /// Generous outer archival museum mat border ratio relative to the photo's shorter edge.
    public var outerMatRatio: CGFloat
    /// Inner second-layer bevel border thickness ratio relative to the photo's shorter edge.
    public var innerBevelRatio: CGFloat
    /// Strength of the soft recessed inner window shadow (`0.0...1.0`).
    public var recessShadowStrength: Double
    /// Outer archival mat paper color hex (default warm museum rag `#F6F4EF`).
    public var matColorHex: String
    /// Inner bevel cut accent color hex (default warm cream bevel `#DFD9CD`).
    public var bevelColorHex: String

    public init(
        outerMatRatio: CGFloat = 0.14,
        innerBevelRatio: CGFloat = 0.014,
        recessShadowStrength: Double = 0.55,
        matColorHex: String = "#F6F4EF",
        bevelColorHex: String = "#DFD9CD"
    ) {
        self.outerMatRatio = outerMatRatio
        self.innerBevelRatio = innerBevelRatio
        self.recessShadowStrength = recessShadowStrength
        self.matColorHex = matColorHex
        self.bevelColorHex = bevelColorHex
    }

    private enum CodingKeys: String, CodingKey {
        case outerMatRatio, innerBevelRatio, recessShadowStrength, matColorHex, bevelColorHex
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.outerMatRatio = try c.decodeIfPresent(CGFloat.self, forKey: .outerMatRatio) ?? 0.14
        self.innerBevelRatio = try c.decodeIfPresent(CGFloat.self, forKey: .innerBevelRatio) ?? 0.014
        self.recessShadowStrength = try c.decodeIfPresent(Double.self, forKey: .recessShadowStrength) ?? 0.55
        self.matColorHex = try c.decodeIfPresent(String.self, forKey: .matColorHex) ?? "#F6F4EF"
        self.bevelColorHex = try c.decodeIfPresent(String.self, forKey: .bevelColorHex) ?? "#DFD9CD"
    }
}

// MARK: - Instant Camera Aspect Locks

/// 1-click authentic instant & medium-format camera aspect locks combining centered crop + frame geometry.
public enum InstantFrameFormat: String, Codable, CaseIterable, Equatable, Hashable, Sendable, Identifiable {
    case polaroidSX70
    case instaxMini
    case instaxWide
    case hasselblad6x6

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .polaroidSX70: return "SX-70 1:1"
        case .instaxMini: return "Instax Mini"
        case .instaxWide: return "Instax Wide"
        case .hasselblad6x6: return "6×6 Medium"
        }
    }

    public var subtitle: String {
        switch self {
        case .polaroidSX70: return "1:1 instant square + tall chin"
        case .instaxMini: return "46:62 vertical mini print"
        case .instaxWide: return "99:62 panoramic instant"
        case .hasselblad6x6: return "1:1 square archival border"
        }
    }

    /// Target width / height aspect ratio of the inner photograph.
    public var photoAspectRatio: Double {
        switch self {
        case .polaroidSX70: return 1.0
        case .instaxMini: return 46.0 / 62.0
        case .instaxWide: return 99.0 / 62.0
        case .hasselblad6x6: return 1.0
        }
    }

    /// Authentic Polaroid/border frame proportions for this instant format.
    public var borderOptions: BorderFrameOptions {
        switch self {
        case .polaroidSX70:
            return BorderFrameOptions(
                sideBorderRatio: 0.062,
                topBorderRatio: 0.062,
                bottomBorderRatio: 0.24,
                borderColorHex: "#FAF9F6",
                anchorVerticalBias: 0.0
            )
        case .instaxMini:
            return BorderFrameOptions(
                sideBorderRatio: 0.085,
                topBorderRatio: 0.095,
                bottomBorderRatio: 0.27,
                borderColorHex: "#FFFFFF",
                anchorVerticalBias: 0.0
            )
        case .instaxWide:
            return BorderFrameOptions(
                sideBorderRatio: 0.072,
                topBorderRatio: 0.072,
                bottomBorderRatio: 0.22,
                borderColorHex: "#FFFFFF",
                anchorVerticalBias: 0.0
            )
        case .hasselblad6x6:
            return BorderFrameOptions(
                sideBorderRatio: 0.042,
                topBorderRatio: 0.042,
                bottomBorderRatio: 0.135,
                borderColorHex: "#FFFFFF",
                anchorVerticalBias: 0.0
            )
        }
    }

    /// Computes a centered `NormalizedCropRect` matching `photoAspectRatio` for an image of `imageSize`.
    public func centeredNormalizedCrop(for imageSize: CGSize) -> NormalizedCropRect {
        guard imageSize.width > 0, imageSize.height > 0 else { return .full }
        let currentAspect = Double(imageSize.width / imageSize.height)
        let target = photoAspectRatio

        if abs(currentAspect - target) < 1e-3 {
            return .full
        } else if currentAspect > target {
            let normW = target / currentAspect
            let x = (1.0 - normW) / 2.0
            return NormalizedCropRect(x: x, y: 0, width: normW, height: 1.0).clamped()
        } else {
            let normH = currentAspect / target
            let y = (1.0 - normH) / 2.0
            return NormalizedCropRect(x: 0, y: y, width: 1.0, height: normH).clamped()
        }
    }
}

// MARK: - Interactive Tone Curves (RGB + Master Luma)

/// Single 5-point monotonic-friendly tonal spline curve (`x` in `0...1`, `y` in `0...1`).
public struct ToneCurve: Codable, Equatable, Hashable, Sendable {
    public struct Point: Codable, Equatable, Hashable, Sendable {
        public var x: Double
        public var y: Double

        public init(x: Double, y: Double) {
            self.x = max(0.0, min(1.0, x))
            self.y = max(0.0, min(1.0, y))
        }
    }

    public var p0: Point
    public var p1: Point
    public var p2: Point
    public var p3: Point
    public var p4: Point

    public static let linear = ToneCurve(
        p0: Point(x: 0.00, y: 0.00),
        p1: Point(x: 0.25, y: 0.25),
        p2: Point(x: 0.50, y: 0.50),
        p3: Point(x: 0.75, y: 0.75),
        p4: Point(x: 1.00, y: 1.00)
    )

    public static let filmSCurve = ToneCurve(
        p0: Point(x: 0.00, y: 0.02),
        p1: Point(x: 0.25, y: 0.20),
        p2: Point(x: 0.50, y: 0.51),
        p3: Point(x: 0.75, y: 0.80),
        p4: Point(x: 1.00, y: 0.98)
    )

    public static let matteFade = ToneCurve(
        p0: Point(x: 0.00, y: 0.09),
        p1: Point(x: 0.25, y: 0.27),
        p2: Point(x: 0.50, y: 0.50),
        p3: Point(x: 0.75, y: 0.74),
        p4: Point(x: 1.00, y: 0.94)
    )

    public static let highContrast = ToneCurve(
        p0: Point(x: 0.04, y: 0.00),
        p1: Point(x: 0.25, y: 0.16),
        p2: Point(x: 0.50, y: 0.50),
        p3: Point(x: 0.75, y: 0.84),
        p4: Point(x: 0.96, y: 1.00)
    )

    public init(p0: Point, p1: Point, p2: Point, p3: Point, p4: Point) {
        self.p0 = p0
        self.p1 = p1
        self.p2 = p2
        self.p3 = p3
        self.p4 = p4
    }

    public var points: [Point] {
        [p0, p1, p2, p3, p4]
    }

    public var isIdentity: Bool {
        abs(p0.x - 0.00) < 1e-4 && abs(p0.y - 0.00) < 1e-4
            && abs(p1.x - 0.25) < 1e-4 && abs(p1.y - 0.25) < 1e-4
            && abs(p2.x - 0.50) < 1e-4 && abs(p2.y - 0.50) < 1e-4
            && abs(p3.x - 0.75) < 1e-4 && abs(p3.y - 0.75) < 1e-4
            && abs(p4.x - 1.00) < 1e-4 && abs(p4.y - 1.00) < 1e-4
    }

    /// Evaluates a smooth Catmull-Rom / monotone cubic interpolation of this 5-point curve at `t` in `[0, 1]`.
    public func evaluate(at x: Double) -> Double {
        let clampedX = max(0.0, min(1.0, x))
        let pts = points.sorted { $0.x < $1.x }
        if clampedX <= pts[0].x { return pts[0].y }
        if clampedX >= pts[4].x { return pts[4].y }

        // Find enclosing segment
        var i = 0
        while i < 3 && clampedX > pts[i + 1].x {
            i += 1
        }
        let x0 = pts[i].x
        let x1 = pts[i + 1].x
        let dx = max(1e-5, x1 - x0)
        let t = (clampedX - x0) / dx

        // Monotone Hermite tangents (Fritsch-Carlson) for smooth, overshoot-free film curves
        var slopes = [Double](repeating: 0, count: 4)
        for k in 0..<4 {
            let segDx = max(1e-5, pts[k + 1].x - pts[k].x)
            slopes[k] = (pts[k + 1].y - pts[k].y) / segDx
        }
        var tangents = [Double](repeating: 0, count: 5)
        tangents[0] = slopes[0]
        tangents[4] = slopes[3]
        for k in 1...3 {
            if slopes[k - 1] * slopes[k] <= 0 {
                tangents[k] = 0
            } else {
                tangents[k] = (slopes[k - 1] + slopes[k]) * 0.5
            }
        }

        let t2 = t * t
        let t3 = t2 * t
        let h00 = 2 * t3 - 3 * t2 + 1
        let h10 = t3 - 2 * t2 + t
        let h01 = -2 * t3 + 3 * t2
        let h11 = t3 - t2

        let y = h00 * pts[i].y + h10 * dx * tangents[i] + h01 * pts[i + 1].y + h11 * dx * tangents[i + 1]
        return max(0.0, min(1.0, y))
    }
}

/// Independent Master (Luma), Red, Green, and Blue tone curves.
public struct ToneCurveChannels: Codable, Equatable, Hashable, Sendable {
    public var master: ToneCurve
    public var red: ToneCurve
    public var green: ToneCurve
    public var blue: ToneCurve

    public static let linear = ToneCurveChannels()

    public init(
        master: ToneCurve = .linear,
        red: ToneCurve = .linear,
        green: ToneCurve = .linear,
        blue: ToneCurve = .linear
    ) {
        self.master = master
        self.red = red
        self.green = green
        self.blue = blue
    }

    public var isIdentity: Bool {
        master.isIdentity && red.isIdentity && green.isIdentity && blue.isIdentity
    }
}

// MARK: - 6-Band HSL Selective Color Mixer

public enum HSLColorBand: String, Codable, CaseIterable, Equatable, Hashable, Sendable, Identifiable {
    case red
    case orange
    case yellow
    case green
    case blue
    case purple

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .red: return "Reds"
        case .orange: return "Oranges"
        case .yellow: return "Yellows"
        case .green: return "Greens"
        case .blue: return "Blues"
        case .purple: return "Purples"
        }
    }

    /// Center hue angle in degrees (`0..<360`).
    public var centerHueDegrees: Double {
        switch self {
        case .red: return 0.0
        case .orange: return 30.0
        case .yellow: return 60.0
        case .green: return 130.0
        case .blue: return 220.0
        case .purple: return 290.0
        }
    }

    /// Half-width of smooth cosine feathering in degrees.
    public var featherHalfWidth: Double {
        switch self {
        case .red: return 38.0
        case .orange: return 32.0
        case .yellow: return 36.0
        case .green: return 68.0
        case .blue: return 68.0
        case .purple: return 55.0
        }
    }
}

public struct HSLAdjustment: Codable, Equatable, Hashable, Sendable {
    /// Hue shift in `-1.0...1.0` (maps to approximately `±35°`).
    public var hue: Double
    /// Saturation shift in `-1.0...1.0`.
    public var saturation: Double
    /// Luminance shift in `-1.0...1.0`.
    public var luminance: Double

    public static let neutral = HSLAdjustment()

    public init(hue: Double = 0.0, saturation: Double = 0.0, luminance: Double = 0.0) {
        self.hue = hue
        self.saturation = saturation
        self.luminance = luminance
    }

    public var isIdentity: Bool {
        abs(hue) < 1e-5 && abs(saturation) < 1e-5 && abs(luminance) < 1e-5
    }
}

/// 6-band selective HSL color mixer (`Reds`, `Oranges`, `Yellows`, `Greens`, `Blues`, `Purples`).
public struct HSLColorMixer: Codable, Equatable, Hashable, Sendable {
    public var red: HSLAdjustment
    public var orange: HSLAdjustment
    public var yellow: HSLAdjustment
    public var green: HSLAdjustment
    public var blue: HSLAdjustment
    public var purple: HSLAdjustment

    public static let neutral = HSLColorMixer()

    public init(
        red: HSLAdjustment = .neutral,
        orange: HSLAdjustment = .neutral,
        yellow: HSLAdjustment = .neutral,
        green: HSLAdjustment = .neutral,
        blue: HSLAdjustment = .neutral,
        purple: HSLAdjustment = .neutral
    ) {
        self.red = red
        self.orange = orange
        self.yellow = yellow
        self.green = green
        self.blue = blue
        self.purple = purple
    }

    public subscript(band: HSLColorBand) -> HSLAdjustment {
        get {
            switch band {
            case .red: return red
            case .orange: return orange
            case .yellow: return yellow
            case .green: return green
            case .blue: return blue
            case .purple: return purple
            }
        }
        set {
            switch band {
            case .red: red = newValue
            case .orange: orange = newValue
            case .yellow: yellow = newValue
            case .green: green = newValue
            case .blue: blue = newValue
            case .purple: purple = newValue
            }
        }
    }

    public var isIdentity: Bool {
        red.isIdentity && orange.isIdentity && yellow.isIdentity
            && green.isIdentity && blue.isIdentity && purple.isIdentity
    }
}

// MARK: - Analog Light Leaks & Dust/Scratches

public enum LightLeakStyle: String, Codable, CaseIterable, Equatable, Hashable, Sendable, Identifiable {
    case warmEdge
    case crimsonFlare
    case rainbowPrism
    case subtleCorner

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .warmEdge: return "Warm Edge"
        case .crimsonFlare: return "Crimson Flare"
        case .rainbowPrism: return "Prism Leak"
        case .subtleCorner: return "Amber Corner"
        }
    }
}

/// Procedural film light leaks and subtle analog dust & hair scratches overlay options.
public struct AnalogOverlayOptions: Codable, Equatable, Hashable, Sendable {
    public var lightLeakStyle: LightLeakStyle
    /// Light leak intensity (`0.0...1.0`, `0` disables).
    public var lightLeakIntensity: Double
    /// Vintage dust flecks & delicate hair scratches intensity (`0.0...1.0`, `0` disables).
    public var dustIntensity: Double
    /// Deterministic seed controlling leak & dust placement (varies per roll/photo without flickering).
    public var seed: Int

    public static let none = AnalogOverlayOptions()

    public init(
        lightLeakStyle: LightLeakStyle = .warmEdge,
        lightLeakIntensity: Double = 0.0,
        dustIntensity: Double = 0.0,
        seed: Int = 42
    ) {
        self.lightLeakStyle = lightLeakStyle
        self.lightLeakIntensity = lightLeakIntensity
        self.dustIntensity = dustIntensity
        self.seed = seed
    }

    public var isIdentity: Bool {
        lightLeakIntensity <= 1e-4 && dustIntensity <= 1e-4
    }
}

// MARK: - 90s Point-and-Shoot Quartz LED Date Stamp

public enum QuartzDateColor: String, Codable, CaseIterable, Equatable, Hashable, Sendable {
    case amberOrange
    case rubyRed

    public var displayName: String {
        switch self {
        case .amberOrange: return "Amber LED"
        case .rubyRed: return "Ruby Red"
        }
    }

    public var rgbColor: RGBAColor {
        switch self {
        case .amberOrange: return RGBAColor(red: 1.0, green: 0.44, blue: 0.08, alpha: 1.0)
        case .rubyRed: return RGBAColor(red: 1.0, green: 0.16, blue: 0.06, alpha: 1.0)
        }
    }
}

public enum QuartzDateFormat: String, Codable, CaseIterable, Equatable, Hashable, Sendable {
    /// `'26 12 26`
    case yyMMdd
    /// `12 26 '26`
    case mmDDyy
    /// `26 12 '26`
    case ddMMyy

    public var displayName: String {
        switch self {
        case .yyMMdd: return "'26 12 26"
        case .mmDDyy: return "12 26 '26"
        case .ddMMyy: return "26 12 '26"
        }
    }
}

/// Retro 90s point-and-shoot glowing 7-segment LED date burned into the photo's bottom-right corner.
public struct QuartzDateOptions: Codable, Equatable, Hashable, Sendable {
    public var enabled: Bool
    public var color: QuartzDateColor
    public var format: QuartzDateFormat
    /// Master LED brightness/opacity (`0.2...1.0`).
    public var opacity: Double
    /// Warm optical bloom halo around LED segments (`0.0...1.0`).
    public var glowIntensity: Double

    public static let disabled = QuartzDateOptions()

    public init(
        enabled: Bool = false,
        color: QuartzDateColor = .amberOrange,
        format: QuartzDateFormat = .yyMMdd,
        opacity: Double = 0.92,
        glowIntensity: Double = 0.72
    ) {
        self.enabled = enabled
        self.color = color
        self.format = format
        self.opacity = opacity
        self.glowIntensity = glowIntensity
    }
}

// MARK: - Contact Sheet / Proof Grid Export Options

public enum ContactSheetGridLayout: String, Codable, CaseIterable, Equatable, Hashable, Sendable {
    case grid2x3
    case grid3x3
    case grid3x4
    case grid4x5

    public var displayName: String {
        switch self {
        case .grid2x3: return "2 × 3 (6 / sheet)"
        case .grid3x3: return "3 × 3 (9 / sheet)"
        case .grid3x4: return "3 × 4 (12 / sheet)"
        case .grid4x5: return "4 × 5 (20 / sheet)"
        }
    }

    public var columns: Int {
        switch self {
        case .grid2x3: return 2
        case .grid3x3, .grid3x4: return 3
        case .grid4x5: return 4
        }
    }

    public var rows: Int {
        switch self {
        case .grid2x3, .grid3x3: return 3
        case .grid3x4: return 4
        case .grid4x5: return 5
        }
    }

    public var framesPerSheet: Int { columns * rows }
}

public enum ContactSheetBackground: String, Codable, CaseIterable, Equatable, Hashable, Sendable {
    case darkroomBlack
    case archivalWhite

    public var displayName: String {
        switch self {
        case .darkroomBlack: return "Darkroom Black"
        case .archivalWhite: return "Archival White"
        }
    }
}

public struct ContactSheetOptions: Codable, Equatable, Hashable, Sendable {
    public var gridLayout: ContactSheetGridLayout
    public var background: ContactSheetBackground
    public var sheetTitle: String
    public var showFrameNumbers: Bool
    public var showExifCaptions: Bool
    public var outputWidthPixels: Int
    public var quality: Double

    public init(
        gridLayout: ContactSheetGridLayout = .grid3x4,
        background: ContactSheetBackground = .darkroomBlack,
        sheetTitle: String = "CONTACT SHEET",
        showFrameNumbers: Bool = true,
        showExifCaptions: Bool = true,
        outputWidthPixels: Int = 3000,
        quality: Double = 0.92
    ) {
        self.gridLayout = gridLayout
        self.background = background
        self.sheetTitle = sheetTitle
        self.showFrameNumbers = showFrameNumbers
        self.showExifCaptions = showExifCaptions
        self.outputWidthPixels = outputWidthPixels
        self.quality = quality
    }
}

// MARK: - Per-Photo Selective Darkroom Override

/// Optional per-photo darkroom override allowing individual photos to diverge from the batch preset.
public struct PerPhotoDarkroomOverride: Codable, Equatable, Hashable, Sendable {
    public var tonalAdjustments: TonalAdjustments
    public var filmFilter: FilmStyleFilter
    public var filmFilterIntensity: Double
    public var filmGrainAmount: Double?
    public var analogOverlays: AnalogOverlayOptions
    public var quartzDate: QuartzDateOptions

    public init(
        tonalAdjustments: TonalAdjustments = .neutral,
        filmFilter: FilmStyleFilter = .none,
        filmFilterIntensity: Double = 1.0,
        filmGrainAmount: Double? = nil,
        analogOverlays: AnalogOverlayOptions = .none,
        quartzDate: QuartzDateOptions = .disabled
    ) {
        self.tonalAdjustments = tonalAdjustments
        self.filmFilter = filmFilter
        self.filmFilterIntensity = filmFilterIntensity
        self.filmGrainAmount = filmGrainAmount
        self.analogOverlays = analogOverlays
        self.quartzDate = quartzDate
    }

    public init(copying preset: BatchEditPreset) {
        self.tonalAdjustments = preset.tonalAdjustments
        self.filmFilter = preset.filmFilter
        self.filmFilterIntensity = preset.filmFilterIntensity
        self.filmGrainAmount = preset.filmGrainAmount
        self.analogOverlays = preset.analogOverlays
        self.quartzDate = preset.quartzDate
    }
}
