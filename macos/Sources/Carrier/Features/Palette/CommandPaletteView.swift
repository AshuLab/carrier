import CarrierCore
import CarrierUI
import SwiftUI

/// The command palette ([palette](../../../../../docs/macos/palette.md)): a box over the window with a field and the list under it, over a dimmed
/// window. It draws only; ⌘P is the window's and closes it as esc does.
struct CommandPaletteView: View {
    let close: () -> Void
    @State private var query = ""
    @FocusState private var focused: Bool

    var body: some View {
        ZStack(alignment: .top) {
            Color.black.opacity(0.24)
                .ignoresSafeArea()
                .onTapGesture(perform: close)
                .accessibilityHidden(true)
            VStack(spacing: Tokens.Space.none) {
                TextField(Copy.paletteField(), text: $query)
                    .settingsField(icon: .search, focused: $focused)
                    .scaledFont(15)
                    .padding(Tokens.Space.s12)
                Divider()
                Text(Copy.paletteEmpty())
                    .scaledFont(13)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 120)
                Divider()
                Text(Copy.paletteCloseHint())
                    .scaledFont(11.5)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, Tokens.Space.s16)
                    .padding(.vertical, Tokens.Space.s8)
            }
            .frame(width: 640)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: Tokens.Radius.sheet, style: .continuous))
            .shadow(color: .black.opacity(0.25), radius: 20, y: 8)
            .offset(y: 92)
            .onKeyPress(.escape) {
                close()
                return .handled
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(Copy.shortcutPalette())
            .accessibilityAddTraits(.isModal)
        }
        .onAppear { focused = true }
    }
}
