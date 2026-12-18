import Foundation

/// How the window's background picture is drawn: the person's blur, veil and saturation, each kept inside its range (what a slider offers is what a view
/// can draw), and the least blur and veil this picture needs for the text to stay readable over it in the scheme showing now. The person's own values
/// are kept apart from those least ones, so what they chose comes back when the picture or the scheme asks for less.
public struct BackgroundLook: Equatable, Sendable {
    public static let blurRange = 0.0...40.0
    public static let veilRange = 0.0...0.9
    public static let saturationRange = 0.4...1.6
    public static let blurStep = 1.0
    public static let veilStep = 0.01
    public static let saturationStep = 0.01

    /// What the person chose, inside the ranges.
    public let blur: Double
    public let veil: Double
    public let saturation: Double
    /// The least blur and the least veil the picture asks for; 0 and 0 with no picture or one that could not be measured.
    public let minimumBlur: Double
    public let veilFloor: Double
    /// The color the veil is made of.
    public let window: RGBA

    /// `legibility` is the picture's measure (nil with no picture), `window` the opaque color the veil is made of (`opaqueWindow`).
    public init(blur: Double, veil: Double, saturation: Double, legibility: BackgroundLegibility?, scheme: ThemeScheme, window: RGBA) {
        self.blur = Self.clamp(blur, Self.blurRange)
        self.veil = Self.clamp(veil, Self.veilRange)
        self.saturation = Self.clamp(saturation, Self.saturationRange)
        self.window = window
        minimumBlur = legibility?.minimumBlur ?? 0
        veilFloor = legibility?.veilFloor(scheme: scheme, window: window, text: Self.text(scheme)) ?? 0
    }

    /// The blur drawn: the person's, or the picture's least when that is more.
    public var shownBlur: Double { max(blur, minimumBlur) }

    /// The veil drawn, from 0 to 0.9.
    public var shownVeil: Double { max(veil, veilFloor) }

    /// The slider's range for the blur and for the veil: from the picture's least to the end of the range.
    public var blurSlider: ClosedRange<Double> { minimumBlur...Self.blurRange.upperBound }
    public var veilSlider: ClosedRange<Double> { veilFloor...Self.veilRange.upperBound }

    /// The window's color as a solid one: the theme's own, or Carrier's while the theme lets the system's show through (translucent windows).
    public static func opaqueWindow(_ surfaces: ThemeSurfaces, scheme: ThemeScheme) -> RGBA {
        surfaces.window.alpha == 1 ? surfaces.window : themeSurfaces(.carrier, scheme: scheme, translucent: false).window
    }

    /// The primary text of the scheme, the one the veil has to keep readable.
    private static func text(_ scheme: ThemeScheme) -> RGBA { scheme == .dark ? RGBA(hex: 0xf2f2f4) : RGBA(hex: 0x1d1d1f) }

    private static func clamp(_ value: Double, _ range: ClosedRange<Double>) -> Double { min(max(value, range.lowerBound), range.upperBound) }
}
