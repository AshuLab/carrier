import CarrierCore
import CarrierUI
import SwiftUI

/// The box of the command palette and of the quick open: a field with the keyboard at once and the list under it, over a dimmed window, with a footer line. The caller draws the list,
/// and attaches the keys (esc, the arrows and the others) to the box as a whole: they reach it from the field.
struct PaletteBox<List: View>: View {
    /// What the field says while it is empty, and what the box is called to VoiceOver.
    let field: String
    let label: String
    @Binding var query: String
    let footer: String
    let close: () -> Void
    let submit: () -> Void
    @ViewBuilder let list: List
    @FocusState private var focused: Bool

    var body: some View {
        ZStack(alignment: .top) {
            Color.black.opacity(0.24)
                .ignoresSafeArea()
                .onTapGesture(perform: close)
                .accessibilityHidden(true)
            VStack(spacing: Tokens.Space.none) {
                TextField(field, text: $query)
                    .settingsField(icon: .search, focused: $focused)
                    .scaledFont(15)
                    .padding(Tokens.Space.s12)
                    .onSubmit(submit)
                SettingsDivider()
                list
                SettingsDivider()
                Text(footer)
                    .scaledFont(11.5)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, Tokens.Space.s16)
                    .padding(.vertical, Tokens.Space.s8)
            }
            .frame(width: 640)
            .glassSurface(material: .regularMaterial, in: RoundedRectangle(cornerRadius: Tokens.Radius.sheet, style: .continuous))
            .shadow(color: .black.opacity(0.25), radius: 20, y: 8)
            .offset(y: 92)
            .accessibilityElement(children: .contain)
            .accessibilityLabel(label)
            .accessibilityAddTraits(.isModal)
        }
        .onAppear { focused = true }
    }
}
