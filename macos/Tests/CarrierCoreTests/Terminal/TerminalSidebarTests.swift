import Foundation
import Testing

@testable import CarrierCore

// The terminal list's own state: the layout operations, `reconciled(known:)`, the sections every list reads, the menus and `terminal-sidebar.json`.

private func summaries(_ count: Int) -> [StandaloneTerminalSummary] {
    var registry = TerminalRegistry()
    for index in 0..<count {
        _ = registry.openTab(owner: .terminal(UUID()), spec: TerminalLaunchSpec(workingDirectory: "/tmp/t\(index)", title: "t\(index)"))
    }
    return registry.standaloneTerminals()
}

private func tempFile() -> (url: URL, cleanup: () -> Void) {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent("carrier-terminal-sidebar-\(UUID().uuidString)", isDirectory: true)
    return (folder.appendingPathComponent("app/state/\(TerminalSidebarLayout.fileName)"), { try? FileManager.default.removeItem(at: folder) })
}

struct TerminalSidebarTests {
    // MARK: layout operations

    @Test func aGroupIsCreatedAtTheEndWithItsNameCleanedAndTheNextColour() {
        var layout = TerminalSidebarLayout()
        let first = layout.createGroup(named: "  Carrier \n")
        let second = layout.createGroup(named: "Servers")
        let unnamed = layout.createGroup(named: "   ")
        #expect(layout.groups.map(\.id) == [first, second, unnamed])
        #expect(layout.groups.map(\.name) == ["Carrier", "Servers", Copy.terminalGroupNewName()])
        #expect(layout.groups.map(\.color) == ["red", "orange", "yellow"])
        #expect(layout.groups.allSatisfy { $0.collapsed == false })
        // the colours cycle through the eight
        for _ in 0..<5 { layout.createGroup() }
        let ninth = layout.createGroup()
        #expect(layout.groups[8].id == ninth)
        #expect(layout.groups[8].color == "red")
    }

    @Test func aGroupIsRenamedWithTrimmingAndACapAndAnEmptyNameChangesNothing() {
        var layout = TerminalSidebarLayout()
        let id = layout.createGroup(named: "Old")
        layout.renameGroup(id, to: "  New name  ")
        #expect(layout.groups[0].name == "New name")
        layout.renameGroup(id, to: "   ")
        #expect(layout.groups[0].name == "New name")
        layout.renameGroup(id, to: String(repeating: "x", count: 500))
        #expect(layout.groups[0].name.count == TerminalSidebarLayout.nameLimit)
        layout.renameGroup(id, to: "two\nlines")
        #expect(layout.groups[0].name == "twolines")
        layout.renameGroup(UUID(), to: "nobody")
        #expect(layout.groups.map(\.name) == ["twolines"])
    }

    @Test func aTerminalMovesIntoAGroupAndOutAndOnlyIntoAGroupThatExists() {
        var layout = TerminalSidebarLayout()
        let a = layout.createGroup(named: "A")
        let b = layout.createGroup(named: "B")
        let terminal = UUID()
        layout.move(terminal, toGroup: a)
        #expect(layout.groupId(of: terminal) == a)
        layout.move(terminal, toGroup: b)
        #expect(layout.groupId(of: terminal) == b)
        #expect(layout.terminals.count == 1)
        layout.move(terminal, toGroup: UUID())
        #expect(layout.groupId(of: terminal) == b)
        layout.move(terminal, toGroup: nil)
        #expect(layout.groupId(of: terminal) == nil)
        #expect(layout.terminals.isEmpty)
    }

    // MARK: drag, rename and pin

