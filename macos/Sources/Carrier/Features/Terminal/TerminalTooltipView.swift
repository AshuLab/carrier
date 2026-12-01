import CarrierCore
import CarrierUI
import SwiftUI

/// The card that opens beside a terminal's or a split's row when the pointer rests on it (`hoverCard`, as a session's and an epic's do): its name and the lines of
/// `terminalTooltipLines`, the full path, process, status, git state, last command, ports, host and panes, each only when it is known.
struct TerminalTooltipView: View {
    let title: String
    let lines: [TerminalTooltipLine]

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s10) {
            Text(title).scaledFont(14, weight: .semibold).fixedSize(horizontal: false, vertical: true)
            CardFactsGrid(facts: lines.map(Self.fact))
        }
        .padding(Tokens.Space.s14)
        .frame(width: 320, alignment: .leading)
    }

    /// A path, branch, command, port and host is one line of monospaced text cut in the middle; the rest are words.
    private static func fact(_ line: TerminalTooltipLine) -> CardFactsGrid<EmptyView>.Fact {
        let kind: CardFactsGrid<EmptyView>.Fact.Kind =
            switch line.kind {
            case .folder, .lastCommand, .ports, .host: .path
            case .git: .branch
            case .process, .status, .panes: .text
            }
        return .init(label: line.label, value: line.value, kind: kind, detail: line.detail)
    }
}

extension View {
    /// The tooltip of a terminal's or a split's row, from what is known when it opens; not while the row is dragged or its name is open for typing (`enabled`).
    func terminalTooltip(title: String, enabled: Bool, facts: @escaping (Date) -> TerminalTooltipFacts) -> some View {
        hoverCard(enabled: enabled) {
            let now = Date()
            TerminalTooltipView(title: title, lines: terminalTooltipLines(facts(now), now: now))
        }
    }
}
