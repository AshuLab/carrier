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
    @State private var clearHovered = false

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
                    Button {
                        text = ""
                        focus.wrappedValue = true
                    } label: {
                        Glyph(.closeCircleFilled).foregroundStyle(clearHovered ? .primary : .secondary).padding(.trailing, Tokens.Space.s5)
                    }
                    .buttonStyle(.plain)
                    .onHover { clearHovered = $0 }
                    .help(Copy.pieceClear())
                    .accessibilityLabel(Copy.pieceClear())
                }
            }
    }
}
