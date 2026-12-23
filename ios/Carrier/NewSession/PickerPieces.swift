import CarrierCore
import CarrierUI
import SwiftUI

// The pieces the sheets of a new session share (the picker's and the branch one): what floats at the foot of a list, and what floats there.

extension View {
    /// What floats over the foot of a list of the sheet (the search and the `+`, a screen's main button): a safe area inset, so the list scrolls under it, its last row and notices
    /// scroll clear of it, and with the keyboard up it rides above it. The rows fade out under it.
    func floatingFoot(@ViewBuilder _ foot: () -> some View) -> some View {
        safeAreaBar(edge: .bottom, spacing: 0) {
            foot().padding(.horizontal, Tokens.Space.s16).padding(.vertical, Tokens.Space.s8)
        }
        .scrollEdgeEffectStyle(.soft, for: .bottom)
    }
}

/// The search that floats at the foot of a sheet's list.
struct FloatingSearch: View {
    @Binding var text: String
    let prompt: String
    let focus: FocusState<Bool>.Binding

    var body: some View {
        GlassSearchField(text: $text, prompt: prompt, size: .touch, focus: focus)
            .submitLabel(.search).autocorrectionDisabled().textInputAutocapitalization(.never)
    }
}

/// The round accent button beside the search: what a menu or a button draws as its label.
struct FloatingRoundLabel: View {
    let symbol: String
    @Environment(\.pieceTheme) private var theme
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        Image(systemName: symbol).font(.system(size: 20, weight: .semibold)).foregroundStyle(theme.onAccent(scheme))
            .frame(width: 46, height: 46).background(Circle().fill(theme.accent)).contentShape(Circle())
    }
}

/// A screen's one main button, across its foot.
struct PickerMainButton: View {
    let title: String
    var enabled = true
    let action: () -> Void
    @Environment(\.pieceTheme) private var theme
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        Button(action: action) {
            Text(title).scaledFont(17, weight: .semibold).lineLimit(1).truncationMode(.middle)
                .foregroundStyle(enabled ? theme.onAccent(scheme) : Color.secondary).frame(maxWidth: .infinity)
        }
        .buttonStyle(.glassProminent).buttonBorderShape(.capsule).controlSize(.large)
        .disabled(enabled == false)
    }
}
