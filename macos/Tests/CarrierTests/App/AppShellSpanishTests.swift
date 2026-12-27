import AppKit
import Foundation
import Testing
@testable import CarrierCore
@testable import Carrier

private let english = (bundle: Copy.bundle("en"), locale: Locale(identifier: "en_US"))
private let spanish = (bundle: Copy.bundle("es"), locale: Locale(identifier: "es_AR"))

/// The menus of the app shell in Spanish: the titles of the menu bar, the Dock, the status menu's rows, and the roles that do not look a menu up by its title.
@MainActor @Suite struct AppShellSpanishTests {
    private func table() -> ShortcutTable {
        let suite = "app-shell-spanish-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        return ShortcutTable(defaults: defaults)
    }

    private func titles(_ menu: NSMenu, _ name: String) -> [String] {
        menu.items.first { $0.title == name }?.submenu?.items.filter { $0.isSeparatorItem == false }.map(\.title) ?? []
    }

    @Test func theDockMenuReadsInBothLanguages() {
        #expect(AppDelegate().dockMenu(bundle: spanish.bundle, locale: spanish.locale, offersScratch: false).items.map(\.title) == ["Nueva sesión", "Abrir ventana"])
        #expect(AppDelegate().dockMenu(bundle: english.bundle, locale: english.locale, offersScratch: false).items.map(\.title) == ["New Session", "Open Window"])
    }

    /// The Dock menu has the scratch item only while a host offers scratch sessions, after New session.
    @Test func theDockMenuHasNewScratchSessionOnlyWhereAHostOffersIt() {
        #expect(AppDelegate().dockMenu(bundle: spanish.bundle, locale: spanish.locale, offersScratch: true).items.map(\.title) == ["Nueva sesión", "Nueva sesión en borrador", "Abrir ventana"])
        #expect(AppDelegate().dockMenu(bundle: english.bundle, locale: english.locale, offersScratch: true).items.map(\.title) == ["New Session", "New Scratch Session", "Open Window"])
        #expect(AppDelegate().dockMenu(bundle: english.bundle, locale: english.locale, offersScratch: false).items.map(\.title) == ["New Session", "Open Window"])
    }

    @Test func theControlsOfTheStatusMenuReadInSpanish() {
        let menu = NSMenu()
        MenuControls(bundle: spanish.bundle, locale: spanish.locale).install(in: menu)
        #expect(menu.items.map(\.title) == ["Iniciar Fleet", "Seguir en marcha", "Pausar la admisión", "Comprobar GitHub ahora", "Detener Fleet"])
        let inEnglish = NSMenu()
        MenuControls(bundle: english.bundle, locale: english.locale).install(in: inEnglish)
        #expect(inEnglish.items.map(\.title) == ["Start Fleet", "Keep running", "Pause intake", "Check GitHub now", "Stop Fleet"])
    }

    @Test func theSleepRowAndItsSubmenuReadInSpanish() throws {
        let menu = NSMenu()
        KeepAwakeMenu(bundle: spanish.bundle, locale: spanish.locale).install(in: menu)
        let sleep = try #require(menu.items.first)
        #expect(sleep.submenu?.title == "Reposo")
        #expect(sleep.submenu?.items.filter { $0.isSeparatorItem == false }.map(\.title).suffix(2) == ["Mantener despierto durante", "Ajustes para mantener despierto…"])
    }

    @Test func theStatusMenuRowsOpenInTheLanguageOfTheApp() {
        let status = WindowController.shared
        let menu = NSMenu()
        status.addMenuItem(to: menu, bundle: spanish.bundle, locale: spanish.locale)
        status.addSettingsItem(to: menu, bundle: spanish.bundle, locale: spanish.locale)
        status.addAboutItem(to: menu, bundle: spanish.bundle, locale: spanish.locale)
        #expect(menu.items.map(\.title) == ["Abrir ventana", "Ajustes…", "Acerca de Carrier"])
    }

    // MARK: the groups of the status menu

    private func registry(terminals count: Int) -> [StandaloneTerminalSummary] {
        var registry = TerminalRegistry()
        for index in 0..<count { _ = registry.openTab(owner: .terminal(UUID()), spec: TerminalLaunchSpec(workingDirectory: "/existing/t\(index)", title: "T\(index)")) }
        return registry.standaloneTerminals()
    }

    private func waiting(_ count: Int) -> [SessionRow] {
        (0..<count).map { SessionRow(id: "s\($0)", title: "Session \($0)", workspace: "w", agent: "a", state: .waiting, updatedAt: Date(timeIntervalSince1970: 0), archived: false) }
    }

