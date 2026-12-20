import Foundation
import Testing

@testable import CarrierCore

// The iPhone's Projects tab: the one filter button (sort, show, servers), what the line under the title says, the page's values and the disk group's parts.

private func row(_ name: String, last: Double? = nil, pinned: Bool = false, repo: String? = nil) -> ProjectRow {
    var made = ProjectRow(path: "/p/\(name)", name: name, repo: repo, pinned: pinned)
    made.lastActive = last.map { Date(timeIntervalSince1970: $0) }
    return made
}

private func sections() -> [PickerSection] {
    let hosts = [
        PickerHost(id: "a", name: "Studio", answers: true, rows: [row("carrier", last: 300), row("encaja", last: 200), row("skills", last: 100), row("alpha")]),
        PickerHost(id: "b", name: "Box", answers: true, rows: [row("docs", last: 400), row("billing")]),
        PickerHost(id: "c", name: "Lab", answers: false),
    ]
    return pickerSections(hosts, bundle: english.bundle, locale: english.locale)
}

private let counts = ["a/p/carrier": 4, "a/p/encaja": 0, "a/p/skills": 1, "a/p/alpha": 1, "b/p/docs": 0, "b/p/billing": 2]

private func names(_ sections: [PickerSection]) -> [[String]] { sections.map { $0.projects.map(\.row.name) } }

@Test func theListIsRecentByDefaultAsThePickerOrdersIt() {
    // the picker orders by the latest session in the folder, the ones no session worked in last
    #expect(names(phoneProjectSections(sections(), counts: counts, filter: PhoneProjectFilter(), searching: false)) == [["carrier", "encaja", "skills", "alpha"], ["docs", "billing"], []])
}

@Test func theListSortsByNameOrByMostSessionsInsideEachServerAndThePinnedStayOnTop() {
    var filter = PhoneProjectFilter(sort: .name)
    #expect(names(phoneProjectSections(sections(), counts: counts, filter: filter, searching: false)).prefix(2) == [["alpha", "carrier", "encaja", "skills"], ["billing", "docs"]])
    filter.sort = .sessions
    // 4, then the two with one in the order they had, then none
    #expect(names(phoneProjectSections(sections(), counts: counts, filter: filter, searching: false)).prefix(2) == [["carrier", "skills", "alpha", "encaja"], ["billing", "docs"]])
    let pinned = pickerSections([PickerHost(id: "a", name: "Studio", answers: true, rows: [row("zed", pinned: true), row("alpha")])], bundle: english.bundle, locale: english.locale)
    #expect(names(phoneProjectSections(pinned, counts: [:], filter: PhoneProjectFilter(sort: .name), searching: false)) == [["zed", "alpha"]])
}

@Test func showKeepsTheProjectsWithOrWithoutSessionsAndLeavesOutTheGroupsThatEmpty() {
    let with = phoneProjectSections(sections(), counts: counts, filter: PhoneProjectFilter(show: .withSessions), searching: false)
    #expect(names(with) == [["carrier", "skills", "alpha"], ["billing"]])
    let without = phoneProjectSections(sections(), counts: counts, filter: PhoneProjectFilter(show: .withoutSessions), searching: false)
    #expect(names(without) == [["encaja"], ["docs"]])
    // a server that does not answer is listed only while nothing narrows the list
    #expect(phoneProjectSections(sections(), counts: counts, filter: PhoneProjectFilter(), searching: false).map(\.id) == ["a", "b", "c"])
    #expect(with.map(\.id) == ["a", "b"])
    #expect(phoneProjectSections(sections(), counts: counts, filter: PhoneProjectFilter(), searching: true).map(\.id) == ["a", "b"])
}

@Test func ticksOfServersKeepOnlyThoseAndCountAsFiltersWithShow() {
    let filter = PhoneProjectFilter(show: .withSessions, hosts: ["b"])
    #expect(phoneProjectSections(sections(), counts: counts, filter: filter, searching: false).map(\.id) == ["b"])
    #expect(filter.count == 2 && PhoneProjectFilter(sort: .name).count == 0)
    // the server ticked that does not answer stays, with its state
    #expect(phoneProjectSections(sections(), counts: counts, filter: PhoneProjectFilter(hosts: ["c"]), searching: false).map(\.id) == ["c"])
}

