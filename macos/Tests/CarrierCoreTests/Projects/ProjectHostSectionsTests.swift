import Foundation
import Testing
@testable import CarrierCore

private let home = ServerRecord(id: UUID(), name: "Mac de casa", url: URL(string: "ws://100.101.102.103:47770")!, icon: .server)
private let office = ServerRecord(id: UUID(), name: "Office", url: URL(string: "wss://carrier.example.com")!)
private let choices: [ServerChoice] = [.thisMac, .remote(home), .remote(office)]

private func hostRow(_ index: Int, active: ServerChoice = .thisMac, reach: [UUID: HostReach], _ locale: (bundle: Bundle, locale: Locale) = english) -> ServerRow {
    serverRows(choices: choices, active: active, thisMac: (.running, "0.27.0"), reach: reach, bundle: locale.bundle, locale: locale.locale)[index]
}

private func project(_ name: String, repo: String? = nil, pinned: Bool = false, tags: [String] = [], bytes: Int? = nil, ago: TimeInterval? = nil) -> ProjectRow {
    var row = ProjectRow(path: "/p/\(name.lowercased())", name: name, repo: repo, pinned: pinned, tags: tags, lastActive: ago.map { Date(timeIntervalSince1970: 10_000 - $0) })
    row.diskBytes = bytes
    return row
}

@Test func theListHasOneSectionForEachHostWithItsCountItsStateAndWhetherItIsTheOneInUse() {
    let reach: [UUID: HostReach] = [home.id: .connected(version: "0.27.0"), office.id: .unreachable]
    let reads = [
        ProjectsHostRead(host: hostRow(0, reach: reach), rows: [project("Zeta"), project("Alpha"), project("Beta")]),
        ProjectsHostRead(host: hostRow(1, reach: reach), rows: [project("Carrier")]),
        ProjectsHostRead(host: hostRow(2, reach: reach), rows: [project("Stale")]),
    ]
    let sections = projectHostSections(reads, bundle: english.bundle, locale: english.locale)
    #expect(sections.map(\.title) == ["This Mac", "Mac de casa", "Office"])
    #expect(sections.map(\.status) == ["3 projects", "1 project", "Cannot reach it"])
    #expect(sections[0].rows.map(\.name) == ["Alpha", "Beta", "Zeta"])
    #expect(sections.map(\.isInUse) == [true, false, false] && sections.map(\.isLocal) == [true, false, false] && sections.map(\.isRemote) == [false, true, true])
    #expect(sections.map(\.tone) == [.good, .good, .bad] && sections.map(\.icon) == [.carrier, .server, .carrier])
    #expect(sections.map(\.state) == [.rows, .rows, .unreachable])
    // a server that does not answer has no rows, not even the ones it last gave
    #expect(sections[2].rows.isEmpty && sections[2].line == nil)
    #expect(sections.map(\.knowsActivity) == [true, false, false])
}

@Test func aHostReadForTheFirstTimeIsLoadingAndOneReadAgainKeepsItsRowsAndSaysItIsUpdating() {
    let reach: [UUID: HostReach] = [home.id: .connected(version: "0.27.0"), office.id: .connected(version: "0.27.0")]
    let rows = [project("Alpha"), project("Beta")]
    let reads = [
        ProjectsHostRead(host: hostRow(0, reach: reach), rows: [], reading: true, loaded: false),
        ProjectsHostRead(host: hostRow(1, reach: reach), rows: rows, reading: true, loaded: true),
        ProjectsHostRead(host: hostRow(2, reach: reach), rows: rows),
    ]
    let sections = projectHostSections(reads, bundle: english.bundle, locale: english.locale)
    // the first read: no word of its projects yet, and the heading says it is being read
    #expect(sections[0].state == .loading && sections[0].status == "Reading projects…" && sections[0].rows.isEmpty && sections[0].isUpdating == false)
    // read again: the rows stay, the count stays and it says Updating
    #expect(sections[1].state == .rows && sections[1].rows.count == 2 && sections[1].status == "2 projects" && sections[1].isUpdating)
    #expect(sections[2].state == .rows && sections[2].isUpdating == false)
    // a server that did not answer is not loading even before it ever said anything
    let down: [UUID: HostReach] = [home.id: .unreachable, office.id: .unreachable]
    #expect(projectHostSections([ProjectsHostRead(host: hostRow(1, reach: down), rows: [], reading: true, loaded: false)])[0].state == .unreachable)
}