    @Test func aTerminalMovesToAnIndexOfAGroupAndSeveralKeepTheirOrder() {
        var layout = TerminalSidebarLayout()
        let group = layout.createGroup(named: "G")
        let ids = (0..<5).map { _ in UUID() }
        layout.move(ids[0], toGroup: group)
        layout.move(ids[1], toGroup: group)
        layout.move(ids[2], toGroup: group, at: 0)
        #expect(layout.members(of: group, in: ids) == [ids[2], ids[0], ids[1]])
        // an index past the end is the end, and moving within the group counts without the terminal itself
        layout.move(ids[2], toGroup: group, at: 99)
        #expect(layout.members(of: group, in: ids) == [ids[0], ids[1], ids[2]])
        layout.move(ids[2], toGroup: group, at: 1)
        #expect(layout.members(of: group, in: ids) == [ids[0], ids[2], ids[1]])
        // two together, one after the other
        for (offset, id) in [ids[3], ids[4]].enumerated() { layout.move(id, toGroup: group, at: 1 + offset) }
        #expect(layout.members(of: group, in: ids) == [ids[0], ids[3], ids[4], ids[2], ids[1]])
        // a terminal that is not known is left out of the members
        #expect(layout.members(of: group, in: [ids[0]]) == [ids[0]])
    }

    @Test func groupsReorderBeforeAnotherOrLast() {
        var layout = TerminalSidebarLayout()
        let (a, b, c) = (layout.createGroup(named: "A"), layout.createGroup(named: "B"), layout.createGroup(named: "C"))
        layout.moveGroup(c, before: a)
        #expect(layout.groups.map(\.id) == [c, a, b])
        layout.moveGroup(c, before: nil)
        #expect(layout.groups.map(\.id) == [a, b, c])
        layout.moveGroup(a, before: c)
        #expect(layout.groups.map(\.id) == [b, a, c])
        layout.moveGroup(a, before: a)
        layout.moveGroup(UUID(), before: a)
        layout.moveGroup(b, before: UUID())
        #expect(layout.groups.map(\.id) == [a, c, b])
    }

    @Test func pinAndUnpinWorkOnASelectionAndOnAGroup() {
        var layout = TerminalSidebarLayout()
        let (a, b) = (UUID(), UUID())
        layout.setPinned([a, b], true)
        #expect(layout.isPinned(a) && layout.isPinned(b))
        layout.setPinned([a], false)
        #expect(layout.isPinned(a) == false && layout.isPinned(b))
        #expect(layout.terminals.map(\.id) == [b])
        let group = layout.createGroup(named: "G")
        layout.setGroupPinned(group, true)
        #expect(layout.groups[0].pinned)
        layout.setGroupPinned(UUID(), true)
        layout.setGroupPinned(group, false)
        #expect(layout.groups[0].pinned == false)
    }

    @Test func aPinnedTerminalInAGroupIsTwoRowsWithDistinctIdsAndAPinnedGroupIsListedOnce() throws {
        let terminals = summaries(5)
        var layout = TerminalSidebarLayout()
        let servers = layout.createGroup(named: "Servers")
        let carrier = layout.createGroup(named: "Carrier")
        layout.move(terminals[0].id, toGroup: carrier)
        layout.move(terminals[1].id, toGroup: servers)
        layout.move(terminals[2].id, toGroup: servers)
        layout.setPinned([terminals[0].id, terminals[4].id], true)
        layout.setGroupPinned(servers, true)
        let sections = terminalSidebarSections(terminals: terminals, layout: layout)
        // Pinned: the pinned terminals, then the pinned group; the rest: the loose terminals, then the other groups
        #expect(sections.map(\.part) == [.pinnedTerminals, .pinnedGroup, .loose, .group])
        #expect(sections.map(\.label) == [.pinned, nil, .terminals, nil])
        #expect(sections[0].terminals.map(\.id) == [terminals[0].id, terminals[4].id])
        #expect(sections[1].group?.name == "Servers" && sections[1].terminals.map(\.id) == [terminals[1].id, terminals[2].id])
        #expect(sections[2].terminals.map(\.id) == [terminals[3].id])
        #expect(sections[3].group?.name == "Carrier" && sections[3].terminals.map(\.id) == [terminals[0].id])
        // the pinned terminal that is in a group has two rows, told apart by where they are drawn
        let rows = sections.flatMap(\.rows).filter { $0.id.terminal == terminals[0].id }
        #expect(rows.map(\.id) == [TerminalRowID(terminal: terminals[0].id, place: .pinned), TerminalRowID(terminal: terminals[0].id, place: .body)])
        #expect(Set(sections.flatMap(\.rows).map(\.id)).count == sections.flatMap(\.rows).count)
        // a pinned group is in one place only
        #expect(sections.filter { $0.group?.id == servers }.count == 1)
        // every list that walks the terminals sees each once, pinned ones first
        #expect(sections.displayedTerminals.map(\.id) == [0, 4, 1, 2, 3].map { terminals[$0].id })
        #expect(sections.shownTerminals(searching: false) == [0, 4, 1, 2, 3].map { terminals[$0].id })
        #expect(Set(sections.map(\.id)).count == sections.count)
    }

