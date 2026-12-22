import CarrierCore
import CarrierUI
import SwiftUI

/// Snoozed and Archive: two plain rows, the last rows of the Sessions list (no card): each with its count and a small chevron (none, and no tap, while it holds nothing), quieter than a session.
/// They are rows of the list itself, so they follow the last group and scroll with it, in a short list as in a long one.
struct SessionsFooter: View {
    let snoozed: Int
    let archived: Int
    let open: (SessionsScreen.Folder) -> Void

    var body: some View {
        line(Copy.snoozedTitle(), icon: .clock, count: snoozed, folder: .snoozed)
        line(Copy.archiveTitle(), icon: .archive, count: archived, folder: .archive)
    }

    private func line(_ title: String, icon: AppIcon, count: Int, folder: SessionsScreen.Folder) -> some View {
        Button { open(folder) } label: {
            HStack(spacing: Tokens.Space.s12) {
                Glyph(icon, size: 15).foregroundStyle(.tertiary).frame(width: Tokens.Space.s20)
                Text(title).scaledFont(14.5).foregroundStyle(.secondary)
                Spacer(minLength: Tokens.Space.s8)
                Text("\(count)").scaledFont(14).foregroundStyle(.tertiary).monospacedDigit()
                Glyph(.chevronRight, size: 11).foregroundStyle(.quaternary).opacity(count > 0 ? 1 : 0)
            }
            .frame(minHeight: 40)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(count == 0)
        .listRowBackground(Color.clear)
        .listRowInsets(EdgeInsets(top: 0, leading: Tokens.Space.s20, bottom: 0, trailing: Tokens.Space.s20))
        .accessibilityElement(children: .combine)
        .accessibilityValue("\(count)")
    }
}
