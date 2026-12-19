import Foundation
import Testing

@testable import CarrierCore

// The Sessions list with more than one host (docs/adr/server/0078): the sections by host, the global Pinned group, the pills, the shared filter, search by host name,
// a host that does not answer, and what the person keeps (fold, hidden, sort).

private let now = Date(timeIntervalSince1970: 1_800_000_000)
private let utc: Calendar = { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "UTC")!; return c }()
private let mac = ServerChoice.thisMacID

private let thisMac = HostLabel(id: mac, name: "This Mac", icon: .carrier, status: .connected, answeredAt: now)
private func studio(_ status: HostStatus = .connected, answeredAt: Date? = now) -> HostLabel { HostLabel(id: "studio", name: "Mac Studio", icon: .desktop, status: status, answeredAt: answeredAt) }
private let box = HostLabel(id: "box", name: "build-box", icon: .server, status: .connected, answeredAt: now)
private func three(_ status: HostStatus = .connected) -> [HostLabel] { [thisMac, studio(status), box] }

private func row(
    _ id: String, host: String = mac, workspace: String = "carrier", agent: String = "Claude", state: SessionState = .idle, minutesAgo: Int = 0, stale: Bool = false, archived: Bool = false,
    snoozed: Bool = false, pinned: Bool = false
) -> SessionRow {
    var made = SessionRow(
        id: id, host: host, title: "t\(id)", workspace: workspace, agent: agent, state: state, updatedAt: now.addingTimeInterval(Double(-60 * minutesAgo)), archived: archived,
        snoozedUntil: snoozed ? now.addingTimeInterval(3600) : nil, pinned: pinned
    )
    made.stale = stale
    return made
}

private func list(
    _ rows: [SessionRow], hosts: [HostLabel] = three(), by sort: SessionSort = .host, query: String = "", filter: SessionFilter = SessionFilter(),
    folded: Set<String> = [], hidden: Set<String> = [], muted: Set<String> = []
) -> SidebarSessions {
    sidebarSessions(
        rows, hosts: hosts, by: sort, query: query, filter: filter, folded: folded, hidden: hidden, muted: muted, now: now, calendar: utc, bundle: english.bundle, locale: english.locale
    )
}

private let sample = [
    row("m1", workspace: "carrier", minutesAgo: 1), row("m2", workspace: "web", minutesAgo: 2),
    row("s1", host: "studio", workspace: "carrier", state: .waiting, minutesAgo: 3), row("s2", host: "studio", workspace: "api", minutesAgo: 4),
    row("b1", host: "box", workspace: "carrier", agent: "Codex", minutesAgo: 5),
]

// MARK: the sort that is taken

@Test func aStoredChoiceWinsAndByHostWithOneHostReadsAsByWorkspace() {
    for sort in [SessionSort.workspace, .age, .status] {
        #expect(effectiveSessionSort(chosen: sort, hostCount: 3) == sort)
        #expect(effectiveSessionSort(chosen: sort, hostCount: 1) == sort)
    }
    #expect(effectiveSessionSort(chosen: .host, hostCount: 2) == .host)
    #expect(effectiveSessionSort(chosen: .host, hostCount: 1) == .workspace)
}

@Test func theMenuOffersByHostFirstAndOnlyWithMoreThanOneHost() {
    #expect(offeredSessionSorts(hostCount: 2) == [.host, .workspace, .age, .status])
    #expect(offeredSessionSorts(hostCount: 1) == [.workspace, .age, .status])
}

@Test func theChosenSortIsKeptAndSharedThroughTheSidebarStore() throws {
    let defaults = UserDefaults(suiteName: "carrier-test-\(UUID().uuidString)")!
    let store = SidebarStore(defaults: defaults)
    #expect(store.sessionSortChoice == nil)
    #expect(store.effectiveSessionSort(hostCount: 2) == .host && store.effectiveSessionSort(hostCount: 1) == .workspace)
    store.sessionSort = .age
    // another reader of the same defaults (the Sessions home) sees the choice
    let home = SidebarStore(defaults: defaults)
    #expect(home.sessionSortChoice == .age && home.effectiveSessionSort(hostCount: 3) == .age)
    store.sessionSort = .host
    #expect(SidebarStore(defaults: defaults).sessionSortChoice == .host)
    #expect(SidebarStore(defaults: defaults).effectiveSessionSort(hostCount: 1) == .workspace, "a stored By host with one host falls back")
}