    @Test func withNothingPinnedNeitherLabelShowsAndAFoldedGroupDrawsNoRows() {
        let terminals = summaries(2)
        var layout = TerminalSidebarLayout()
        let group = layout.createGroup(named: "G")
        layout.move(terminals[0].id, toGroup: group)
        layout.setCollapsed(group, true)
        let sections = terminalSidebarSections(terminals: terminals, layout: layout)
        #expect(sections.map(\.label) == [nil, nil])
        #expect(sections.shownTerminals(searching: false) == [terminals[1].id])
        #expect(sections.shownTerminals(searching: true).count == 2)
        // only pinned things: the label of the rest is not drawn over nothing
        var onlyPinned = TerminalSidebarLayout()
        onlyPinned.setPinned([terminals[0].id, terminals[1].id], true)
        let pinned = terminalSidebarSections(terminals: terminals, layout: onlyPinned)
        #expect(pinned.map(\.label) == [.pinned])
    }

    @Test func aNamedTerminalIsKeptAndANameOrPinOnAMissingGroupSurvivesReconciling() {
        var layout = TerminalSidebarLayout()
        let (named, gone, unnamed) = (UUID(), UUID(), UUID())
        layout.terminals = [
            TerminalSidebarEntry(id: named, groupId: UUID(), name: "  logs  ", pinned: false),
            TerminalSidebarEntry(id: gone, name: "forgotten", pinned: true),
            TerminalSidebarEntry(id: unnamed, groupId: UUID(), name: nil, pinned: false),
        ]
        let reconciled = layout.reconciled(known: [named, unnamed])
        #expect(reconciled.terminals == [TerminalSidebarEntry(id: named, groupId: nil, name: "logs", pinned: false)])
    }

    @Test func aFileWrittenBeforePinsAndNamesStillReads() throws {
        let (url, cleanup) = tempFile()
        defer { cleanup() }
        let (terminal, group) = (UUID(), UUID())
        let json = """
        {"schemaVersion":1,
         "groups":[{"id":"\(group)","name":"Old","color":"blue","collapsed":true}],
         "terminals":[{"id":"\(terminal)","groupId":"\(group)"}]}
        """
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(json.utf8).write(to: url)
        let file = StateFile<TerminalSidebarLayout>(fileURL: url, label: "terminal sidebar", log: { _ in })
        guard case .loaded(var layout) = file.loadResult() else { Issue.record("the file should load"); return }
        #expect(layout.groups[0].pinned == false && layout.isPinned(terminal) == false && layout.name(of: terminal) == nil)
        layout.setPinned([terminal], true)
        layout.renameTerminal(terminal, to: "api")
        layout.setGroupPinned(group, true)
        #expect(file.save(layout))
        #expect(file.loadResult() == .loaded(layout))
    }

    // MARK: reconciled(known:)

    // MARK: sections

