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
    snoozed: Bool = false
) -> SessionRow {
    var made = SessionRow(
        id: id, host: host, title: "t\(id)", workspace: workspace, agent: agent, state: state, updatedAt: now.addingTimeInterval(Double(-60 * minutesAgo)), archived: archived,
        snoozedUntil: snoozed ? now.addingTimeInterval(3600) : nil
    )
    made.stale = stale
    return made
}

private func list(
    _ rows: [SessionRow], hosts: [HostLabel] = three(), by sort: SessionSort = .host, query: String = "", filter: SessionFilter = SessionFilter(), pinned: Set<SessionKey> = [],
    folded: Set<String> = [], hidden: Set<String> = [], muted: Set<String> = []
) -> SidebarSessions {
    sidebarSessions(
        rows, hosts: hosts, by: sort, query: query, filter: filter, pinned: pinned, folded: folded, hidden: hidden, muted: muted, now: now, calendar: utc, bundle: english.bundle, locale: english.locale
    )
}

private let sample = [
    row("m1", workspace: "carrier", minutesAgo: 1), row("m2", workspace: "web", minutesAgo: 2),
    row("s1", host: "studio", workspace: "carrier", state: .waiting, minutesAgo: 3), row("s2", host: "studio", workspace: "api", minutesAgo: 4),
    row("b1", host: "box", workspace: "carrier", agent: "Codex", minutesAgo: 5),
]

// MARK: the sort that is taken

@Test func withNoChoiceByHostIsTheSortOnlyWithMoreThanOneHost() {
    #expect(effectiveSessionSort(chosen: nil, hostCount: 2) == .host)
    #expect(effectiveSessionSort(chosen: nil, hostCount: 3) == .host)
    #expect(effectiveSessionSort(chosen: nil, hostCount: 1) == .workspace)
}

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

@Test func byHostMakesASectionPerHostThisMacFirstThenTheRegistryOrder() {
    let sections = list(sample).hosts
    #expect(sections.map(\.host.name) == ["This Mac", "Mac Studio", "build-box"])
    #expect(sections.map { $0.rows.map(\.id).sorted() } == [["m1", "m2"], ["s1", "s2"], ["b1"]])
    #expect(list(sample).groups.isEmpty)
}

@Test func eachSectionHoldsItsHostsWorkspaceGroups() {
    let sections = list(sample).hosts
    #expect(sections[0].groups.map(\.title) == ["carrier", "web"])
    #expect(sections[1].groups.map(\.title) == ["api", "carrier"])
    #expect(sections[1].groups.map { $0.rows.map(\.id) } == [["s2"], ["s1"]])
    #expect(sections[2].groups.map(\.title) == ["carrier"])
}

@Test func theSameProjectOnTwoHostsStaysInEachHostsSection() {
    let sections = list(sample).hosts
    #expect(sections[0].groups.first?.rows.map(\.id) == ["m1"] && sections[1].groups.last?.rows.map(\.id) == ["s1"] && sections[2].groups.first?.rows.map(\.id) == ["b1"])
}

@Test func aSectionHasNoNumberOnlyItsSessionsAndWhetherAFoldedOneNeedsThePerson() {
    let rows = sample + [row("s3", host: "studio", state: .waiting), row("sArchived", host: "studio", archived: true), row("sSnoozed", host: "studio", snoozed: true)]
    let section = list(rows).hosts[1]
    #expect(section.rows.count == 3 && section.attention == false, "open, it shows its sessions and no dot; archived and snoozed ones are not listed")
}