// MARK: sections by host

@Test func eachSectionHoldsItsHostsWorkspaceGroups() {
    let sections = list(sample).hosts
    #expect(sections[0].groups.map(\.title) == ["carrier", "web"])
    #expect(sections[1].groups.map(\.title) == ["api", "carrier"])
    #expect(sections[1].groups.map { $0.rows.map(\.id) } == [["s2"], ["s1"]])
    #expect(sections[2].groups.map(\.title) == ["carrier"])
}

// MARK: one host, no host UI

@Test func aSingleHostNeverShowsSectionsPillsOrHiddenRows() {
    let one = [thisMac]
    let rows = [row("m1"), row("m2", workspace: "web")]
    for sort in SessionSort.allCases {
        let shown = list(rows, hosts: one, by: sort, hidden: [mac])
        #expect(shown.hosts.isEmpty && shown.hidden.isEmpty && shown.notAnswering.isEmpty, "\(sort)")
        #expect(shown.rows.count == 2, "a hidden mark does nothing with one host")
    }
    #expect(list(rows, hosts: one, by: .host).groups.map(\.title) == ["carrier", "web"], "By host with one host is By workspace")
    let model = Sessions(rows: rows, hosts: one)
    #expect(model.multipleHosts == false && rows.allSatisfy { model.pill(for: $0) == nil })
    let lone = row("r1", host: "studio")
    #expect(Sessions(rows: [lone], hosts: [studio()]).pill(for: lone) == nil)
}

@Test func withMoreThanOneHostOnlyTheRemoteRowsHaveAPill() {
    let model = Sessions(rows: sample, hosts: three())
    #expect(model.multipleHosts)
    #expect(sample.map { model.pill(for: $0)?.name } == [nil, nil, "Mac Studio", "Mac Studio", "build-box"])
}

// MARK: pinned

@Test func theSessionsTheServersSayArePinnedFormOneGroupOnTopWhateverTheirHost() {
    let rows = [row("m1", minutesAgo: 1), row("m2", minutesAgo: 2, pinned: true), row("s1", host: "studio", minutesAgo: 3, pinned: true), row("b1", host: "box", minutesAgo: 5)]
    let shown = list(rows)
    #expect(shown.pinned?.rows.map(\.id) == ["m2", "s1"] && shown.pinned?.title == "Pinned")
    #expect(shown.hosts.flatMap(\.rows).map(\.id) == ["m1", "b1"], "a pinned session is not in its host's section as well")
    #expect(list(rows, by: .age).pinned?.rows.map(\.id) == ["m2", "s1"])
    // a session that is snoozed or archived is not listed, pinned or not
    #expect(list([row("p", snoozed: true, pinned: true), row("q", archived: true, pinned: true)]).pinned == nil)
}

// MARK: other sorts mix hosts

// MARK: a host that does not answer

@Test func aHostThatDoesNotAnswerHasStaleRowsAndItsWaitingSessionsAreNotNews() {
    let rows = [row("m1", state: .waiting), row("s1", host: "studio", state: .waiting, stale: true), row("s2", host: "studio", state: .waiting, stale: true), row("b1", host: "box", state: .waiting)]
    #expect(Sessions(rows: rows, hosts: three(.notAnswering)).waiting == 2)
    #expect(Sessions(rows: rows, hosts: three(.notAnswering)).open == 4, "they are still open sessions")
    #expect(sessionsPage(rows, hosts: three(.notAnswering), bundle: english.bundle, locale: english.locale).subtitle == "4 active · 2 wait for you")
    let section = list(rows, hosts: three(.notAnswering)).hosts[1]
    #expect(section.host.notAnswering && section.rows.count == 2)
    #expect(list(rows, hosts: three(.notAnswering), folded: ["studio"]).hosts[1].attention == false, "no dot for what a host that does not answer last said")
    #expect(list(rows, hosts: three(), folded: ["studio"]).hosts[1].attention, "the same host answering has it")
}

