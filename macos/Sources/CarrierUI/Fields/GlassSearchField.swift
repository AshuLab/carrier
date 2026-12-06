import CarrierCore
import SwiftUI

/// The search of a Settings page's list (Providers, Projects): drawn to the size of the window sidebar's search, a 28 pt glass capsule with the loupe and the text at 13, the
/// system's xmark.circle.fill to clear it and the system's focus colour as its ring. Escape clears it and gives the focus back. It rests on the panel's background at a card's
/// width: put it in a card-less `SettingsGroup(title: "", card: false)`.
public struct GlassSearchField: View {
    @Binding var text: String
    let prompt: String
    @FocusState private var focused: Bool

    public init(text: Binding<String>, prompt: String) { self._text = text; self.prompt = prompt }

    public var body: some View {
        HStack(spacing: Tokens.Space.s6) {
            Glyph(.search, size: 13).foregroundStyle(.secondary).accessibilityHidden(true)
            TextField("", text: $text, prompt: Text(prompt))
                .textFieldStyle(.plain)
                .labelsHidden()
                .scaledFont(13)
                .multilineTextAlignment(.leading)
                .focused($focused)
                .focusEffectDisabled()
                .accessibilityLabel(prompt)
                .writingToolsBehavior(.disabled)
                .onKeyPress(.escape) {
                    text = ""
                    focused = false
                    return .handled
                }
            if text.isEmpty == false {
                Button {
                    text = ""
                    focused = true
                } label: { Image(systemName: "xmark.circle.fill").scaledFont(13).foregroundStyle(.secondary) }
                    .buttonStyle(.plain)
                    .help(Copy.pieceClear())
                    .accessibilityLabel(Copy.pieceClear())
            }
        }
        .padding(.horizontal, Tokens.Space.s8)
        .frame(height: 28)
        .glassEffect(.regular, in: .capsule)
        .overlay { if focused { Capsule().strokeBorder(Color(nsColor: .keyboardFocusIndicatorColor), lineWidth: 2) } }
        .contentShape(Capsule())
        .onTapGesture { focused = true }
        // a page that opens does not put the cursor in its search
        .defaultFocus($focused, false)
    }
}
