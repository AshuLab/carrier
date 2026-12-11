import Foundation

/// What a piece drawn in a color the person chose (the accent, a risk color) is made of, so its word and its edge read over any color: a soft fill of the
/// color, the word in the same color lifted (dark) or deepened (light) until it keeps 4.5:1 over that fill, and an edge that keeps 3:1 over the panel.
/// The word is never a fixed white: over a light accent (yellow, green, white) it did not read.
public struct SoftPill: Equatable, Sendable {
    public let fill: RGBA
    public let ink: RGBA
    public let edge: RGBA

    /// How much of the color the fill takes over the quiet capsule under it, the first that lets the word reach its contrast: a very light color (white, pale
    /// yellow) in the dark makes a fill so light that even white words do not read on it, so it takes less of it.
    static let fillAlphas = [0.28, 0.2, 0.14, 0.08]
    /// The quiet capsule the piece moves on: `primary` at this opacity over the panel (`SegmentedChoice`).
    public static let trackAlpha = 0.06
    /// What the word is lifted to over the fill, and the edge over the panel: a little over the 4.5:1 and 3:1 the guide asks, since the real panel is a material
    /// that is lighter or darker than the one this reads (`SoftPillTests` checks the range).
    static let inkTarget = 4.8, edgeTarget = 3.0

    /// The panel a popover is, for the numbers: the system's, a little over or under what the material shows.
    static func panel(_ scheme: ThemeScheme) -> RGBA { RGBA(hex: scheme == .dark ? 0x2c2c2e : 0xf6f6f8) }

    public init(tint: RGBA, scheme: ThemeScheme, panel: RGBA? = nil) {
        let panel = panel ?? Self.panel(scheme)
        let toward = RGBA(hex: scheme == .dark ? 0xffffff : 0x000000)
        let track = panel.covered(by: RGBA(red: toward.red, green: toward.green, blue: toward.blue, alpha: Self.trackAlpha))
        var fill = track, ink = tint
        for alpha in Self.fillAlphas {
            fill = track.covered(by: RGBA(red: tint.red, green: tint.green, blue: tint.blue, alpha: alpha))
            ink = Self.lifted(tint, toward: toward, over: fill, target: Self.inkTarget)
            if ink.contrastRatio(with: fill) >= Self.inkTarget { break }
        }
        self.fill = fill
        self.ink = ink
        self.edge = Self.lifted(tint, toward: toward, over: panel, target: Self.edgeTarget)
    }

    /// `color` moved toward `toward` in steps of a twentieth until it keeps `target` over `ground`.
    private static func lifted(_ color: RGBA, toward: RGBA, over ground: RGBA, target: Double) -> RGBA {
        var shown = color
        for step in 0...20 {
            shown = color.blended(toward: toward, fraction: Double(step) / 20)
            if shown.contrastRatio(with: ground) >= target { break }
        }
        return shown
    }
}

/// The risk scale of an access option, the Mac's own green, orange and red in each version.
public func riskTint(index: Int, count: Int, scheme: ThemeScheme) -> RGBA {
    let t = Double(index) / Double(max(count - 1, 2))
    let steps: [UInt32] = scheme == .dark ? [0x30d158, 0xff9f0a, 0xff453a] : [0x28cd41, 0xff9500, 0xff3b30]
    return RGBA(hex: t < 0.34 ? steps[0] : t < 0.67 ? steps[1] : steps[2])
}