@Test func theStripNamesTheHostsThatDoNotAnswerWhenTheSectionsAreNotThere() {
    let hosts = three(.notAnswering)
    #expect(list(sample, hosts: hosts, by: .age).notAnswering.map(\.name) == ["Mac Studio"])
    #expect(list(sample, hosts: hosts, by: .host).notAnswering.isEmpty, "the section says it itself")
    #expect(list(sample, hosts: hosts, by: .age, hidden: ["studio"]).notAnswering.isEmpty, "a hidden host says nothing")
}

@Test func theStatusTextSaysHowTheHostStandsAndWhenItLastAnswered() {
    let en = (bundle: english.bundle, locale: english.locale)
    #expect(studio().statusText(now: now, bundle: en.bundle, locale: en.locale) == nil)
    #expect(studio(.reading).statusText(now: now, bundle: en.bundle, locale: en.locale) == "reading…")
    #expect(studio(.notAnswering, answeredAt: now.addingTimeInterval(-10)).statusText(now: now, bundle: en.bundle, locale: en.locale) == "not answering")
    #expect(studio(.notAnswering, answeredAt: nil).statusText(now: now, bundle: en.bundle, locale: en.locale) == "not answering")
    let since = studio(.notAnswering, answeredAt: now.addingTimeInterval(-120))
    #expect(since.statusText(now: now, bundle: en.bundle, locale: en.locale)?.hasPrefix("not answering · ") == true)
    #expect(since.stripText(now: now, bundle: en.bundle, locale: en.locale).hasPrefix("Mac Studio is not answering · last rows ") == true)
    #expect(studio(.notAnswering, answeredAt: nil).stripText(now: now, bundle: en.bundle, locale: en.locale) == "Mac Studio is not answering")
    #expect(studio(.reading).filterNote(bundle: en.bundle, locale: en.locale) == "reading…" && studio().filterNote(bundle: en.bundle, locale: en.locale) == nil)
}

@Test func aHostsStatusFollowsItsConnectionAndItsLastRead() {
    #expect(HostLabel.status(reach: .connected(version: "1"), stale: false) == .connected)
    #expect(HostLabel.status(reach: .connected(version: "1"), stale: true) == .notAnswering, "a failed read says it before the connection does")
    #expect(HostLabel.status(reach: .reading, stale: false) == .reading)
    #expect(HostLabel.status(reach: .unreachable, stale: false) == .notAnswering)
    #expect(HostLabel.status(reach: .refused, stale: false) == .notAnswering)
    #expect(thisMac.isLocal && studio().isLocal == false)
}

// MARK: fold and hidden

@Test func foldedAndHiddenHostsAreKeptByHostId() {
    let defaults = UserDefaults(suiteName: "carrier-test-\(UUID().uuidString)")!
    let store = SidebarStore(defaults: defaults)
    #expect(store.foldedHosts.isEmpty && store.hiddenHosts.isEmpty)
    store.foldedHosts = ["studio", "3F2A-uuid"]
    store.hiddenHosts = ["box"]
    let again = SidebarStore(defaults: defaults)
    #expect(again.foldedHosts == ["studio", "3F2A-uuid"] && again.hiddenHosts == ["box"], "one set does not touch the other")
    again.foldedHosts = again.foldedHosts.subtracting(["studio"])
    #expect(SidebarStore(defaults: defaults).foldedHosts == ["3F2A-uuid"])
    again.hiddenHosts = []
    #expect(SidebarStore(defaults: defaults).hiddenHosts.isEmpty)
    #expect(hostIds(storedHostIds(["b", "a"])) == ["a", "b"] && hostIds("").isEmpty)
}

// MARK: filter

