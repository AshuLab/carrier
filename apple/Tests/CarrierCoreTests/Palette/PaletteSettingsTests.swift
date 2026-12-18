import Foundation
import Testing

@testable import CarrierCore

private typealias Language = (bundle: Bundle, locale: Locale)

private let projects = [
    PaletteProject(path: "/tmp/code/carrier", name: "carrier", sessions: 3),
    PaletteProject(path: "/tmp/code/docs-site", name: "docs-site", sessions: 1),
    PaletteProject(path: "/tmp/code/infra", name: "infra", sessions: 0),
]

private func listed(_ query: String, _ language: Language = english, projects: [PaletteProject] = projects) -> [PaletteRow] {
    var input = PaletteInput(bundle: language.bundle, locale: language.locale)
    input.projects = projects
    return paletteRows(query, input: input, sources: [settingsSource])
}

@Test func returnOnAPageOpensSettingsOnThatPage() {
    var opened: [(SettingsPage?, SettingsPlace?)] = []
    let context = PaletteContext(shell: WindowShell(), showSettings: { opened.append(($0, $1)) })
    listed("").first { $0.id == "settings.keep-awake" }?.run(context)
    #expect(opened.count == 1 && opened[0].0 == .keepAwake && opened[0].1 == nil)
}

@Test func aProjectCountsTheSessionsOfItsFolderWrittenAnyWayAndNotTheArchivedOnes() {
    let row = ProjectRow(path: "/tmp/code/carrier", name: "carrier", repo: nil)
    func session(_ id: String, base: String, archived: Bool = false) -> SessionRow {
        SessionRow(id: id, title: id, workspace: "w", agent: "a", state: .idle, updatedAt: Date(timeIntervalSince1970: 0), archived: archived, base: base)
    }
    let sessions = [session("a", base: "/tmp/code/carrier"), session("b", base: "/tmp/code/carrier/"), session("c", base: "/tmp/code/carrier", archived: true), session("d", base: "/tmp/code/other")]
    #expect(PaletteProject(row, sessions: sessions) == PaletteProject(path: "/tmp/code/carrier", name: "carrier", sessions: 2, lastActive: Date(timeIntervalSince1970: 0)))
}
