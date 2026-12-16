import Foundation
import Testing

@testable import CarrierCore

// Duplicate as a pure value: another terminal or split like the one given, with no id in common, the same folders and commands, right under the original and in its group.

/// A terminal of two tabs: the first has three splits (the second of them with a command and a name of its own), the second one split.
private func twoTabTerminal(_ registry: inout TerminalRegistry) -> (terminal: UUID, first: TerminalTab, second: TerminalTab) {
    let terminal = UUID()
    let owner = TerminalOwner.terminal(terminal)
    let first = registry.openTab(owner: owner, spec: TerminalLaunchSpec(workingDirectory: "/tmp/web", envVars: ["A": "1"], title: "pnpm dev"), activate: false)
    registry.splitPane(
        first.activePaneId, edge: .trailing,
        spec: TerminalLaunchSpec(workingDirectory: "/tmp/web/logs", command: "tail -f web.log", waitAfterCommand: true, title: "tail", customTitle: "logs"), activate: false)
    registry.splitPane(first.activePaneId, edge: .bottom, spec: TerminalLaunchSpec(workingDirectory: "/tmp/web"), activate: false)
    let second = registry.openTab(owner: owner, spec: TerminalLaunchSpec(workingDirectory: "/tmp/api"), activate: true)
    registry.renameTab(id: first.id, customTitle: "web")
    return (terminal, registry.tab(id: first.id)!, registry.tab(id: second.id)!)
}

struct TerminalDuplicateTests {
    @Test func aDuplicatedSplitSitsRightAfterTheOneItCopiesInItsTabWithItsFolderCommandAndName() throws {
        var registry = TerminalRegistry()
        let (_, first, _) = twoTabTerminal(&registry)
        let source = try #require(first.orderedPanes.first { $0.command != nil }).id
        let position = try #require(first.orderedPaneIds.firstIndex(of: source))
        let before = registry.tab(id: first.id)!
        let copyMade = registry.duplicatePane(source)
        let copy = try #require(copyMade)
        let tab = try #require(registry.tab(id: first.id))
        #expect(tab.orderedPaneIds.count == before.orderedPaneIds.count + 1)
        #expect(tab.orderedPaneIds[position] == source && tab.orderedPaneIds[position + 1] == copy.id)
        #expect(copy.id != source)
        #expect(copy.workingDirectory == "/tmp/web/logs" && copy.command == "tail -f web.log" && copy.waitAfterCommand && copy.customTitle == "logs")
        #expect(copy.title == TerminalPane.untitled)
        #expect(tab.activePaneId == copy.id)
        // the other splits are where they were
        #expect(tab.orderedPaneIds.filter { $0 != copy.id } == before.orderedPaneIds)
        #expect(registry.duplicatePane(UUID()) == nil)
    }

    @Test func aLayoutListsTheCopyRightAfterTheOriginalInItsGroupWithItsLookAndNotItsPin() {
        var layout = TerminalSidebarLayout()
        let group = layout.createGroup(named: "Servers")
        let (a, b, c) = (UUID(), UUID(), UUID())
        layout.move(a, toGroup: group)
        layout.move(b, toGroup: group)
        layout.renameTerminal(a, to: "web")
        layout.setIcon(TerminalIconChoice(mark: .bolt), ofTerminal: a)
        layout.setPinned([a], true)
        let copy = UUID()
        layout.duplicate(a, as: copy)
        #expect(layout.members(of: group, in: [a, b, copy]) == [a, copy, b])
        #expect(layout.name(of: copy) == "web")
        #expect(layout.isPinned(copy) == false && layout.isPinned(a))
        #expect(layout.look(of: copy).icon == layout.look(of: a).icon)
        // twice is the same copy, once; a terminal the layout says nothing about has nothing to copy; the original's entry is as it was
        layout.duplicate(a, as: copy)
        layout.duplicate(c, as: UUID())
        #expect(layout.terminals.map(\.id) == [a, copy, b])
    }

    @Test func aSplitTreeRemapsItsLeavesAndKeepsItsShape() {
        let (a, b, c, x, y, z) = (UUID(), UUID(), UUID(), UUID(), UUID(), UUID())
        let tree = SplitNode.split(axis: .horizontal, ratio: 0.3, first: .leaf(a), second: .split(axis: .vertical, ratio: 0.7, first: .leaf(b), second: .leaf(c)))
        let mapped = tree.remapped([a: x, b: y, c: z])
        #expect(mapped == .split(axis: .horizontal, ratio: 0.3, first: .leaf(x), second: .split(axis: .vertical, ratio: 0.7, first: .leaf(y), second: .leaf(z))))
        #expect(tree.remapped([a: x]).leafPaneIds == [x, b, c])
    }
}