    @Test func closingATerminalSelectsTheNextOneInTheListOrderElseThePreviousOne() {
        let order = (0..<4).map { _ in UUID() }
        #expect(terminalAfterClosing(order[1], in: order, remaining: Set(order).subtracting([order[1]])) == order[2])
        #expect(terminalAfterClosing(order[3], in: order, remaining: Set(order).subtracting([order[3]])) == order[2])
        // the next one is gone too (a group closed whole)
        #expect(terminalAfterClosing(order[1], in: order, remaining: [order[0]]) == order[0])
        #expect(terminalAfterClosing(order[0], in: order, remaining: []) == nil)
        // a terminal that was not in the list falls to the first that remains
        #expect(terminalAfterClosing(UUID(), in: order, remaining: [order[2]]) == order[2])
    }

    // MARK: menus

    @Test func aMenuSaysUnpinForAPinnedTerminalAndOffersASelectionOnlyWhatActsOnAll() {
        var layout = TerminalSidebarLayout()
        let group = layout.createGroup(named: "A")
        let (a, b) = (UUID(), UUID())
        layout.setPinned([a], true)
        let single = terminalMenu(terminal: a, layout: layout, bundle: english.bundle, locale: english.locale)
        #expect(single[1].map(\.title) == ["Rename", "Unpin"])
        #expect(single[1][1].action == .unpin)
        // one of two is pinned, so the selection is pinned together; both pinned, it is unpinned together
        let selection = terminalMenu(terminal: a, layout: layout, selection: [a, b], bundle: english.bundle, locale: english.locale)
        #expect(selection.map { $0.map(\.title) } == [["Pin"], ["Move to Group"]])
        layout.move(b, toGroup: group)
        layout.setPinned([b], true)
        let both = terminalMenu(terminal: a, layout: layout, selection: [a, b], bundle: english.bundle, locale: english.locale)
        #expect(both.map { $0.map(\.title) } == [["Unpin"], ["Move to Group", "Remove from Group"]])
        // the menu of a group
        layout.setGroupPinned(group, true)
        let header = terminalGroupMenu(group: layout.groups[0], count: 1, bundle: english.bundle, locale: english.locale)
        #expect(header[0].map(\.title) == ["Rename Group", "Change Icon & Color…", "Unpin", "Collapse"])
        #expect(header[0][2].action == .unpin)
    }

    // MARK: terminal-sidebar.json

    @Test func theFileRoundTripsWith0600AndItsOwnSchemaVersion() throws {
        let (url, cleanup) = tempFile()
        defer { cleanup() }
        let file = StateFile<TerminalSidebarLayout>(fileURL: url, label: "terminal sidebar", log: { _ in })
        var layout = TerminalSidebarLayout()
        let group = layout.createGroup(named: "Carrier")
        layout.setCollapsed(group, true)
        layout.move(UUID(), toGroup: group)
        #expect(file.save(layout))
        #expect(file.loadResult() == .loaded(layout))
        let permissions = try FileManager.default.attributesOfItem(atPath: url.path)[.posixPermissions] as? NSNumber
        #expect(permissions?.intValue == 0o600)
        let text = try String(contentsOf: url, encoding: .utf8)
        #expect(text.contains("\"schemaVersion\" : 1"))
        // terminals.json is a file of its own and stays at schema 1
        #expect(PersistedTerminalWorkspace.currentSchemaVersion == 1)
        #expect(url.lastPathComponent == "terminal-sidebar.json")
    }

