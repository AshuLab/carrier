import CarrierCore
import CarrierUI
import SwiftUI

// The pieces a new session's empty chat and its branch sheet share: a card of rows, a row of one, and a filter chip.

/// A card of rows with a line between them, outside a list (a list draws its own).
struct InsetCard<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        VStack(spacing: Tokens.Space.none) {
            Group(subviews: content) { rows in
                ForEach(rows) { row in
                    if row.id != rows.first?.id { Divider().padding(.leading, Tokens.Space.s14 + CardRowMetrics.mark + Tokens.Space.s12) }
                    row
                }
            }
        }
        .background(Color.themeRaised, in: CardRowMetrics.card)
        // a pressed row lights up to the card's corners and no further
        .clipShape(CardRowMetrics.card)
    }
}

/// The measures of a row and its card.
private enum CardRowMetrics {
    static let mark: CGFloat = 20
    static var card: RoundedRectangle { RoundedRectangle(cornerRadius: Tokens.Radius.sheet, style: .continuous) }
}

/// A row: its mark at the left, its name with a line under it, and what it does at the right. Both texts are one line, cut in the middle.
struct CardRow<Mark: View, Trailing: View>: View {
    let title: Text
    var detail: Text?
    @ViewBuilder let mark: Mark
    @ViewBuilder let trailing: Trailing

    var body: some View {
        HStack(spacing: Tokens.Space.s12) {
            mark.foregroundStyle(.secondary).frame(width: CardRowMetrics.mark).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Tokens.Space.s2) {
                title.scaledFont(16).foregroundStyle(.primary).lineLimit(1).truncationMode(.middle)
                detail?.scaledFont(13).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
            }
            Spacer(minLength: Tokens.Space.s4)
            trailing
        }
        .frame(minHeight: 44).contentShape(Rectangle())
    }
}

extension View {
    /// The room a row of an `InsetCard` has around it, part of what a tap takes.
    func cardInset() -> some View { padding(.horizontal, Tokens.Space.s14).padding(.vertical, Tokens.Space.s4).contentShape(Rectangle()) }
}

/// A row of an `InsetCard` that is a button: it lights up while pressed.
struct CardButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.background(Color.primary.opacity(configuration.isPressed ? 0.08 : 0))
    }
}

/// A small capsule that narrows a list to one of its kinds: on the accent while it is the one shown, with a finger's room around it.
struct FilterChip: View {
    let title: String
    let on: Bool
    let action: () -> Void
    @Environment(\.pieceTheme) private var theme
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        Button(action: action) {
            Text(title).scaledFont(13, weight: .medium).lineLimit(1)
                .foregroundStyle(on ? theme.onAccent(scheme) : Color.primary)
                .padding(.horizontal, Tokens.Space.s12).padding(.vertical, Tokens.Space.s6)
                .background(Capsule().fill(on ? theme.accent : Color.primary.opacity(0.08)))
                .padding(.vertical, Tokens.Space.s6).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}
