import CarrierCore
import SwiftUI

/// A card of the home of a page that has screens, one full-width row: a tile in the screen's colour with its icon, its title and the one line about what it holds beside it
/// (the line has the width to read whole), a blue "N changes" pill (`changes`: how many of its screen's settings differ from their default; nothing while it is none) and a ›
/// at the right, and under them whatever the card has to say about its state (`status`: a notice with a button). It opens its screen on a click anywhere on the row; `status`
/// is outside that button, so a button in it is its own.
public struct SectionCard<Status: View>: View {
    let title: String
    let detail: String
    let icon: AppIcon
    let tint: Color
    var changes = 0
    let action: () -> Void
    @ViewBuilder var status: Status
    @Environment(\.colorScheme) private var scheme
    @Environment(\.pieceTheme) private var theme

    public init(title: String, detail: String, icon: AppIcon, tint: Color, changes: Int = 0, action: @escaping () -> Void, @ViewBuilder status: () -> Status) {
        (self.title, self.detail, self.icon, self.tint, self.changes, self.action, self.status) = (title, detail, icon, tint, changes, action, status())
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s10) {
            Button(action: action) {
                HStack(spacing: Tokens.Space.s10) {
                    Glyph(icon, size: 15, bold: true).foregroundStyle(.white)
                        .frame(width: 32, height: 32).background(RoundedRectangle(cornerRadius: Tokens.Radius.tile, style: .continuous).fill(tint))
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: Tokens.Space.s2) {
                        Text(title).scaledFont(13, weight: .semibold)
                        Text(detail).scaledFont(11.5).foregroundStyle(.secondary)
                    }
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: Tokens.Space.s8)
                    if changes > 0 {
                        Text(Copy.pieceChanges(count: changes)).scaledFont(10.5, weight: .semibold).foregroundStyle(theme.accentInk(scheme)).fixedSize()
                            .padding(.horizontal, Tokens.Space.s8).padding(.vertical, Tokens.Space.s1).background(Capsule().fill(.tint.opacity(0.2)))
                    }
                    Glyph(.chevronRight, size: 12, bold: true).foregroundStyle(.tertiary).accessibilityHidden(true)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            status
        }
        .padding(Tokens.Space.s12)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: Tokens.Radius.card).fill(Color.secondary.opacity(0.08)))
        .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.card).strokeBorder(Color.secondary.opacity(0.12), lineWidth: 0.5))
    }
}

extension SectionCard where Status == EmptyView {
    public init(title: String, detail: String, icon: AppIcon, tint: Color, changes: Int = 0, action: @escaping () -> Void) {
        self.init(title: title, detail: detail, icon: icon, tint: tint, changes: changes, action: action, status: { EmptyView() })
    }
}