@Test func aHostWithNoProjectsNoMatchOrAFailedReadSaysWhichAndAFailedReReadHidesItsRows() {
    let reach: [UUID: HostReach] = [home.id: .connected(version: "0.27.0"), office.id: .connected(version: "0.27.0")]
    let rows = [project("Alpha", repo: "acme/alpha"), project("Beta", tags: ["swift"])]
    let reads = [
        ProjectsHostRead(host: hostRow(0, reach: reach), rows: rows),
        ProjectsHostRead(host: hostRow(1, reach: reach), rows: []),
        ProjectsHostRead(host: hostRow(2, reach: reach), rows: rows, problem: "Carrier is not answering."),
    ]
    let found = projectHostSections(reads, query: "beta", bundle: english.bundle, locale: english.locale)
    #expect(found[0].state == .rows && found[0].rows.map(\.name) == ["Beta"])
    #expect(found[1].state == .empty)
    // it answered with an error: the reason, and not the rows it had before
    #expect(found[2].state == .problem && found[2].line == "Carrier is not answering." && found[2].rows.isEmpty)
    // a search that leaves a host with none says so, as another from one that has none at all; the tag and the path are searched too
    let none = projectHostSections(reads, query: "zzz", bundle: english.bundle, locale: english.locale)
    #expect(none[0].state == .noMatch && none[1].state == .empty)
    #expect(projectHostSections(reads, query: "SWIFT", bundle: english.bundle, locale: english.locale)[0].rows.map(\.name) == ["Beta"])
    #expect(projectHostSections(reads, query: "/p/alpha", bundle: english.bundle, locale: english.locale)[0].rows.map(\.name) == ["Alpha"])
}

@Test func theSortAppliesInsideEachHostAndAServerThatNeedsSomethingSaysItInItsHeading() {
    let reach: [UUID: HostReach] = [home.id: .refused, office.id: .connected(version: "0.27.0")]
    let reads = [
        ProjectsHostRead(host: hostRow(0, active: .remote(office), reach: reach), rows: [project("Small", bytes: 10), project("Big", bytes: 900), project("Pin", pinned: true, bytes: 1)]),
        ProjectsHostRead(host: hostRow(1, active: .remote(office), reach: reach), rows: [], problem: "The server did not accept this Mac."),
        ProjectsHostRead(host: hostRow(2, active: .remote(office), reach: reach), rows: [project("Mid", bytes: 50), project("Huge", bytes: 5000)]),
    ]
    let sections = projectHostSections(reads, order: ProjectSortKey.disk.order, bundle: english.bundle, locale: english.locale)
    #expect(sections[0].rows.map(\.name) == ["Pin", "Big", "Small"] && sections[2].rows.map(\.name) == ["Huge", "Mid"])
    // refused: its state after the name, orange, and the reason in its state
    #expect(sections[1].status == "Did not accept this Mac" && sections[1].tone == .attention && sections[1].state == .problem && sections[1].line == "The server did not accept this Mac.")
    #expect(sections.map(\.isInUse) == [false, false, true])
}

@Test func theSectionsSayTheirWordsInSpanish() {
    let reach: [UUID: HostReach] = [home.id: .connected(version: "0.27.0"), office.id: .unreachable]
    let reads = [
        ProjectsHostRead(host: hostRow(0, reach: reach, spanish), rows: [project("A"), project("B")]),
        ProjectsHostRead(host: hostRow(1, reach: reach, spanish), rows: [], reading: true, loaded: false),
        ProjectsHostRead(host: hostRow(2, reach: reach, spanish), rows: []),
    ]
    let sections = projectHostSections(reads, bundle: spanish.bundle, locale: spanish.locale)
    #expect(sections.map(\.status) == ["2 proyectos", "Leyendo proyectos…", "No se puede llegar a él"])
    #expect(Copy.projectsHostEmpty(bundle: spanish.bundle, locale: spanish.locale) == "Aún no hay proyectos en este host")
    #expect(Copy.projectsHostDown(bundle: spanish.bundle, locale: spanish.locale) == "Sus proyectos no se muestran hasta que responda.")
    #expect(Copy.projectsHostUpdating(bundle: spanish.bundle, locale: spanish.locale) == "Actualizando")
    #expect(Copy.projectsClearSearch(bundle: spanish.bundle, locale: spanish.locale) == "Borrar la búsqueda")
    #expect(Copy.projectsNothingMatchesLine(bundle: spanish.bundle, locale: spanish.locale) == "Nada de aquí lo tiene en su nombre, repositorio, ruta o etiquetas.")
}

@Test func aRowsLastLineSaysWhenItWasLastActiveAndItsSizeWithNeverAndDashesForWhatIsNotKnown() {
    let now = Date(timeIntervalSince1970: 10_000)
    let format = TimeFormat(style: .relative, hours: .system, locale: english.locale)
    let known = project("Local", bytes: 118_000_000, ago: 2 * 3600)
    #expect(known.meta(now: now, format: format, bundle: english.bundle, locale: english.locale) == "Last active 2h · Size \(formatDiskSize(118_000_000))")
    // never worked in, never measured
    #expect(project("New").meta(now: now, format: format, bundle: english.bundle, locale: english.locale) == "Last active Never · Size —")
    // a host that is not the one in use does not know its activity, and says nothing of it
    #expect(known.meta(now: now, knowsActivity: false, format: format, bundle: english.bundle, locale: english.locale) == "Size \(formatDiskSize(118_000_000))")
    #expect(project("New").meta(now: now, knowsActivity: false, format: format, bundle: english.bundle, locale: english.locale) == "Size —")
    let spanishFormat = TimeFormat(style: .relative, hours: .system, locale: spanish.locale)
    #expect(project("New").meta(now: now, format: spanishFormat, bundle: spanish.bundle, locale: spanish.locale) == "Última actividad Nunca · Tamaño —")
}
