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
            let find = session.configuration.find
            HStack(spacing: find.spacing) {
                TextField("Find", text: $query)
                    .textFieldStyle(.roundedBorder)
                    .frame(minWidth: find.fieldMinWidth, maxWidth: find.fieldWidths.max)
                    .focused($focused)
                    .onSubmit { session.selectNextMatch() }
                    .onKeyPress(.return, phases: .down) { press in
                        guard press.modifiers.contains(.shift) else { return .ignored }
                        session.selectPreviousMatch()
                        return .handled
                    }
                    .onExitCommand(perform: close)
                    .accessibilityLabel("Find in terminal")
                Text(count)
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .frame(minWidth: find.countMinWidth, alignment: .trailing)
                ControlGroup {
                    Button(action: session.selectPreviousMatch) { Image(systemName: "chevron.up") }
                        .help("Previous Match (⇧⏎)")
                    Button(action: session.selectNextMatch) { Image(systemName: "chevron.down") }
                        .help("Next Match (⏎)")
                }
                .controlGroupStyle(.navigation)
                .disabled((session.searchState?.total ?? 0) == 0)
                Button("Done", action: close)
            }
            .controlSize(.small)
            .modifier(FindBarChrome(find: find))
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
