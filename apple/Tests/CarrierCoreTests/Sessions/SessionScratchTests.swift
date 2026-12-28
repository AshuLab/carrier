import Foundation
import Testing
@testable import CarrierCore

private let es = (bundle: spanish.bundle, locale: spanish.locale)
private let plain = #"{"id": "s", "agent": "claude", "harness": "claude", "folder": "/w", "state": "idle", "createdAt": 1, "lastActiveAt": 1, "archived": false, "live": true"#

@Test func aListRowSaysWhetherItIsAScratchSessionAndAnOlderHostsRowReadsAsNotOne() throws {
    let scratch = try JSONDecoder().decode(SessionRecord.self, from: Data((plain + #", "scratch": true}"#).utf8))
    #expect(scratch.scratch)
    #expect(try JSONDecoder().decode(SessionRecord.self, from: Data((plain + #", "scratch": false}"#).utf8)).scratch == false)
    // a host that does not know scratch sessions leaves the flag out
    #expect(try JSONDecoder().decode(SessionRecord.self, from: Data((plain + "}").utf8)).scratch == false)
}

@Test func aScratchRowKeepsAPlainFolderWorkspaceSoNothingThatReadsAFolderChanges() throws {
    let row = try JSONDecoder().decode(SessionRecord.self, from: Data((plain + #", "workspace": {"kind": "folder"}, "scratch": true}"#).utf8))
    #expect(row.scratch && row.workspace == nil && row.folder == "/w")
}

@Test func theListFixtureHasOneScratchRowAndNoOtherRowSaysItIsOne() throws {
    struct List: Decodable { let sessions: [SessionRecord] }
    let list = try JSONDecoder().decode(List.self, from: Data(contentsOf: testPaths().fixtures.appendingPathComponent("chat-list.json")))
    #expect(list.sessions.filter(\.scratch).map(\.title) == ["Review the patch Ana sent"])
}

// The list's rules for a scratch row (story 9 of docs/specs/scratch-sessions.md): `sessionGroups` over rows the way `sessionRows` makes them.

private let listNow = Date(timeIntervalSince1970: 1_800_000_000)
private let utc: Calendar = { var calendar = Calendar(identifier: .gregorian); calendar.timeZone = TimeZone(identifier: "UTC")!; return calendar }()

private func listed(_ id: String, folder: String, scratch: Bool = false, minutesAgo: Int = 0, state: String = "idle") throws -> SessionRecord {
    let json = """
        {"id":"\(id)","agent":"claude","harness":"claude","folder":"\(folder)","title":"t\(id)","state":"\(state)","createdAt":1,
         "lastActiveAt":\(1_800_000_000_000 - minutesAgo * 60_000),"archived":false,"live":true\(scratch ? ",\"scratch\":true" : "")}
        """
    return try JSONDecoder().decode(SessionRecord.self, from: Data(json.utf8))
}

private func mixed() throws -> [SessionRow] {
    sessionRows([
        try listed("api", folder: "/w/api", minutesAgo: 5),
        // a project that happens to be called Scratch
        try listed("named", folder: "/w/Scratch", minutesAgo: 4),
        try listed("old", folder: "/w/scratch/a3000000-0000-4000-8000-000000000001", scratch: true, minutesAgo: 30),
        try listed("new", folder: "/w/scratch/a3000000-0000-4000-8000-000000000002", scratch: true, minutesAgo: 2),
        try listed("zed", folder: "/w/zed", minutesAgo: 1),
    ], bundle: english.bundle, locale: english.locale)
}

@Test func byWorkspaceScratchIsAGroupOfItsOwnFirstAfterPinnedAndAProjectCalledScratchIsAnother() throws {
    let rows = try mixed()
    let pinned = rows.map { row in
        var row = row
        row.pinned = row.id == "zed"
        return row
    }
    let groups = sessionGroups(pinned, bundle: english.bundle, locale: english.locale)
    #expect(groups.map(\.title) == ["Pinned", "Scratch", "api", "Scratch"])
    #expect(groups.map(\.scratch) == [false, true, false, false])
    // the flag decides, not the title: the scratch rows are in the first, the project's session in the last, and each group is newest first
    #expect(groups[1].rows.map(\.id) == ["new", "old"] && groups[3].rows.map(\.id) == ["named"])
    // with nothing pinned the Scratch group leads; the projects follow by name, and none is named by the scratch folder's uuid
    #expect(sessionGroups(rows, bundle: english.bundle, locale: english.locale).map(\.title) == ["Scratch", "api", "Scratch", "zed"])
    #expect(sessionGroups(rows, bundle: es.bundle, locale: es.locale).first?.title == "Borrador")
}

@Test func byAgeAndByStateThereAreNoProjectGroupsSoScratchRowsMixWithTheRestAndSayScratchWhereOthersSayTheirProject() throws {
    let rows = try mixed()
    for sort in [SessionSort.age, .status] {
        let groups = sessionGroups(rows, by: sort, now: listNow, calendar: utc, bundle: english.bundle, locale: english.locale)
        #expect(groups.allSatisfy { $0.scratch == false })
        #expect(groups.count == 1 && groups[0].rows.map(\.id) == ["zed", "new", "named", "api", "old"])
    }
    // the flag marks the scratch rows (a project is called Scratch too), and each says "Scratch" where the others say their project
    #expect(rows.map(\.scratch) == [false, false, true, true, false])
    #expect(rows.filter(\.scratch).allSatisfy { $0.workspace == "Scratch" } && rows.filter { $0.scratch == false }.map(\.workspace) == ["api", "Scratch", "zed"])
    // the second line of such a row reads the same
    let content = SessionRowContent(rows[3], showsWorkspace: true, parts: SessionRowParts(), now: listNow)
    #expect(content.workspace == "Scratch")
}

@Test func aScratchRowNamesTheScratchFolderAsItsPlaceAndItsPageHeaderSaysScratch() throws {
    let rows = try mixed()
    #expect(SessionRowContent(rows[3], showsWorkspace: false, parts: SessionRowParts(), now: listNow).place == .scratchFolder)
    #expect(SessionRowContent(rows[0], showsWorkspace: false, parts: SessionRowParts(), now: listNow).place == .baseFolder)
    #expect(Copy.sessionScratchFolder(bundle: english.bundle, locale: english.locale) == "Scratch folder")
    #expect(rows[3].workspace == "Scratch" && conversationWorktree(rows[3]) == nil)
    // no place when the person switched the branch part off
    #expect(SessionRowContent(rows[3], showsWorkspace: false, parts: SessionRowParts(branch: false), now: listNow).place == nil)
}

@Test func aScratchRowNeverTakesTheNameOfAProjectAtItsFolderNorLetsItsFolderRenameAProjectsGroup() throws {
    let records = [
        try listed("old", folder: "/w/scratch/a3000000-0000-4000-8000-000000000001", scratch: true),
        // a project's folder named like the scratch folder: without the flag the two would clash and each get its parent folder added
        try listed("clash", folder: "/p/a3000000-0000-4000-8000-000000000001"),
        try listed("api", folder: "/w/api"),
    ]
    let rows = sessionRows(records, bundle: english.bundle, locale: english.locale)
    #expect(rows.filter { $0.scratch == false }.map(\.workspace) == ["a3000000-0000-4000-8000-000000000001", "api"])
    // a project registered at the very folder of a scratch session (the host never does it) does not give the row its name
    let registered = ProjectRow(path: "/w/scratch/a3000000-0000-4000-8000-000000000001", name: "Registered", repo: nil)
    let named = retitled(rows, projects: { _ in [registered] })
    #expect(named.filter(\.scratch).map(\.workspace) == ["Scratch"])
    #expect(named.filter { $0.scratch == false }.map(\.workspace) == rows.filter { $0.scratch == false }.map(\.workspace))
}

// Filter by workspace and a group's identity go by the flag, as the group does: a project called Scratch is not the Scratch group.

@Test func filteringByScratchKeepsOnlyScratchRowsAndFilteringByAProjectCalledScratchKeepsOnlyThatProject() throws {
    let rows = try mixed()
    let ids = { (filter: SessionFilter) in rows.filter(filter.matches).map(\.id) }
    var scratch = SessionFilter()
    scratch.tick(workspaceOf: rows[2])
    #expect(scratch.scratch && scratch.workspaces.isEmpty && scratch.count == 1)
    #expect(ids(scratch) == ["old", "new"])
    var project = SessionFilter()
    project.tick(workspaceOf: rows[1])
    #expect(project.scratch == false && project.workspaces == ["Scratch"])
    #expect(ids(project) == ["named"])
    // both ticked: one chip each, told apart, and each removes only its own
    scratch.tick(workspaceOf: rows[1])
    #expect(ids(scratch) == ["named", "old", "new"] && scratch.count == 2)
    #expect(scratch.chips().map { $0.title(bundle: english.bundle, locale: english.locale) } == ["Scratch", "Scratch"] && Set(scratch.chips()).count == 2)
    scratch.remove(.scratch)
    #expect(ids(scratch) == ["named"])
    scratch.remove(.workspace("Scratch"))
    #expect(scratch == SessionFilter())
    #expect(SessionFilter(scratch: true).chips().map { $0.title(bundle: es.bundle, locale: es.locale) } == ["Borrador"])
}

@Test func theRowMenuFiltersByTheScratchFlagAndNotByTheWordScratch() throws {
    let rows = try mixed()
    let filterItem = { (row: SessionRow) in sessionMenu(row, canFilter: true, bundle: english.bundle, locale: english.locale).flatMap { $0 }.first { $0.title.hasPrefix("Filter by") }?.action }
    #expect(filterItem(rows[2]) == .filterScratch)
    #expect(filterItem(rows[1]) == .filterWorkspace("Scratch"))
}

@Test func theScratchGroupAndAProjectCalledScratchHaveEachTheirOwnId() throws {
    let groups = sessionGroups(try mixed(), bundle: english.bundle, locale: english.locale)
    #expect(groups.map(\.title) == ["Scratch", "api", "Scratch", "zed"])
    #expect(Set(groups.map(\.id)).count == 4)
}

// A scratch row's folder is no project (0105): the menu never offers to start a session in it.

@Test func aScratchRowsMenuOffersNoNewSessionInItsFolderAndAProjectRowsDoes() throws {
    let rows = try mixed()
    let context = SessionMenuContext(startsSessions: true)
    let offered = { (row: SessionRow) in sessionMenu(row, context: context, bundle: english.bundle, locale: english.locale).flatMap { $0 }.compactMap(\.action).filter { if case .newSession = $0 { true } else { false } } }
    #expect(offered(rows[2]).isEmpty && offered(rows[3]).isEmpty)
    #expect(offered(rows[0]) == [.newSession(base: "/w/api", branch: nil)])
    // what a folder allows stays: Open in Terminal and Copy
    let titles = sessionMenu(rows[2], context: SessionMenuContext(startsSessions: true, projectKnown: false), bundle: english.bundle, locale: english.locale).flatMap { $0 }.map(\.title)
    #expect(titles.contains("Open in Terminal") && titles.contains("Copy"))
}
