import CarrierCore
import CarrierUI
import SwiftUI

/// Snoozed and Archive: one grouped card of two rows, each with its count and a chevron (none, and no tap, while it holds nothing). It closes the Sessions list: after the last group in a long list, and at the bottom of the screen in a short one.
struct SessionsFooter: View {
    let snoozed: Int
    let archived: Int
    let open: (SessionsScreen.Folder) -> Void

    /// About what the card takes, for the screen to tell a short list from a long one.
    static let height: CGFloat = 112

    var body: some View {
        VStack(spacing: 0) {
            line(Copy.snoozedTitle(), icon: .clock, count: snoozed, folder: .snoozed)
            Divider().padding(.leading, Tokens.Space.s16 + Tokens.Space.s20 + Tokens.Space.s12).padding(.trailing, Tokens.Space.s16)
            line(Copy.archiveTitle(), icon: .archive, count: archived, folder: .archive)
        }
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: Tokens.Radius.card, style: .continuous))
    }

    private func line(_ title: String, icon: AppIcon, count: Int, folder: SessionsScreen.Folder) -> some View {
        Button { open(folder) } label: {
            HStack(spacing: Tokens.Space.s12) {
                Glyph(icon, size: 16).foregroundStyle(.secondary).frame(width: Tokens.Space.s20)
                Text(title).scaledFont(15, weight: .medium)
                Spacer(minLength: Tokens.Space.s8)
                Text("\(count)").scaledFont(14).foregroundStyle(.secondary).monospacedDigit()
                if count > 0 { Glyph(.chevronRight, size: 12).foregroundStyle(.tertiary) }
            }
            .padding(.horizontal, Tokens.Space.s16)
            .frame(minHeight: 52)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(count == 0)
        .accessibilityElement(children: .combine)
        .accessibilityValue("\(count)")
    }
}
