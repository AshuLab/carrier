#if os(macOS)
import CarrierCore
import SwiftUI

/// The header's Search toggle, which opens in place into a 220 pt search field on a quiet flat capsule: the button's own width grows to the field's while the two cross-fade, and
/// what is beside it moves over with it (the width is this view's own, so the row follows each frame of it), and the same way back.
public struct ToolbarSearchField: View {
    @Binding var query: String?
    let placeholder: String
    let focused: FocusState<Bool>.Binding
    var onDismiss: (() -> Void)? = nil
    /// What the closed button measures, so the width has a number to leave from and come back to.
    @State private var closedWidth: CGFloat?

    public init(
        query: Binding<String?>,
        placeholder: String,
        focused: FocusState<Bool>.Binding,
        onDismiss: (() -> Void)? = nil
    ) {
        self._query = query
        self.placeholder = placeholder
        self.focused = focused
        self.onDismiss = onDismiss
    }

    private static let openWidth: CGFloat = 220

    public var body: some View {
        let open = query != nil
        ZStack {
            if open {
                field.transition(.opacity)
            } else {
                ToolbarPillButton(title: Copy.pieceSearch(), icon: .search) {
                    query = ""
                    focused.wrappedValue = true
                }
                .fixedSize()
                .onGeometryChange(for: CGFloat.self, of: { $0.size.width }) { closedWidth = $0 }
                .transition(.opacity)
            }
        }
        .frame(width: open ? Self.openWidth : closedWidth, height: ToolbarPillButton.height)
        .background(Capsule().fill(Color.primary.opacity(open ? 0.07 : 0)))
        .clipShape(Capsule())
        .animation(.smooth(duration: 0.25), value: open)
    }

    private var field: some View {
        HStack(spacing: Tokens.Space.s6) {
            Glyph(.search)
                .foregroundStyle(.secondary)
                .frame(width: 16, height: 16)
                .accessibilityHidden(true)
            TextField(placeholder, text: Binding(get: { query ?? "" }, set: { query = $0 }))
                .textFieldStyle(.plain)
                .scaledFont(12)
                .focused(focused)
                .onKeyPress(.escape) {
                    dismiss()
                    return .handled
                }
            ClearButton(name: Copy.pieceCloseSearch(), help: Copy.pieceCloseSearchHelp(), action: dismiss)
        }
        .padding(.horizontal, Tokens.Space.s12)
        .frame(width: Self.openWidth)
    }

    private func dismiss() {
        query = nil
        onDismiss?()
    }
}
#endif
