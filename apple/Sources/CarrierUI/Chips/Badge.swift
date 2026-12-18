#if os(macOS)
import CarrierCore
import SwiftUI

/// What a badge says inside: an optional icon or dot, the word and an optional arrow. The word is never wrapped.
public struct BadgeLabel: View {
    let text: String
    let icon: AppIcon?
    let trailingIcon: AppIcon?
    let dot: Bool
    let small: Bool

    public var body: some View {
        HStack(spacing: small ? Tokens.Space.s3 : Tokens.Space.s4) {
            if let icon {
                Glyph(icon, size: small ? 9 : 10)
            } else if dot {
                Circle().fill(.foreground).frame(width: 6, height: 6)
            }
            Text(text).lineLimit(1).truncationMode(.tail)
            if let trailingIcon { Glyph(trailingIcon, size: small ? 8 : 9).opacity(0.8) }
        }
    }
}

/// A short word in a capsule that says what a state of a thing is, or counts something, or tags it: the one capsule of the app.
/// Its colour is a `BadgeTone`, never a `Color`: the fill, the word and the edge come from `SoftPill`, so the word keeps 4.5:1 over its fill in light and dark and over
/// any accent; and the state is never the colour alone, since the word is always there (and, when the person asks for shapes, the icon or the dot).
/// `Badge("Word", tone:)` is the usual one; `Badge(tone:) { content }` takes content of its own (a count with a button, a model with its account's mark) and gives it
/// the same fill, padding and size.
public struct Badge<Content: View>: View {
    public enum Style: Sendable {
        /// A fill of the tone: a state.
        case soft
        /// Only the edge of the tone, on the panel: a kind or a tag that is quieter than a state.
        case outline
        /// The tone deepened until white reads over it: a count over an icon, a filter that is on, a hint to press.
        case solid
        /// Grey that follows the row it is in (`rowState`): a quiet fill at rest, a deeper one under the pointer, a light one on the selected row. For the pieces of a sidebar row.
        case subtle
        /// As `subtle`, with no fill until the pointer or the selection is on the row; the capsule is there, so nothing moves when it shows.
        case ghost
    }

    public enum Size: Sendable {
        /// 11 pt: a row of a card, a header.
        case regular
        /// 10 pt: beside a title that is itself small, in a dense list or a sidebar.
        case small
    }

    let tone: BadgeTone
    let style: Style
    let size: Size
    let content: Content

    @Environment(\.colorScheme) private var scheme
    @Environment(\.pieceTheme) private var theme
    @Environment(\.rowState) private var rowState

    public init(tone: BadgeTone = .neutral, style: Style = .soft, size: Size = .regular, @ViewBuilder content: () -> Content) {
        self.tone = tone
        self.style = style
        self.size = size
        self.content = content()
    }

    private var themeScheme: ThemeScheme { scheme == .dark ? .dark : .light }

    public var body: some View {
        let accent = theme.accentRGBA(themeScheme)
        let look = tone.look(themeScheme, accent: accent)
        content
            .scaledFont(size == .regular ? 11 : 10, weight: .medium).monospacedDigit()
            .foregroundStyle(ink(look))
            .padding(.horizontal, size == .regular ? Tokens.Space.s8 : Tokens.Space.s6)
            .padding(.vertical, size == .regular ? Tokens.Space.s2 : Tokens.Space.s1)
            .background { shape(look, accent: accent) }
    }

    private func ink(_ look: SoftPill) -> Color {
        switch style {
        case .soft, .outline: Color(look.ink)
        case .solid: .white
        case .subtle, .ghost: rowState == .selected ? Color.white.opacity(0.72) : .secondary
        }
    }

    @ViewBuilder private func shape(_ look: SoftPill, accent: RGBA) -> some View {
        switch style {
        case .soft: Capsule().fill(Color(look.fill))
        case .outline: Capsule().strokeBorder(Color(look.edge), lineWidth: 1)
        case .solid: Capsule().fill(Color(tone.solidFill(themeScheme, accent: accent)))
        case .subtle: Capsule().fill(quiet(resting: 0.08))
        case .ghost: Capsule().fill(quiet(resting: 0))
        }
    }

    private func quiet(resting: Double) -> Color {
        switch rowState {
        case .resting: Color.primary.opacity(resting)
        case .hovered: Color.primary.opacity(resting == 0 ? 0.1 : 0.13)
        case .selected: Color.white.opacity(0.14)
        }
    }
}

extension Badge where Content == BadgeLabel {
    /// - Parameters:
    ///   - icon: before the word, for a state with a symbol (a check, a warning).
    ///   - trailingIcon: after it, for a badge that opens something (`.arrowUpRight`).
    ///   - dot: a 6 pt dot before the word, for a live state; ignored when there is an `icon`.
    public init(_ text: String, tone: BadgeTone = .neutral, icon: AppIcon? = nil, trailingIcon: AppIcon? = nil, dot: Bool = false, style: Style = .soft, size: Size = .regular) {
        self.init(tone: tone, style: style, size: size) {
            BadgeLabel(text: text, icon: icon, trailingIcon: trailingIcon, dot: dot, small: size == .small)
        }
    }
}
#endif
