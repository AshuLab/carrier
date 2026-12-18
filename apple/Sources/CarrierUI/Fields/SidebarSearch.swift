#if os(macOS)
import CarrierCore
import SwiftUI

/// The search field of a sidebar section, shared by Sessions and Carrier (and Archive): a row of its own under the section's row,
/// not selectable, with a clear button once it has text. Esc runs `close`; the clear button empties the field and keeps the keyboard in it.
public struct SidebarSearchField: View {
    let placeholder: String
    @Binding var text: String
    var focus: FocusState<Bool>.Binding
    let close: () -> Void

    public init(
        placeholder: String,
        text: Binding<String>,
        focus: FocusState<Bool>.Binding,
        close: @escaping () -> Void
    ) {
        self.placeholder = placeholder
        self._text = text
        self.focus = focus
        self.close = close
    }

    public var body: some View {
        TextField(placeholder, text: $text)
            .textFieldStyle(.roundedBorder)
            .focused(focus)
            .onKeyPress(.escape) {
                close()
                return .handled
            }
            .overlay(alignment: .trailing) {
                if text.isEmpty == false {
                    ClearButton(name: Copy.pieceClear()) {
                        text = ""
                        focus.wrappedValue = true
                    }
                    .padding(.trailing, Tokens.Space.s5)
                }
            }
    }
}

/// The × that empties a field or closes a search: brighter under the pointer. `name` is what VoiceOver reads, `help` the tooltip when it says more.
public struct ClearButton: View {
    let name: String
    var help: String?
    let action: () -> Void
    @State private var hovered = false

    public init(name: String, help: String? = nil, action: @escaping () -> Void) { (self.name, self.help, self.action) = (name, help, action) }

    public var body: some View {
        Button(action: action) { Glyph(.closeCircleFilled).foregroundStyle(hovered ? .primary : .secondary) }
            .buttonStyle(.plain)
            .onHover { hovered = $0 }
            .help(help ?? name)
            .accessibilityLabel(name)
    }
}
#endif