    @Test func aCorruptFileIsMovedAsideAndANewerOneIsLeftIntact() throws {
        let (url, cleanup) = tempFile()
        defer { cleanup() }
        let file = StateFile<TerminalSidebarLayout>(fileURL: url, label: "terminal sidebar", log: { _ in })
        #expect(file.loadResult() == .missing)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)

        let corrupt = Data("{corrupt".utf8)
        try corrupt.write(to: url)
        #expect(file.loadResult() == .rejected(.corrupt(backedUp: true)))
        #expect(FileManager.default.fileExists(atPath: url.path) == false)
        let names = try FileManager.default.contentsOfDirectory(atPath: url.deletingLastPathComponent().path)
        let backup = try #require(names.first { $0.hasPrefix("terminal-sidebar.json.bak.") })
        #expect(try Data(contentsOf: url.deletingLastPathComponent().appendingPathComponent(backup)) == corrupt)

        let newer = Data(#"{"schemaVersion":2,"groups":[{"futureField":true}]}"#.utf8)
        try newer.write(to: url)
        #expect(file.loadResult() == .rejected(.unsupportedSchema(2)))
        #expect(try Data(contentsOf: url) == newer)
    }

    @Test func aNilUrlDoesNoIO() {
        let file = StateFile<TerminalSidebarLayout>(fileURL: nil, label: "terminal sidebar")
        #expect(file.loadResult() == .missing)
        #expect(file.save(TerminalSidebarLayout()) == false)
    }

    @Test func aHandEditedFileWithAnUnknownColourAPathLikeNameAndAHugeNameIsSanitised() throws {
        let (url, cleanup) = tempFile()
        defer { cleanup() }
        let terminal = UUID(), group = UUID()
        let huge = String(repeating: "n", count: 10_000)
        let json = """
        {"schemaVersion":1,
         "groups":[
           {"id":"\(group)","name":"../../etc/passwd","color":"chartreuse","collapsed":false},
           {"id":"\(UUID())","name":"\(huge)","color":"blue","collapsed":true},
           {"id":"\(group)","name":"duplicate","color":"red","collapsed":false}],
         "terminals":[{"id":"\(terminal)","groupId":"\(group)"}]}
        """
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(json.utf8).write(to: url)
        let file = StateFile<TerminalSidebarLayout>(fileURL: url, label: "terminal sidebar", log: { _ in })
        guard case .loaded(let loaded) = file.loadResult() else { Issue.record("the file should load"); return }
        let layout = loaded.reconciled(known: [terminal])
        #expect(layout.groups.count == 2)
        // a name is text: a path-like one is kept as typed, never used as a path
        #expect(layout.groups[0].name == "../../etc/passwd")
        #expect(layout.groups[0].projectColor == ProjectColor.allCases[0])
        #expect(ProjectColor(rawValue: layout.groups[0].color) != nil)
        #expect(layout.groups[1].name.count == TerminalSidebarLayout.nameLimit)
        #expect(layout.groupId(of: terminal) == group)
    }
}

struct TerminalListBlocksTests {
    @Test func aGroupKeepsItsRowsWhenFoldedAndOnlyItsOpenFlagChanges() {
        var registry = TerminalRegistry()
        for index in 0..<4 {
            _ = registry.openTab(owner: .terminal(UUID()), spec: TerminalLaunchSpec(workingDirectory: "/tmp/t\(index)", title: "t\(index)"))
        }
        let terminals = registry.standaloneTerminals()
        var layout = TerminalSidebarLayout().reconciled(known: Set(terminals.map(\.id)))
        let group = layout.createGroup(named: "Servers")
        layout.move(terminals[0].id, toGroup: group)
        layout.move(terminals[1].id, toGroup: group)

        var blocks = terminalListBlocks(terminalSidebarSections(terminals: terminals, layout: layout), searching: false, expanded: [], expandedTabs: [])
        // the two loose terminals, then the group with its two rows
        #expect(blocks.map(\.lines.count) == [2, 2])
        #expect(blocks.map(\.open) == [true, true])
        #expect(Set(blocks.flatMap(\.lines).map(\.id)).count == 4)

        layout.setCollapsed(group, true)
        let folded = terminalSidebarSections(terminals: terminals, layout: layout)
        blocks = terminalListBlocks(folded, searching: false, expanded: [], expandedTabs: [])
        // folded: still two lines, so folding closes them instead of taking them out
        #expect(blocks.map(\.lines.count) == [2, 2])
        #expect(blocks.map(\.open) == [true, false])
        // a search opens it again
        #expect(terminalListBlocks(folded, searching: true, expanded: [], expandedTabs: []).map(\.open) == [true, true])
    }
}
