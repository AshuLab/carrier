import CarrierCore
import CarrierUI
import SwiftUI

/// The card that opens beside a terminal's or a split's row when the pointer rests on it (`hoverCard`, as a session's and an epic's do): its name and the lines of
/// `terminalTooltipLines`, the full path, process, last command, host and panes, each only when it is known.
struct TerminalTooltipView: View {
    let title: String
    /// What runs in it: its icon opens the card, in a tile like the row's.
    let process: TerminalProcess
    let lines: [TerminalTooltipLine]
    /// The names of its splits with what each runs, for a terminal that has several.
    let splits: [(name: String, process: TerminalProcess)]

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s12) {
            HStack(alignment: .top, spacing: Tokens.Space.s10) {
                TerminalProcessIcon(process: process, size: 16)
                    .frame(width: 32, height: 32)
                    .background(RoundedRectangle(cornerRadius: Tokens.Radius.tile).fill(Color.secondary.opacity(0.14)))
                    .accessibilityHidden(true)
                // a long title (a shell's own `user@host:/folder`) is cut in the middle, where the folder it ends in still reads
                Text(title).scaledFont(14, weight: .semibold).lineLimit(2).truncationMode(.middle).frame(maxWidth: .infinity, minHeight: 32, alignment: .leading)
            }
            CardFactsGrid(facts: lines.filter { $0.kind != .panes }.map(Self.fact)) {
                if splits.isEmpty == false, let panes = lines.first(where: { $0.kind == .panes }) {
                    GridRow(alignment: .firstTextBaseline) {
                        Text(panes.label).foregroundStyle(.secondary)
                        VStack(alignment: .leading, spacing: Tokens.Space.s4) {
                            ForEach(splits.indices, id: \.self) { index in
                                HStack(spacing: Tokens.Space.s6) {
                                    TerminalProcessIcon(process: splits[index].process, size: 11).frame(width: 14)
                                    Text(splits[index].name).lineLimit(1).truncationMode(.middle)
                                }
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
        }
        .padding(Tokens.Space.s14)
        .frame(width: 320, alignment: .leading)
    }

    /// A path, branch, command and host is one line of monospaced text cut in the middle; the rest are words.
    private static func fact<Extra: View>(_ line: TerminalTooltipLine) -> CardFactsGrid<Extra>.Fact {
        let kind: CardFactsGrid<Extra>.Fact.Kind =
            switch line.kind {
            case .folder, .lastCommand, .host: .path
            case .process, .panes: .text
            }
        return .init(label: line.label, value: line.value, kind: kind, detail: line.detail)
    }
}

extension View {
    /// The tooltip of a terminal's or a split's row, from what is known when it opens; not while the row is dragged or its name is open for typing (`enabled`).
    /// `process` is what runs in it, for the icon the card opens with.
    func terminalTooltip(title: String, process: TerminalProcess, enabled: Bool, facts: @escaping (Date) -> TerminalTooltipFacts) -> some View {
        hoverCard(enabled: enabled) {
            let now = Date()
            let known = facts(now)
            // the icon of each split is told by its place before the blank names are left out
            let panes: [(name: String, process: TerminalProcess)] = known.splits.enumerated().compactMap { index, name in
                name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : (name, known.splitProcesses.indices.contains(index) ? known.splitProcesses[index] : process)
            }
            TerminalTooltipView(title: title, process: process, lines: terminalTooltipLines(known, now: now), splits: panes.count > 1 ? panes : [])
        }
    }
}
