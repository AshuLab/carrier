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
    @Test func aDuplicatedTerminalSharesNoIdAndKeepsFoldersCommandsNamesAndTheLayout() throws {
        var registry = TerminalRegistry()
        let (terminal, first, second) = twoTabTerminal(&registry)
        let copyMade = registry.duplicateTerminal(terminal)
        let copy = try #require(copyMade)
        #expect(copy != terminal)

        let originals = registry.tabs(for: .terminal(terminal))
        let copies = registry.tabs(for: .terminal(copy))
        #expect(originals == [first, second])
        #expect(copies.count == 2)
        // new tab ids and new pane ids everywhere
        #expect(Set(copies.map(\.id)).isDisjoint(with: originals.map(\.id)))
        #expect(Set(copies.flatMap(\.orderedPaneIds)).isDisjoint(with: originals.flatMap(\.orderedPaneIds)))
        #expect(Set(registry.allPaneIds).count == 8)
        // each copy is its original with every id swapped for its own: the same tree, folders, commands, environment and names
        for (original, duplicate) in zip(originals, copies) {
            #expect(duplicate.owner == .terminal(copy))
            #expect(duplicate.customTitle == original.customTitle)
            #expect(duplicate.orderedPanes.map(\.workingDirectory) == original.orderedPanes.map(\.workingDirectory))
            #expect(duplicate.orderedPanes.map(\.command) == original.orderedPanes.map(\.command))
            #expect(duplicate.orderedPanes.map(\.waitAfterCommand) == original.orderedPanes.map(\.waitAfterCommand))
            #expect(duplicate.orderedPanes.map(\.envVars) == original.orderedPanes.map(\.envVars))
            #expect(duplicate.orderedPanes.map(\.customTitle) == original.orderedPanes.map(\.customTitle))
            let ids = Dictionary(uniqueKeysWithValues: zip(original.orderedPaneIds, duplicate.orderedPaneIds))
            #expect(original.root.remapped(ids) == duplicate.root)
            // the title the shell had set is not copied: the new shell sets its own
            #expect(duplicate.orderedPanes.allSatisfy { $0.title == TerminalPane.untitled })
        }
        // the open tab and pane are the copies of the open ones
        #expect(registry.activeTab(for: .terminal(copy))?.id == copies[1].id)
        #expect(registry.activeTab(for: .terminal(terminal))?.id == second.id)
    }

    @Test func aDuplicatedTerminalSitsRightAfterTheOriginalAndTheOriginalIsUntouched() throws {
        var registry = TerminalRegistry()
        let ids = (0..<3).map { _ in UUID() }
        for id in ids { registry.openTab(owner: .terminal(id), spec: TerminalLaunchSpec(workingDirectory: "/tmp/\(id)")) }
        let before = registry.tabs(for: .terminal(ids[0]))
        let copyMade = registry.duplicateTerminal(ids[0])
        let copy = try #require(copyMade)
        #expect(registry.terminalOrder == [ids[0], copy, ids[1], ids[2]])
        #expect(registry.standaloneTerminals().map(\.id) == [ids[0], copy, ids[1], ids[2]])
        #expect(registry.tabs(for: .terminal(ids[0])) == before)
        // twice more: each lands right under the one it copies
        let againMade = registry.duplicateTerminal(ids[0])
        let again = try #require(againMade)
        #expect(registry.terminalOrder == [ids[0], again, copy, ids[1], ids[2]])
    }

    @Test func nothingIsDuplicatedForAnUnknownTerminalAnOwnerThatIsNotOneOrAnIdThatIsTaken() {
        var registry = TerminalRegistry()
        let terminal = UUID()
        registry.openTab(owner: .terminal(terminal), spec: TerminalLaunchSpec(workingDirectory: "/tmp"))
        registry.openTab(owner: .session(SessionKey(thisMac: "s1")), spec: TerminalLaunchSpec(workingDirectory: "/tmp"))
        let before = registry
        #expect(registry.duplicateTerminal(UUID()) == nil)
        #expect(registry.duplicateTerminal(terminal, as: terminal) == nil)
        #expect(registry == before)
    }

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

    @Test func theSectionsListTheCopyUnderTheOriginalInItsGroupAndNotAmongThePinned() throws {
        var registry = TerminalRegistry()
        var layout = TerminalSidebarLayout()
        let group = layout.createGroup(named: "G")
        let (a, b) = (UUID(), UUID())
        for id in [a, b] { registry.openTab(owner: .terminal(id), spec: TerminalLaunchSpec(workingDirectory: "/tmp/\(id)")) }
        layout.move(a, toGroup: group)
        layout.move(b, toGroup: group)
        layout.setPinned([a], true)
        let copyMade = registry.duplicateTerminal(a)
        let copy = try #require(copyMade)
        layout.duplicate(a, as: copy)
        let sections = terminalSidebarSections(terminals: registry.standaloneTerminals(), layout: layout)
        #expect(sections.map(\.part) == [.pinnedTerminals, .group])
        #expect(sections[0].terminals.map(\.id) == [a])
        #expect(sections[1].terminals.map(\.id) == [a, copy, b])
    }

    @Test func aSplitTreeRemapsItsLeavesAndKeepsItsShape() {
        let (a, b, c, x, y, z) = (UUID(), UUID(), UUID(), UUID(), UUID(), UUID())
        let tree = SplitNode.split(axis: .horizontal, ratio: 0.3, first: .leaf(a), second: .split(axis: .vertical, ratio: 0.7, first: .leaf(b), second: .leaf(c)))
        let mapped = tree.remapped([a: x, b: y, c: z])
        #expect(mapped == .split(axis: .horizontal, ratio: 0.3, first: .leaf(x), second: .split(axis: .vertical, ratio: 0.7, first: .leaf(y), second: .leaf(z))))
        #expect(tree.remapped([a: x]).leafPaneIds == [x, b, c])
    }
}