@Test func theFilterNarrowsByHostStatusAndAgentOnTheSameSharedValue() {
    let byHost = list(sample, by: .age, filter: SessionFilter(hosts: ["studio"]))
    #expect(byHost.rows.map(\.id).sorted() == ["s1", "s2"] && byHost.shown == 2)
    let byStatus = list(sample, filter: SessionFilter(statuses: [.needsYou]))
    #expect(byStatus.rows.map(\.id) == ["s1"])
    let byAgent = list(sample, filter: SessionFilter(agents: ["Codex"]))
    #expect(byAgent.rows.map(\.id) == ["b1"])
    let both = SessionFilter(statuses: [.needsYou], hosts: ["studio", "box"])
    #expect(list(sample, filter: both).rows.map(\.id) == ["s1"])
    // the home reads the same value
    let page = sessionsPage(sample, filter: SessionFilter(hosts: ["box"]), hosts: three(), bundle: english.bundle, locale: english.locale)
    #expect(page.groups.flatMap(\.rows).map(\.id) == ["b1"])
}

@Test func theFilterCountsHostsAndHasAChipForEachInTheirOrder() {
    let filter = SessionFilter(statuses: [.working], agents: ["Claude"], hosts: ["box", "studio"])
    #expect(filter.count == 4)
    #expect(filter.chips(hosts: three()).map { $0.title(bundle: english.bundle, locale: english.locale) } == ["Working", "Claude", "Mac Studio", "build-box"])
    var narrowed = filter
    narrowed.remove(.host(id: "studio", name: "Mac Studio"))
    #expect(narrowed.hosts == ["box"] && narrowed.count == 3)
}

@Test func theFilterLetsGoOfAHostThatWasRemovedOrWhenOnlyOneIsLeft() {
    let filter = SessionFilter(agents: ["Claude"], hosts: ["studio", "gone"])
    #expect(filter.keeping(hosts: three()).hosts == ["studio"] && filter.keeping(hosts: three()).agents == ["Claude"])
    #expect(filter.keeping(hosts: [thisMac]).hosts.isEmpty, "with one host there is no host to choose")
}

// MARK: the dot of a folded host

@Test func theAttentionDotIsAnnouncedWithWordsInBothLanguages() {
    #expect(Copy.hostAttention(bundle: english.bundle, locale: english.locale) == "needs you")
    #expect(Copy.hostAttention(bundle: spanish.bundle, locale: spanish.locale) == "te necesita")
}

// MARK: Whole host

@Test func theHostStyleIsSaidInBothLanguagesAndIsInTheSettingsIndex() {
    #expect(HostStyle.allCases.map { $0.title(bundle: english.bundle, locale: english.locale) } == ["Header only", "Whole host"])
    #expect(HostStyle.allCases.map { $0.title(bundle: spanish.bundle, locale: spanish.locale) } == ["Solo el título", "Todo el servidor"])
    #expect(Copy.sidebarSettingsHostStyle(bundle: english.bundle, locale: english.locale) == "Host color")
    #expect(Copy.sidebarSettingsHostStyle(bundle: spanish.bundle, locale: spanish.locale) == "Color de los servidores")
}

// MARK: the colors of the hosts

@Test func aHostHasNoColorUntilItIsGivenOneAndEachHostKeepsItsOwn() throws {
    let defaults = UserDefaults(suiteName: "carrier-test-\(UUID().uuidString)")!
    let store = SidebarStore(defaults: defaults)
    #expect(store.hostColors.isEmpty && store.hostColors[mac] == nil && store.hostColors["studio"] == nil)
    store.hostColors = [mac: .teal]
    var colors = store.hostColors
    colors["studio"] = .purple
    store.hostColors = colors
    let again = SidebarStore(defaults: defaults).hostColors
    #expect(again == [mac: .teal, "studio": .purple] && again["box"] == nil, "This Mac has its own; each host is independent")
    colors["studio"] = nil
    store.hostColors = colors
    #expect(SidebarStore(defaults: defaults).hostColors == [mac: .teal], "taking one back leaves the others")
    store.hostColors = [:]
    #expect(SidebarStore(defaults: defaults).hostColors.isEmpty)
}

