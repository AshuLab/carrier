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

@Test func theTwentyTwoPagesAreListedByTheTitlesOfTheSettingsIndexInEachLanguage() {
    for language in [english, spanish] {
        let titles = buildSettingsIndex(bundle: language.bundle, locale: language.locale).filter(\.isPage).map(\.title)
        let rows = listed("", language, projects: [])
        #expect(titles.count == 22)
        #expect(rows.map(\.title) == titles)
        // each page is found by typing its title
        for title in titles { #expect(listed(title, language, projects: []).contains { $0.title == title }) }
    }
    #expect(listed("", english, projects: []).map(\.id) == listed("", spanish, projects: []).map(\.id))
    #expect(listed("keybind").map(\.title) == ["Keybindings"])
    #expect(listed("atajos", spanish).map(\.title) == ["Atajos de teclado"])
}

@Test func returnOnAPageOpensSettingsOnThatPage() {
    var opened: [(SettingsPage?, SettingsPlace?)] = []
    let context = PaletteContext(shell: WindowShell(), showSettings: { opened.append(($0, $1)) })
    listed("").first { $0.id == "settings.keep-awake" }?.run(context)
    #expect(opened.count == 1 && opened[0].0 == .keepAwake && opened[0].1 == nil)
}

@Test func aProjectIsListedByItsNameWithItsFolderAndItsSessions() {
    let rows = listed("").filter { $0.id.hasPrefix("project.") }
    #expect(rows.map(\.title) == ["carrier", "docs-site", "infra"])
    #expect(rows.map(\.subtitle) == ["/tmp/code/carrier · 3 sessions", "/tmp/code/docs-site · 1 session", "/tmp/code/infra · 0 sessions"])
    #expect(listed("docs", english).map(\.title) == ["docs-site"])
    #expect(listed("infra", spanish).first?.subtitle == "/tmp/code/infra · 0 sesiones")
    #expect(listed("carrier", spanish).first?.subtitle?.hasSuffix("3 sesiones") == true)
}

@Test func aProjectAddedOrRemovedShowsOrGoesWithoutAnythingElse() {
    #expect(listed("infra").count == 1)
    #expect(listed("infra", projects: Array(projects.dropLast())).isEmpty)
    #expect(listed("zeta", projects: projects + [PaletteProject(path: "/tmp/zeta", name: "zeta", sessions: 0)]).map(\.title) == ["zeta"])
}

@Test func returnOnAProjectOpensItsPageInSettingsProjects() {
    var opened: [(SettingsPage?, SettingsPlace?)] = []
    let context = PaletteContext(shell: WindowShell(), showSettings: { opened.append(($0, $1)) })
    listed("docs").first?.run(context)
    #expect(opened.count == 1 && opened[0].0 == nil && opened[0].1 == SettingsPlace(.projects, path: ["/tmp/code/docs-site"]))
}

@Test func aProjectCountsTheSessionsOfItsFolderWrittenAnyWayAndNotTheArchivedOnes() {
    let row = ProjectRow(path: "/tmp/code/carrier", name: "carrier", repo: nil)
    func session(_ id: String, base: String, archived: Bool = false) -> SessionRow {
        SessionRow(id: id, title: id, workspace: "w", agent: "a", state: .idle, updatedAt: Date(timeIntervalSince1970: 0), archived: archived, base: base)
    }
    let sessions = [session("a", base: "/tmp/code/carrier"), session("b", base: "/tmp/code/carrier/"), session("c", base: "/tmp/code/carrier", archived: true), session("d", base: "/tmp/code/other")]
    #expect(PaletteProject(row, sessions: sessions) == PaletteProject(path: "/tmp/code/carrier", name: "carrier", sessions: 2, lastActive: Date(timeIntervalSince1970: 0)))
}
