import SwiftUI

/// The find bar, the default look: a native search field over the pane while `session.isFindOpen`.
/// Typing highlights every match in the grid and jumps to the newest; Enter goes to the next older one, ⇧Enter to the
/// next newer one, Esc closes. A host opens it from its own ⌘F (and ⌘G, ⇧⌘G with `selectNextMatch`,
/// `selectPreviousMatch`), or draws its own over `search(_:)` and `searchState`.
/// Its material, padding, corner radius, margin and widths are settings in `configuration.find`.
public struct FindBar: View {
    public let session: TerminalSession
    @State private var query = ""
    @FocusState private var focused: Bool

    public init(session: TerminalSession) { self.session = session }

    public var body: some View {
        if session.isFindOpen {
            FindBarRow(
                find: session.configuration.find, count: count, canStep: (session.searchState?.total ?? 0) > 0,
                previous: session.selectPreviousMatch, next: session.selectNextMatch, done: close
            ) {
                TextField("Find", text: $query)
                    .textFieldStyle(.roundedBorder)
                    .focused($focused)
                    .onSubmit { session.selectNextMatch() }
                    .onKeyPress(.return, phases: .down) { press in
                        guard press.modifiers.contains(.shift) else { return .ignored }
                        session.selectPreviousMatch()
                        return .handled
                    }
                    .onExitCommand(perform: close)
                    .accessibilityLabel("Find in terminal")
            }
            .onAppear {
                query = session.searchState?.query ?? ""
                focused = true
            }
            // The session selects the newest match once it finds one, as Safari does as you type.
            .onChange(of: query) { _, value in session.search(value) }
        }
    }

    private var count: String {
        guard let state = session.searchState else { return "" }
        // While the scrollback is read the count grows: shown as it is, with an ellipsis.
        let more = state.isSearching ? "…" : ""
        guard state.total > 0 else { return state.isSearching ? "Searching…" : "No matches" }
        return (state.selected.map { "\($0 + 1) of \(state.total)" } ?? "\(state.total)") + more
    }

    private func close() {
        session.isFindOpen = false
        session.focus()
    }
}

/// The bar's controls around its search field, as the find bar and a preview of it draw them: the field between `fieldWidths`, the count, previous and next, Done.
struct FindBarRow<Field: View>: View {
    let find: TerminalConfiguration.Find
    let count: String
    let canStep: Bool
    let previous: () -> Void
    let next: () -> Void
    let done: () -> Void
    @ViewBuilder let field: Field

    var body: some View {
        HStack(spacing: find.spacing) {
            field.frame(minWidth: find.fieldWidths.min, maxWidth: find.fieldWidths.max)
            Text(count)
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
                .frame(minWidth: find.countMinWidth, alignment: .trailing)
            ControlGroup {
                Button(action: previous) { Image(systemName: "chevron.up") }
                    .help("Previous Match (⇧⏎)")
                Button(action: next) { Image(systemName: "chevron.down") }
                    .help("Next Match (⏎)")
            }
            .controlGroupStyle(.navigation)
            .disabled(canStep == false)
            Button("Done", action: done)
        }
        .controlSize(.small)
        .modifier(FindBarChrome(find: find))
    }
}

extension FindMaterial {
    /// The system's material of the same name.
    var material: Material {
        switch self {
        case .ultraThin: .ultraThinMaterial
        case .thin: .thinMaterial
        case .regular: .regularMaterial
        case .thick: .thickMaterial
        case .ultraThick: .ultraThickMaterial
        case .bar: .bar
        }
    }
}

/// What is around the bar's controls: `padding`, the material on a rounded rectangle of `cornerRadius`, and `margin` outside it.
struct FindBarChrome: ViewModifier {
    let find: TerminalConfiguration.Find

    func body(content: Content) -> some View {
        content
            .padding(find.padding)
            .background(find.material.material, in: RoundedRectangle(cornerRadius: find.cornerRadius))
            .padding(find.margin)
    }
}