@Test func whatWasStoredWithTheEightOrTheThirteenColorsOfBeforeStillReadsTheSame() {
    // `sidebar.hostColors` as written when a host had the eight of a project: unchanged
    let stored = "this-mac=red,a=orange,b=yellow,c=green,d=teal,e=blue,f=purple,g=pink"
    let read = hostColors(stored)
    #expect(read.count == 8 && read[mac] == .red && read["g"] == .pink)
    #expect(storedHostColors(read) == "a=orange,b=yellow,c=green,d=teal,e=blue,f=purple,g=pink,this-mac=red")
    // and as written with the 13 of an account
    let thirteen = AccountColor.allCases.enumerated().map { "h\($0.offset)=\($0.element.rawValue)" }.joined(separator: ",")
    let readThirteen = hostColors(thirteen)
    #expect(readThirteen.count == 13 && AccountColor.allCases.enumerated().allSatisfy { readThirteen["h\($0.offset)"]?.rawValue == $0.element.rawValue })
    #expect(hostColors("a=violet,b=Mint,c=grey,d=Lime").isEmpty, "a name the app does not know, or spelled otherwise, reads as none")
}

// MARK: search

// MARK: the other lists

@Test func theSnoozedAndArchivedSectionsReadEveryHostsRows() {
    let rows = [row("a", archived: true), row("b", host: "studio", archived: true), row("c", host: "box", snoozed: true), row("d", host: "studio", snoozed: true), row("e")]
    let archived = archivedGroups(rows, hosts: three(), bundle: english.bundle, locale: english.locale)
    #expect(archived.flatMap(\.rows).map(\.id).sorted() == ["a", "b"])
    let snoozed = snoozedGroups(rows, hosts: three(), now: now, calendar: utc, bundle: english.bundle, locale: english.locale)
    #expect(snoozed.flatMap(\.rows).map(\.id).sorted() == ["c", "d"])
    #expect(archivedGroups(rows, query: "studio", hosts: three(), bundle: english.bundle, locale: english.locale).flatMap(\.rows).map(\.id) == ["b"])
}

@Test func sortingByHostInTheHomeMakesAGroupPerHostInTheirOrder() {
    let groups = sessionGroups(sample, by: .host, hosts: three(), now: now, calendar: utc, bundle: english.bundle, locale: english.locale)
    #expect(groups.map(\.title) == ["This Mac", "Mac Studio", "build-box"] && groups.map { $0.rows.count } == [2, 2, 1])
}

// MARK: in Spanish

@Test func theHostWordsAreSaidInSpanish() {
    let es = (bundle: spanish.bundle, locale: spanish.locale)
    #expect(Copy.hostReading(bundle: es.bundle, locale: es.locale) == "leyendo…")
    #expect(Copy.hostNotAnswering(bundle: es.bundle, locale: es.locale) == "no responde")
    #expect(Copy.hostStrip(name: "Mac Studio", bundle: es.bundle, locale: es.locale) == "Mac Studio no responde")
    #expect(Copy.sessionOnHost(name: "Mac Studio", bundle: es.bundle, locale: es.locale) == "en Mac Studio")
    #expect(Copy.hostHiddenCount(count: 1, bundle: es.bundle, locale: es.locale) == "1 servidor oculto")
    #expect(Copy.hostHiddenCount(count: 2, bundle: es.bundle, locale: es.locale) == "2 servidores ocultos")
    #expect(Copy.hostHiddenCount(count: 1, bundle: english.bundle, locale: english.locale) == "1 host hidden")
    #expect(Copy.hostHiddenCount(count: 2, bundle: english.bundle, locale: english.locale) == "2 hosts hidden")
    #expect(HostLabel(id: "x", name: "N", status: .reading).statusText(bundle: es.bundle, locale: es.locale) == "leyendo…")
    #expect(studio(.notAnswering, answeredAt: now.addingTimeInterval(-120)).stripText(now: now, bundle: es.bundle, locale: es.locale).hasPrefix("Mac Studio no responde · últimas filas "))
    #expect(Copy.sessionSortByHost(bundle: es.bundle, locale: es.locale) != Copy.sessionSortByHost(bundle: english.bundle, locale: english.locale))
}