    private func entry(_ outcome: DictationOutcome) -> DictationEntry {
        DictationEntry(started: Date().addingTimeInterval(-300), text: "hello there", model: "m", transcription: 1, audio: 2, destination: "Notes", outcome: outcome)
    }

    /// The groups, rebuilt into a menu that has the anchor the Sleep row gives; what they are fed from is the test's own.
    private func groups(
        _ language: (bundle: Bundle, locale: Locale), waiting rows: [SessionRow] = [], hosts: [HostLabel] = [], muted: [String] = [], terminals: [StandaloneTerminalSummary] = [],
        entries: [DictationEntry] = [], keepsText: Bool = true
    ) -> [NSMenuItem] {
        let suite = "status-groups-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        let preferences = AppPreferences(defaults: defaults)
        preferences.dictationKeepText = keepsText
        for host in muted { preferences.setMuted(true, host: host, among: hosts) }
        let groups = StatusMenuGroups()
        (groups.bundle, groups.locale) = (language.bundle, language.locale)
        groups.terminals = { terminals }
        groups.offersScratch = { false }
        groups.entries = { entries }
        groups.preferences = { preferences }
        groups.react(toSessions: rows, hosts: hosts)
        let menu = NSMenu()
        let anchor = NSMenuItem(title: "anchor", action: nil, keyEquivalent: "")
        anchor.tag = StatusMenuGroups.anchorTag
        menu.addItem(anchor)
        groups.rebuild(menu)
        let items = menu.items.filter { $0.tag != StatusMenuGroups.anchorTag }
        #expect(items.first?.title == Copy.settingsPageCalls(bundle: language.bundle, locale: language.locale))
        // the Call group is the shared controller's
        return Array(items.drop { $0.isSeparatorItem == false })
    }

    private func titles(_ items: [NSMenuItem]) -> [String] { items.filter { $0.isSeparatorItem == false }.map(\.title) }

    @Test func aMutedHostsSessionsAreListedButNotCountedInTheHeader() {
        let hosts = [HostLabel(id: ServerChoice.thisMacID, name: "This Mac"), HostLabel(id: "studio", name: "Mac Studio")]
        var remote = waiting(2)
        for index in remote.indices { remote[index] = SessionRow(id: "r\(index)", host: "studio", title: "Remote \(index)", workspace: "w", agent: "a", state: .waiting, updatedAt: Date(timeIntervalSince1970: 0), archived: false) }
        let all = waiting(1) + remote
        #expect(titles(groups(english, waiting: all, hosts: hosts)).first == "Sessions · 3 need you")
        let muted = groups(english, waiting: all, hosts: hosts, muted: ["studio"])
        #expect(titles(muted).first == "Sessions · 1 need you", "only the unmuted hosts' waiting sessions count")
        #expect(titles(muted).filter { $0.hasPrefix("Remote") }.count == 2, "the list itself is unchanged: the muted host's sessions are still there")
        #expect(titles(groups(spanish, waiting: all, hosts: hosts, muted: ["studio"])).first == "Sesiones · 1 te necesita")
        #expect(titles(groups(english, waiting: all, hosts: hosts, muted: [ServerChoice.thisMacID])).first == "Sessions · 3 need you", "This Mac cannot be muted")
    }

    @Test func theHeadersOfTheGroupsReadInEnglishAsBefore() {
        #expect(titles(groups(english)).first == "Sessions" && titles(groups(english)).contains("Terminals"))
        #expect(titles(groups(english, waiting: waiting(1))).first == "Sessions · 1 need you")
        #expect(titles(groups(english, waiting: waiting(3))).first == "Sessions · 3 need you")
        #expect(titles(groups(english, terminals: registry(terminals: 2))).contains("Terminals · 2"))
    }

    /// A row with something at its right carries it in its title after three spaces, so a row is found by what its title starts with.
    private func row(_ items: [NSMenuItem], _ start: String) -> NSMenuItem? { items.first { $0.title.hasPrefix(start) } }

    @Test func theDictationRowsReadInEnglishAsBefore() throws {
        let items = groups(english, entries: [entry(.copied)])
        #expect(row(items, "Dictation")?.title == "Dictation" && row(items, "Dictate now") != nil)
        let last = try #require(row(items, "Copy last transcript"))
        #expect(last.title.hasSuffix("5 minutes ago"))
        #expect(row(items, "Last transcripts")?.submenu?.items.last?.title == "Open history…")
    }

    @Test func aDictationThatKeepsNoTextSaysSoInBothLanguages() throws {
        let es = try #require(row(groups(spanish, keepsText: false), "Copiar la última transcripción"))
        #expect(es.title.hasSuffix("el texto no se guarda"))
        let en = try #require(row(groups(english, keepsText: false), "Copy last transcript"))
        #expect(en.title.hasSuffix("text is not kept"))
    }
}
