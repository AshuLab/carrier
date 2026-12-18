#if os(macOS)
import CarrierCore
import SwiftUI

/// The bar that finds a word in what is open: a loupe, the field, how many matches there are and which one the person is on, and the buttons that move between them and close it.
/// Return goes to the next match and ⇧Return to the previous one; Esc runs `close`. `focus` is held by the caller, which gives the keyboard to the field when the bar opens.
public struct FindBar: View {
    let placeholder: String
    @Binding var query: String
    /// "2 of 5", "No results", or nothing before anything was typed.
    let count: String
    let hasMatches: Bool
    var focus: FocusState<Bool>.Binding
    let previous: () -> Void
    let next: () -> Void
    let close: () -> Void

    public init(
        placeholder: String,
        query: Binding<String>,
        count: String,
        hasMatches: Bool,
        focus: FocusState<Bool>.Binding,
        previous: @escaping () -> Void,
        next: @escaping () -> Void,
        close: @escaping () -> Void
    ) {
        self.placeholder = placeholder
        self._query = query
        self.count = count
        self.hasMatches = hasMatches
        self.focus = focus
        self.previous = previous
        self.next = next
        self.close = close
    }

    public var body: some View {
        HStack(spacing: Tokens.Space.s6) {
            Glyph(.search, size: 13).foregroundStyle(.secondary).accessibilityHidden(true)
            TextField("", text: $query, prompt: Text(placeholder))
                .textFieldStyle(.plain)
                .labelsHidden()
                .scaledFont(12)
                .focused(focus)
                .focusEffectDisabled()
                .accessibilityLabel(placeholder)
                .writingToolsBehavior(.disabled)
                .onKeyPress(.escape) {
                    close()
                    return .handled
                }
                .onKeyPress(.return, phases: .down) { press in
                    if hasMatches { press.modifiers.contains(.shift) ? previous() : next() }
                    return .handled
                }
            Text(count).scaledFont(11).foregroundStyle(.secondary).monospacedDigit().lineLimit(1).fixedSize()
                .accessibilityLabel(count).accessibilityAddTraits(.updatesFrequently)
            IconButton(icon: .chevronUp, name: Copy.pieceFindPrevious(), enabled: hasMatches, shortcut: "⇧↵", action: previous)
            IconButton(icon: .chevronDown, name: Copy.pieceFindNext(), enabled: hasMatches, shortcut: "↵", action: next)
            IconButton(icon: .close, name: Copy.pieceFindClose(), shortcut: "esc", action: close)
        }
        .padding(.horizontal, Tokens.Space.s10)
        .frame(minHeight: 34)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(placeholder)
    }
}
#endif