@Test func aHostWithNoSessionsStillHasItsSectionWhileNothingNarrowsTheList() {
    let sections = list([row("m1")]).hosts
    #expect(sections.map(\.host.id) == [mac, "studio", "box"] && sections[1].groups.isEmpty && sections[1].attention == false)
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

@Test func pinnedSessionsOfEveryHostFormOneGroupOnTopAndLeaveTheirSections() {
    let pins: Set<SessionKey> = [SessionKey(host: "studio", id: "s2"), SessionKey(thisMac: "m2"), SessionKey(host: "box", id: "b1")]
    let shown = list(sample, pinned: pins)
    #expect(shown.pinned?.title == "Pinned" && shown.pinned?.rows.map(\.id) == ["m2", "s2", "b1"], "newest first, whatever the host")
    #expect(shown.hosts.map { $0.rows.map(\.id) } == [["m1"], ["s1"], []])
    #expect(shown.rows.map(\.id) == ["m2", "s2", "b1", "m1", "s1"], "pinned first, then the sections")
}

@Test func theSameIdOnTwoHostsPinsOnlyTheOneThatWasPinned() {
    let rows = [row("dup", host: mac), row("dup", host: "studio")]
    let shown = list(rows, pinned: [SessionKey(host: "studio", id: "dup")])
    #expect(shown.pinned?.rows.map(\.host) == ["studio"] && shown.hosts[0].rows.map(\.host) == [mac])
}

@Test func pinnedGroupSitsOnTopInTheOtherSortsToo() {
    let shown = list(sample, by: .age, pinned: [SessionKey(host: "box", id: "b1")])
    #expect(shown.pinned?.rows.map(\.id) == ["b1"] && shown.hosts.isEmpty)
    #expect(shown.groups.flatMap(\.rows).map(\.id).sorted() == ["m1", "m2", "s1", "s2"])
}

// MARK: other sorts mix hosts

@Test func theOtherSortsMixTheHostsInTheirOwnGroups() {
    let shown = list(sample, by: .workspace)
    #expect(shown.hosts.isEmpty && shown.groups.map(\.title) == ["api", "carrier", "web"])
    #expect(shown.groups[1].rows.map(\.host) == [mac, "studio", "box"], "one workspace, three hosts, newest first")
    let byStatus = list(sample, by: .status)
    #expect(byStatus.groups.first?.rows.map(\.id) == ["s1"], "the one that waits is first, whatever its host")
}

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

@Test func aMutedHostKeepsItsSectionAndItsRowsButNoDotAndIsToldMuted() {
    let rows = [row("m1", state: .waiting), row("s1", host: "studio", state: .waiting), row("b1", host: "box", state: .waiting)]
    let folded = list(rows, folded: ["studio", "box"], muted: ["studio"]).hosts
    #expect(folded.map(\.host.id) == [mac, "studio", "box"], "a muted host is still in the sidebar")
    #expect(folded[1].muted && folded[1].attention == false, "its dot does not show, folded")
    #expect(folded[2].muted == false && folded[2].attention, "another host's does")
    let open = list(rows, muted: ["studio"]).hosts
    #expect(open[1].muted && open[1].rows.map(\.id) == ["s1"], "open, it lists its sessions as usual")
    #expect(list(rows, muted: ["studio"]).shown == 3)
    // hiding is another switch: a hidden host leaves the list, a muted one does not; a host both hidden and muted is hidden
    #expect(list(rows, hidden: ["studio"]).hosts.map(\.host.id) == [mac, "box"] && list(rows, hidden: ["studio"]).hosts.allSatisfy { $0.muted == false })
    // This Mac cannot be muted, and a host that is gone mutes nothing
    #expect(list(rows, folded: [mac], muted: [mac, "gone"]).hosts[0].muted == false)
    #expect(list(rows, muted: ["gone"]).hosts.allSatisfy { $0.muted == false })
}

@Test func aStaleRowDoesNotGoFirstInTheStatusMenu() {
    let rows = [row("old", host: "studio", state: .waiting, minutesAgo: 1, stale: true), row("fresh", state: .waiting, minutesAgo: 9), row("quiet", minutesAgo: 0)]
    #expect(menuSessions(rows).shown.map(\.id) == ["fresh", "quiet", "old"])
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

@Test func aFoldedHostShowsOnlyItsHeader() {
    let section = list(sample, folded: ["studio"]).hosts[1]
    #expect(section.folded && section.groups.isEmpty && section.rows.isEmpty)
    let others = list(sample, folded: ["studio"]).hosts
    #expect(others[0].folded == false && others[0].rows.count == 2 && others[2].folded == false)
}

@Test func foldIsIgnoredWhileSearchingOrFiltering() {
    let folded: Set<String> = [mac, "studio", "box"]
    let searching = list(sample, query: "t", folded: folded).hosts
    #expect(searching.allSatisfy { $0.folded == false } && searching.map { $0.rows.count } == [2, 2, 1])
    let filtering = list(sample, filter: SessionFilter(agents: ["Claude"]), folded: folded).hosts
    #expect(filtering.allSatisfy { $0.folded == false } && filtering.map(\.host.id) == [mac, "studio"])
    #expect(list(sample, folded: folded).hosts.allSatisfy { $0.folded }, "and it is back when they end")
}

@Test func aHiddenHostLeavesTheListInEverySortAndIsCountedAtTheEnd() {
    for sort in [SessionSort.host, .workspace, .age, .status] {
        let shown = list(sample, by: sort, hidden: ["studio"])
        #expect(shown.hidden.map(\.id) == ["studio"], "\(sort)")
        #expect(shown.rows.allSatisfy { $0.host != "studio" } && shown.rows.count == 3, "\(sort)")
    }
    #expect(list(sample, hidden: ["studio", "box"]).hidden.count == 2)
    #expect(list(sample, hidden: ["studio"]).hosts.map(\.host.id) == [mac, "box"])
}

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

@Test func aHostWithNothingThatMatchesLeavesWhileFilteringAndComesBackAfter() {
    let filter = SessionFilter(agents: ["Codex"])
    #expect(list(sample, filter: filter).hosts.map(\.host.id) == ["box"])
    #expect(list(sample).hosts.map(\.host.id) == [mac, "studio", "box"])
    let none = list(sample, filter: SessionFilter(agents: ["Gemini"]))
    #expect(none.hosts.isEmpty && none.shown == 0 && none.rows.isEmpty)
}

// MARK: the dot of a folded host

@Test func aFoldedHostShowsTheDotOnlyWhenItAnswersAndASessionOfItNeedsThePerson() {
    let dot = { (hosts: [HostLabel], folded: Set<String>, rows: [SessionRow]) in list(rows, hosts: hosts, folded: folded).hosts.first { $0.host.id == "studio" }?.attention }
    #expect(dot(three(), ["studio"], sample) == true, "folded, answering, s1 waits")
    #expect(dot(three(), [], sample) == false, "open: its sessions are in view")
    #expect(dot(three(), ["studio"], sample.filter { $0.state != .waiting }) == false, "nothing waits")
    #expect(dot(three(.notAnswering), ["studio"], sample) == false, "a host that does not answer has no news")
    #expect(dot(three(.reading), ["studio"], sample) == false, "nor one that is being read")
    #expect(list(sample, folded: [mac]).hosts[0].attention == false, "This Mac has nothing waiting here")
}

@Test func aFoldedHostWithOnlyAnArchivedOrSnoozedWaitingSessionHasNoDot() {
    let rows = [row("s1", host: "studio", state: .waiting, archived: true), row("s2", host: "studio", state: .waiting, snoozed: true)]
    #expect(list(rows, folded: ["studio"]).hosts[1].attention == false)
}

@Test func theAttentionDotIsAnnouncedWithWordsInBothLanguages() {
    #expect(Copy.hostAttention(bundle: english.bundle, locale: english.locale) == "needs you")
    #expect(Copy.hostAttention(bundle: spanish.bundle, locale: spanish.locale) == "te necesita")
}

// MARK: Whole host

@Test func theHostStyleIsHeaderOnlyUntilChosenAndIsKeptApartFromTheTerminalsGroupStyle() {
    let defaults = UserDefaults(suiteName: "carrier-test-\(UUID().uuidString)")!
    let preferences = AppPreferences(defaults: defaults)
    #expect(preferences.value(Preference.sidebarHostStyle) == .header && Preference.sidebarHostStyle.name == "sidebar.hostStyle")
    preferences.store(HostStyle.box, for: Preference.sidebarHostStyle)
    #expect(AppPreferences(defaults: defaults).value(Preference.sidebarHostStyle) == .box)
    #expect(AppPreferences(defaults: defaults).value(Preference.terminalGroupStyle) == .header, "the Terminal's own setting does not follow it")
    preferences.store(TerminalGroupStyle.box, for: Preference.terminalGroupStyle)
    preferences.store(HostStyle.header, for: Preference.sidebarHostStyle)
    #expect(AppPreferences(defaults: defaults).value(Preference.terminalGroupStyle) == .box && AppPreferences(defaults: defaults).value(Preference.sidebarHostStyle) == .header)
    // the page's reset puts it back with the rest of the Sidebar page
    preferences.store(HostStyle.box, for: Preference.sidebarHostStyle)
    preferences.reset(.sidebar)
    #expect(AppPreferences(defaults: defaults).value(Preference.sidebarHostStyle) == .header)
    // a value that is not one reads as the default
    defaults.set("everything", forKey: Preference.sidebarHostStyle.name)
    #expect(AppPreferences(defaults: defaults).value(Preference.sidebarHostStyle) == .header)
}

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

@Test func theColorsAreStoredByHostIdAndTheFifteenColorsRoundTrip() {
    let ids = ["a", "b", "c", "d", "e", "f", "g", "h", "i", "j", "k", "l", "m", "n", "o"]
    let all = Dictionary(uniqueKeysWithValues: zip(ids, HostColor.allCases))
    #expect(all.count == 15 && hostColors(storedHostColors(all)) == all)
    #expect(storedHostColors(["b": .red, "a": .blue]) == "a=blue,b=red", "in the order of the ids, so the same colors store the same")
    #expect(storedHostColors([:]).isEmpty && hostColors("").isEmpty)
    let uuid = "3F2A9C1E-8B7D-4E55-9A10-2C6B1D0E7F44"
    #expect(hostColors("\(uuid)=pink") == [uuid: .pink])
    #expect(hostColors("a=lime,b=fuchsia") == ["a": .lime, "b": .fuchsia])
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

@Test func garbledStoredColorsAreIgnoredAndNeverCrash() {
    #expect(hostColors("this-mac=blue,junk,=red,studio=,box=chartreuse,,=,a=b=c") == [mac: .blue])
    #expect(hostColors("a=red,a=green") == ["a": .green], "the last one for a host wins")
    #expect(hostColors(",,,").isEmpty && hostColors("=").isEmpty && hostColors("🙂=red,é=blue").count == 2)
    let defaults = UserDefaults(suiteName: "carrier-test-\(UUID().uuidString)")!
    defaults.set("garbage;;;==", forKey: Preference.sidebarHostColors.name)
    #expect(SidebarStore(defaults: defaults).hostColors.isEmpty)
    defaults.set(42, forKey: Preference.sidebarHostColors.name)
    #expect(SidebarStore(defaults: defaults).hostColors.isEmpty, "a value of another type reads as none")
}

// MARK: search

@Test func searchAlsoMatchesTheHostNameWithMoreThanOneHost() {
    let studioOnly = list(sample, query: "studio")
    #expect(studioOnly.hosts.map(\.host.id) == ["studio"] && studioOnly.rows.map(\.id) == ["s2", "s1"])
    #expect(list(sample, query: "BUILD-").rows.map(\.id) == ["b1"], "ignoring case")
    #expect(matching(sample, "studio", hosts: three()).map(\.id) == ["s1", "s2"])
    #expect(matching(sample, "studio", hosts: [thisMac]).isEmpty, "with one host the name says nothing")
    #expect(matching(sample, "mac", hosts: three()).map(\.id).sorted() == ["m1", "m2", "s1", "s2"], "This Mac too")
    let page = sessionsPage(sample, query: "build", hosts: three(), bundle: english.bundle, locale: english.locale)
    #expect(page.groups.flatMap(\.rows).map(\.id) == ["b1"])
}

@Test func searchStillMatchesTheTitleAndTheWorkspace() {
    #expect(list(sample, query: "api").rows.map(\.id) == ["s2"])
    #expect(list(sample, query: "tm2").rows.map(\.id) == ["m2"])
}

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
