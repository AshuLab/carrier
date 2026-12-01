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

    @Test func aGroupFoldsAndUnfolds() {
        var layout = TerminalSidebarLayout()
        let id = layout.createGroup(named: "A")
        layout.setCollapsed(id, true)
        #expect(layout.groups[0].collapsed)
        layout.setCollapsed(id, false)
        #expect(layout.groups[0].collapsed == false)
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

    @Test func ungroupingRemovesTheGroupAndKeepsItsTerminals() {
        var layout = TerminalSidebarLayout()
        let a = layout.createGroup(named: "A")
        let b = layout.createGroup(named: "B")
        let inA = UUID(), inB = UUID()
        layout.move(inA, toGroup: a)
        layout.move(inB, toGroup: b)
        layout.removeGroup(a)
        #expect(layout.groups.map(\.id) == [b])
        #expect(layout.groupId(of: inA) == nil)
        #expect(layout.groupId(of: inB) == b)
        #expect(layout.members(of: b, in: [inA, inB]) == [inB])
    }

    // MARK: reconciled(known:)

    @Test func reconcilingForgetsTerminalsAndGroupsThatAreGoneAndKeepsAnEmptyGroup() {
        var layout = TerminalSidebarLayout()
        let kept = layout.createGroup(named: "Kept")
        let emptied = layout.createGroup(named: "Emptied")
        let alive = UUID(), gone = UUID()
        layout.move(alive, toGroup: kept)
        layout.move(gone, toGroup: emptied)
        // an entry that names a group that does not exist
        layout.terminals.append(TerminalSidebarEntry(id: UUID(), groupId: UUID()))
        let known: Set<UUID> = [alive, layout.terminals.last!.id]
        let reconciled = layout.reconciled(known: known)
        #expect(reconciled.terminals.map(\.id) == [alive])
        #expect(reconciled.groups.map(\.name) == ["Kept", "Emptied"])
    }

    @Test func reconcilingDropsADuplicateGroupAndADuplicateEntry() {
        var layout = TerminalSidebarLayout()
        let id = layout.createGroup(named: "First")
        layout.groups.append(TerminalGroup(id: id, name: "Second", color: "red", collapsed: true))
        let terminal = UUID()
        layout.terminals = [TerminalSidebarEntry(id: terminal, groupId: id), TerminalSidebarEntry(id: terminal, groupId: id)]
        let reconciled = layout.reconciled(known: [terminal])
        #expect(reconciled.groups.map(\.name) == ["First"])
        #expect(reconciled.terminals.count == 1)
    }

    // MARK: sections

    @Test func theSectionsListTheLooseTerminalsThenEachGroupWithItsCount() {
        let terminals = summaries(5)
        var layout = TerminalSidebarLayout()
        let first = layout.createGroup(named: "First")
        let empty = layout.createGroup(named: "Empty")
        let last = layout.createGroup(named: "Last")
        layout.move(terminals[0].id, toGroup: last)
        layout.move(terminals[2].id, toGroup: first)
        layout.move(terminals[4].id, toGroup: last)
        let sections = terminalSidebarSections(terminals: terminals, layout: layout)
        #expect(sections.map { $0.group?.name } == [nil, "First", "Empty", "Last"])
        #expect(sections.map(\.count) == [2, 1, 0, 2])
        #expect(sections[2].group?.id == empty)
        #expect(sections.displayedTerminals.map(\.id) == [1, 3, 2, 0, 4].map { terminals[$0].id })
        #expect(sections.displayedTerminals.first?.id == terminals[1].id)
    }

    @Test func aFoldedGroupKeepsItsTerminalsInTheOrder() {
        let terminals = summaries(2)
        var layout = TerminalSidebarLayout()
        let group = layout.createGroup(named: "G")
        layout.move(terminals[0].id, toGroup: group)
        layout.setCollapsed(group, true)
        let sections = terminalSidebarSections(terminals: terminals, layout: layout)
        #expect(sections.displayedTerminals.map(\.id) == [terminals[1].id, terminals[0].id])
    }

    @Test func aSearchLeavesOutTheGroupsWithNothingToShow() {
        let terminals = summaries(2)
        var layout = TerminalSidebarLayout()
        layout.createGroup(named: "Empty")
        let group = layout.createGroup(named: "Full")
        layout.move(terminals[0].id, toGroup: group)
        let searched = terminalSidebarSections(terminals: Array(terminals.prefix(1)), layout: layout, searching: true)
        #expect(searched.map { $0.group?.name } == ["Full"])
    }

    @Test func aTerminalWhoseGroupIsGoneIsListedAsLoose() {
        let terminals = summaries(1)
        var layout = TerminalSidebarLayout()
        layout.terminals = [TerminalSidebarEntry(id: terminals[0].id, groupId: UUID())]
        let sections = terminalSidebarSections(terminals: terminals, layout: layout)
        #expect(sections.map { $0.group?.id } == [nil])
        #expect(sections[0].terminals.map(\.id) == [terminals[0].id])
    }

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

    @Test func aTerminalMenuOffersTheOtherGroupsNewGroupAndRemoveFromGroupOnlyInOne() throws {
        var layout = TerminalSidebarLayout()
        let a = layout.createGroup(named: "A")
        let b = layout.createGroup(named: "B")
        let terminal = UUID()
        let loose = terminalMenu(terminal: terminal, layout: layout, bundle: english.bundle, locale: english.locale)
        #expect(loose.map { $0.map(\.title) } == [["Open", "New Tab"], ["Change Icon…", "Move to Group"], ["Close"]])
        let move = try #require(loose[1].last)
        #expect(move.children.map(\.title) == ["A", "B", "New Group…"])
        #expect(move.children.map(\.action) == [.moveToGroup(a), .moveToGroup(b), .moveToNewGroup])
        #expect(loose[2][0].destructive)

        layout.move(terminal, toGroup: a)
        let grouped = terminalMenu(terminal: terminal, layout: layout, bundle: english.bundle, locale: english.locale)
        #expect(grouped[1].map(\.title) == ["Change Icon…", "Move to Group", "Remove from Group"])
        #expect(grouped[1][1].children.map(\.title) == ["B", "New Group…"])
        #expect(grouped[1][2].action == .removeFromGroup)
    }

    @Test func aGroupMenuSaysHowManyTerminalsItClosesAndWhyUngroupIsOffWhileItIsEmpty() {
        var layout = TerminalSidebarLayout()
        let id = layout.createGroup(named: "G")
        let group = layout.groups[0]
        let empty = terminalGroupMenu(group: group, count: 0, bundle: english.bundle, locale: english.locale)
        #expect(empty.map { $0.map(\.title) } == [["Rename Group", "Change Icon…", "Collapse"], ["Ungroup"], ["Delete Group"]])
        #expect(empty[1][0].disabledReason == "The group has no terminals to keep")
        #expect(empty[0][0].disabledReason == nil)
        #expect(empty[0][1].action == .changeIcon)
        layout.setCollapsed(id, true)
        let three = terminalGroupMenu(group: layout.groups[0], count: 3, bundle: english.bundle, locale: english.locale)
        #expect(three.map { $0.map(\.title) } == [["Rename Group", "Change Icon…", "Expand"], ["Ungroup"], ["Close Group and 3 Terminals"]])
        #expect(three[1][0].disabledReason == nil)
        #expect(three[2][0].action == .closeGroup && three[2][0].destructive)
        #expect(terminalGroupMenu(group: group, count: 1, bundle: english.bundle, locale: english.locale)[2][0].title == "Close Group and 1 Terminal")
    }

    @Test func closeGroupAsksOnceNamingTheTerminalsAndIsNotWordedForSessions() {
        let one = terminalGroupCloseQuestion(name: "Servers", count: 1, bundle: english.bundle, locale: english.locale)
        let many = terminalGroupCloseQuestion(name: "Servers", count: 4, bundle: english.bundle, locale: english.locale)
        #expect(one.title == "Close “Servers” and its 1 terminal?")
        #expect(many.title == "Close “Servers” and its 4 terminals?")
        #expect(many.confirm == "Close group")
        #expect((many.title + many.message + many.confirm).localizedCaseInsensitiveContains("session") == false)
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