@Test func theLineUnderTheTitleSaysWhatTheFilterKeeps() {
    let hosts = [(id: "a", name: "Studio"), (id: "b", name: "Box")]
    func line(_ filter: PhoneProjectFilter) -> String? { filter.summary(hosts: hosts, bundle: english.bundle, locale: english.locale) }
    #expect(line(PhoneProjectFilter(sort: .name)) == nil)
    #expect(line(PhoneProjectFilter(show: .withSessions)) == "With sessions")
    #expect(line(PhoneProjectFilter(show: .withoutSessions, hosts: ["b"])) == "Without sessions · Box only")
    #expect(line(PhoneProjectFilter(hosts: ["a", "b"])) == "Studio, Box only")
}

@Test func theNewSessionsGroupSaysEachSettingAsAValue() {
    func values(_ defaults: ProjectDefaults, hidden: Bool = false) -> ProjectNewSessionValues {
        ProjectNewSessionValues(ProjectRow(path: "/p/x", name: "x", repo: nil, hidden: hidden, defaults: defaults), bundle: english.bundle, locale: english.locale)
    }
    let plain = values(ProjectDefaults())
    #expect((plain.offered, plain.startsWith, plain.workIn, plain.baseBranch) == ("On", "Same as everywhere", "Default", "Default branch"))
    let own = values(ProjectDefaults(agent: "claude", model: "opus", effort: "high", workIn: .newWorktree, baseBranch: "develop"), hidden: true)
    #expect((own.offered, own.startsWith, own.workIn, own.baseBranch) == ("Off", "claude · opus · high", "New worktree", "develop"))
}

@Test func aCategoryOfTheDiskGroupSaysWhatItHoldsAndEachCountThatIsMoreThanNone() {
    func words(_ trees: Int, _ branches: Int, _ safe: Int = 0, _ unsaved: Int = 0, _ removing: Int = 0) -> String {
        refCategoryWords(worktrees: trees, branches: branches, safe: safe, unsaved: unsaved, removing: removing, bundle: english.bundle, locale: english.locale)
    }
    #expect(words(0, 0) == "Nothing")
    #expect(words(10, 3, 3, 3) == "10 worktrees · 3 branches · 3 safe to remove · 3 unsaved work")
    #expect(words(1, 0, 0, 0, 2) == "1 worktree · Removing 2…")
}

@MainActor @Test func theDiskPartsAreTheMainCloneAndEachCategoryWithTheirSizesAndWords() async throws {
    let server = try FixtureServer(fixtures: testPaths().fixtures.path)
    defer { server.stop() }
    let folder = server.home + "/projects/carrier"
    let host = SessionsClient(socketPath: { server.sessionsSocketPath })
    let figure = try await host.listProjectDisk([folder], refresh: .stale).projects.first
    let refs = ProjectRefsModel(folder: folder, host: host, figure: { figure }, measure: {}, bundle: english.bundle, locale: english.locale, pause: { _ in })
    #expect(refs.diskParts(bundle: english.bundle, locale: english.locale).isEmpty)
    await refs.load(nil)
    let parts = refs.diskParts(bundle: english.bundle, locale: english.locale)
    #expect(parts.map(\.id) == ["main", "sessions", "epics", "other"])
    #expect(parts[0].words == nil && parts[0].bytes == 1_830_000_000 && parts[1].bytes > 0)
    #expect(parts[1].words?.hasPrefix("4 worktrees") == true && parts.allSatisfy { $0.words != "" })
    #expect(diskShares(parts.map { ($0.id, $0.bytes) }).count == 4)
}

@Test func aProjectsSessionsAreGroupedByStateWithTheSnoozedOnesLast() {
    func made(_ id: String, _ state: SessionState, snoozed: Bool = false) -> SessionRow {
        SessionRow(id: id, host: "a", title: id, workspace: "carrier", agent: "claude", state: state, updatedAt: Date(timeIntervalSince1970: 1000), snoozedUntil: snoozed ? Date(timeIntervalSince1970: 9000) : nil, base: "/p/carrier")
    }
    let groups = projectSessionGroups([made("1", .idle), made("2", .waiting), made("3", .idle, snoozed: true)], now: Date(timeIntervalSince1970: 2000), bundle: english.bundle, locale: english.locale)
    #expect(groups.map(\.title) == ["Needs you", "Idle", "Snoozed"] && groups.map { $0.rows.map(\.id) } == [["2"], ["1"], ["3"]])
    #expect(projectSessionGroups([], bundle: english.bundle, locale: english.locale).isEmpty)
}
