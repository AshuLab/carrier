#if os(macOS)
import CarrierCore
import SwiftUI

/// The facts of a card that opens on a row (`SessionPeekView`, `EpicCardView`): a quiet label and a value drawn by its kind. A path or a
/// branch is one line cut in the middle, with the whole of it in its tooltip and selectable to copy, so a long one never breaks over four
/// lines; an agent is its account's mark and short name.
public struct CardFactsGrid<Extra: View>: View {
    /// One line: a quiet label and a value. `kind` says how the value is drawn, so a long path or branch is cut in the middle on one line instead of broken
    /// over several.
    public struct Fact {
        public enum Kind {
            /// Words, which wrap.
            case text
            /// A folder: monospaced, one line, cut in the middle, whole in its tooltip.
            case path
            /// A branch: the branch mark and its name, monospaced, one line, cut in the middle.
            case branch
            /// A chat agent: its account's mark and the short name it goes by; `value` is whole in its tooltip.
            case account(mark: AccountMark, name: String)
        }

        var label: String
        var value: String
        var kind = Kind.text
        /// A line under the value, smaller and quiet: where it comes from or its whole path.
        var detail: String?

        public init(label: String, value: String, kind: Kind = Kind.text, detail: String? = nil) {
            self.label = label
            self.value = value
            self.kind = kind
            self.detail = detail
        }
    }

    let facts: [Fact]
    /// More rows after the facts, in the same columns (a session's pull request, its changes and what it waits for).
    @ViewBuilder var extra: () -> Extra

    public init(facts: [Fact], @ViewBuilder extra: @escaping () -> Extra) { self.facts = facts; self.extra = extra }

    public var body: some View {
        Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 6) {
            ForEach(facts.indices, id: \.self) { index in
                GridRow(alignment: .firstTextBaseline) {
                    Text(facts[index].label).foregroundStyle(.secondary)
                    VStack(alignment: .leading, spacing: Tokens.Space.s2) {
                        value(facts[index])
                        if let detail = facts[index].detail {
                            Text(detail).scaledFont(10, design: .monospaced).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            extra()
        }
        .sidebarFont(.detail)
    }

    @ViewBuilder private func value(_ fact: Fact) -> some View {
        switch fact.kind {
        case .text:
            Text(fact.value).fixedSize(horizontal: false, vertical: true)
        case .path:
            Text(fact.value).scaledFont(10.5, design: .monospaced).lineLimit(1).truncationMode(.middle).help(fact.value).textSelection(.enabled)
        case .branch:
            HStack(spacing: Tokens.Space.s5) {
                Glyph(.gitBranch, size: 10).foregroundStyle(.secondary).accessibilityHidden(true)
                Text(fact.value).scaledFont(10.5, design: .monospaced).lineLimit(1).truncationMode(.middle).textSelection(.enabled)
            }
            .help(fact.value)
        case .account(let mark, let name):
            HStack(spacing: Tokens.Space.s5) {
                mark.accessibilityHidden(true)
                Text(name).lineLimit(1)
            }
            .help(fact.value)
        }
    }
}

extension CardFactsGrid where Extra == EmptyView {
    public init(facts: [Fact]) { self.init(facts: facts, extra: { EmptyView() }) }
}
#endif
