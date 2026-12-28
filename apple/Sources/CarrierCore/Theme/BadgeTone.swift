import Foundation

/// What a badge says by its colour: the tone of a state, never a colour of its own, so every badge of the app reads the same and keeps its contrast.
/// A tone is a tint; the badge's look (`SoftPill`) is made from it: a soft fill, the word lifted (dark) or deepened (light) until it keeps 4.5:1 over the
/// fill, and an edge that keeps 3:1 over the panel. The word is never the raw tint: green or blue on its own 14 % fill read dim on dark windows.
public enum BadgeTone: Equatable, Sendable {
    /// Grey: a fact with no state to it (a tag, a count, a kind, "Off").
    case neutral
    /// The person's accent: what is going on, what is recommended, what is theirs.
    case accent
    /// Green: fine, or safe to go (Allowed, Ready, Safe to remove).
    case success
    /// Yellow: asks for the person (Needs you, Stale, Not saved yet). Never red unless it is broken.
    case warning
    /// Red: it failed or it is lost.
    case danger
    /// Blue: waiting or in progress, not yet done (Queued, Ready for review).
    case info
    /// The purple GitHub gives a merged pull request.
    case merged
    /// A colour that is data and not a state (a role's, a project's): it is read as any other tint.
    case color(RGBA)

    /// The tones that have a name, in the order the Components window draws them.
    public static let named: [BadgeTone] = [.neutral, .accent, .success, .warning, .danger, .info, .merged]

    /// The Mac's own colour of the tone in `scheme`; `accent` is the one the app is using now (`PieceTheme.accentRGBA`).
    public func tint(_ scheme: ThemeScheme, accent: RGBA) -> RGBA {
        let dark = scheme == .dark
        return switch self {
        case .neutral: RGBA(hex: 0x8e8e93)
        case .accent: accent
        case .success: RGBA(hex: dark ? 0x30d158 : 0x28cd41)
        case .warning: RGBA(hex: dark ? Tokens.Status.attention.dark : 0xffcc00)
        case .danger: RGBA(hex: dark ? 0xff453a : 0xff3b30)
        case .info: RGBA(hex: dark ? 0x0a84ff : 0x007aff)
        case .merged: RGBA(hex: dark ? Tokens.PullRequest.merged.dark : Tokens.PullRequest.merged.light)
        case .color(let rgba): rgba
        }
    }

    /// The fill, the word and the edge of a badge of this tone.
    public func look(_ scheme: ThemeScheme, accent: RGBA, panel: RGBA? = nil) -> SoftPill {
        SoftPill(tint: tint(scheme, accent: accent), scheme: scheme, panel: panel)
    }

    /// The fill of a solid badge, whose word is white: the tint deepened toward black until white keeps 4.5:1 over it (so a light accent or a yellow still reads).
    public func solidFill(_ scheme: ThemeScheme, accent: RGBA) -> RGBA {
        let tint = tint(scheme, accent: accent), white = RGBA(hex: 0xffffff), black = RGBA(hex: 0x000000)
        for step in 0...20 {
            let fill = tint.blended(toward: black, fraction: Double(step) / 20)
            if white.contrastRatio(with: fill) >= 4.5 { return fill }
        }
        return black
    }
}
