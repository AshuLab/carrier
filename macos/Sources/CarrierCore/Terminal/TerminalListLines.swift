import Foundation

/// One line under a group's header (or among the loose terminals): a terminal's row and, while the person has it open, its tabs or splits.
public struct TerminalListLine: Identifiable {
    public enum Content {
        case row(TerminalSidebarRow, grouped: Bool)
        /// A tab of a terminal that has several, under its row.
        case tab(TerminalTab, of: StandaloneTerminalSummary, under: TerminalRowID)
        /// A split, under its terminal's row (`depth` 1) or under its tab's (`depth` 2); `tab` is the one it is in.
        case split(TerminalPane, tab: TerminalTab, of: StandaloneTerminalSummary, depth: Int, under: TerminalRowID)
    }

    public let id: String
    public let content: Content
}

/// One block of the list: the loose terminals, the pinned ones or a group. A group's rows are always in its block, drawn or not: folding closes them over their
/// own height instead of taking them out, so the blocks under it slide by the same layout that closes it, in one movement (a row taken out leaves a ghost of
/// its old size for the others to slide over).
public struct TerminalListBlock: Identifiable {
    public let id: String
    public let label: TerminalSidebarSection.Label?
    public let group: TerminalGroup?
    public let count: Int
    public let lines: [TerminalListLine]
    /// Whether its rows are shown: a block with no group always is, a group's unless it is folded (a search opens every group).
    public let open: Bool
}

/// The blocks of the list, in order, each with its lines: every terminal followed by its tabs or splits while it is open.
public func terminalListBlocks(
    _ sections: [TerminalSidebarSection], searching: Bool, expanded: Set<UUID>, expandedTabs: Set<UUID>
) -> [TerminalListBlock] {
    sections.map { section in
        var lines: [TerminalListLine] = []
        for row in section.rows {
            let place = row.id.place == .pinned ? "pinned" : "body"
            lines.append(TerminalListLine(id: "row-\(row.summary.id)-\(place)", content: .row(row, grouped: section.group != nil)))
            guard expanded.contains(row.summary.id) else { continue }
            let summary = row.summary
            if summary.tabs.count > 1 {
                for tab in summary.tabs {
                    lines.append(TerminalListLine(id: "tab-\(tab.id)-\(place)", content: .tab(tab, of: summary, under: row.id)))
                    guard expandedTabs.contains(tab.id), tab.paneCount > 1 else { continue }
                    for pane in tab.orderedPanes {
                        lines.append(TerminalListLine(id: "pane-\(pane.id)-\(place)", content: .split(pane, tab: tab, of: summary, depth: 2, under: row.id)))
                    }
                }
            } else {
                for pane in summary.panes {
                    lines.append(TerminalListLine(id: "pane-\(pane.id)-\(place)", content: .split(pane, tab: summary.activeTab, of: summary, depth: 1, under: row.id)))
                }
            }
        }
        return TerminalListBlock(
            id: section.id, label: section.label, group: section.group, count: section.count, lines: lines,
            open: section.group == nil || searching || section.group?.collapsed == false)
    }
}
