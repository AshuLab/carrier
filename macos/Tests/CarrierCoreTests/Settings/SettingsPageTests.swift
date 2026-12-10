import Foundation
import Testing
@testable import CarrierCore

@Test func theWorkAndAutomationGroupsHoldWhatTheServerOfThisMacConfigures() {
    #expect(SettingsPage.Group.work.heading(bundle: english.bundle, locale: english.locale) == "Work")
    #expect(SettingsPage.Group.work.heading(bundle: spanish.bundle, locale: spanish.locale) == "Trabajo")
    #expect(SettingsPage.Group.automation.heading(bundle: english.bundle, locale: english.locale) == "Automation")
    #expect(SettingsPage.Group.automation.heading(bundle: spanish.bundle, locale: spanish.locale) == "Automatización")
    #expect(SettingsPage.pages(in: .work) == [.providers, .sessions, .projects])
    #expect(SettingsPage.pages(in: .automation) == [.watching, .roles, .identities, .behavior, .engine])
    #expect(SettingsPage.sessions.detail(bundle: english.bundle, locale: english.locale) == "How sessions start and age out")
    #expect(SettingsPage.identities.title(bundle: english.bundle, locale: english.locale) == "Identities" && SettingsPage.identities.rawValue == "identities" && SettingsPage.identities.icon == .user)
    #expect(SettingsPage.identities.detail(bundle: english.bundle, locale: english.locale) == "The GitHub accounts roles sign as, and where each can sign")
    #expect(SettingsPage.behavior.detail(bundle: english.bundle, locale: english.locale) == "How Carrier runs epics")
    #expect(SettingsPage.roles.title(bundle: english.bundle, locale: english.locale) == "Roles" && SettingsPage.roles.rawValue == "roles")
    #expect(SettingsPage.roles.detail(bundle: english.bundle, locale: english.locale) == "Who works on an epic and where it goes when its tokens run out")
    #expect(SettingsPage.engine.detail(bundle: english.bundle, locale: english.locale) == "The engine's GitHub identity, folder and logs")
}

@Test func remoteHostsAndHealthAreAloneWithNoHeadingOnTheServersSide() {
    #expect(SettingsPage.pages(in: .hosts) == [.servers] && SettingsPage.pages(in: .health) == [.health])
    #expect(SettingsPage.Group.hosts.heading(bundle: english.bundle, locale: english.locale) == nil && SettingsPage.Group.health.heading(bundle: english.bundle, locale: english.locale) == nil)
    #expect(SettingsPage.servers.rawValue == "servers" && SettingsPage.servers.icon == .server)
    #expect(SettingsPage.servers.title(bundle: english.bundle, locale: english.locale) == "Remote Hosts")
    #expect(SettingsPage.servers.title(bundle: spanish.bundle, locale: spanish.locale) == "Servidores remotos")
    #expect(SettingsPage.servers.detail(bundle: english.bundle, locale: english.locale) == "The servers of other Macs this app can use")
    #expect(SettingsPage.servers.detail(bundle: spanish.bundle, locale: spanish.locale) == "Los servidores de otras Macs que la app puede usar")
}

@Test func theAppsSideHoldsWhatTheAppItselfChoosesAndEndsWithPermissionsAndAbout() {
    #expect(SettingsPage.Group.app.heading(bundle: english.bundle, locale: english.locale) == nil)
    #expect(SettingsPage.pages(in: .app) == [.general, .appearance, .notifications, .keybindings, .dictation, .keepAwake])
    #expect(SettingsPage.Group.workspace.heading(bundle: english.bundle, locale: english.locale) == "Workspace")
    #expect(SettingsPage.Group.workspace.heading(bundle: spanish.bundle, locale: spanish.locale) == "Espacio de trabajo")
    #expect(SettingsPage.pages(in: .workspace) == [.chat, .sidebar, .terminal])
    #expect(SettingsPage.Group.system.heading(bundle: english.bundle, locale: english.locale) == "System")
    #expect(SettingsPage.Group.system.heading(bundle: spanish.bundle, locale: spanish.locale) == "Sistema")
    #expect(SettingsPage.pages(in: .system) == [.permissions, .about])
    #expect(SettingsPage.terminal.icon == .terminal && SettingsPage.terminal.detail(bundle: english.bundle, locale: english.locale) == "Theme, font, cursor, padding and shell behavior")
    #expect(SettingsPage.dictation.icon == .microphone && SettingsPage.dictation.detail(bundle: english.bundle, locale: english.locale) == "Speak instead of typing")
    #expect(SettingsPage.allCases.last == .about)
}

@Test func theDividerSeparatesTheServersSideFromTheAppsAndRemoteHostsAndHealthAreOnTheServers() {
    let above = SettingsPage.Group.allCases.prefix { $0.isServerSide }
    #expect(Array(above) == [.server, .hosts, .work, .automation, .health])
    #expect(SettingsPage.Group.allCases.drop { $0.isServerSide }.allSatisfy { $0.isServerSide == false })
    let serverSide = SettingsPage.allCases.filter { $0.group.isServerSide }
    #expect(serverSide == [.server, .servers, .providers, .sessions, .projects, .watching, .roles, .identities, .behavior, .engine, .health])
    #expect(SettingsPage.allCases.filter { $0.group.isServerSide == false } == [.general, .appearance, .notifications, .keybindings, .dictation, .keepAwake, .chat, .sidebar, .terminal, .permissions, .about])
}

@Test func theServerIsTheFirstRowOfTheSidebarAloneInAGroupWithNoHeading() {
    #expect(SettingsPage.allCases.first == .server && SettingsPage.pages(in: .server) == [.server] && SettingsPage.server.group == .server)
    #expect(SettingsPage.server.rawValue == "server" && SettingsPage.server.icon == .server)
    #expect(SettingsPage.server.title(bundle: english.bundle, locale: english.locale) == "Server")
    #expect(SettingsPage.server.title(bundle: spanish.bundle, locale: spanish.locale) == "Servidor")
    #expect(SettingsPage.server.detail(bundle: english.bundle, locale: english.locale) == "Carrier on this Mac")
    #expect(SettingsPage.server.usesForm && SettingsPage.server.isColumn)
}

@Test func theSidebarListsEveryPageOnceInTheOrderOfItsGroups() {
    #expect(SettingsPage.Group.allCases == [.server, .hosts, .work, .automation, .health, .app, .workspace, .system])
    #expect(SettingsPage.Group.allCases.map { $0.heading(bundle: english.bundle, locale: english.locale) } == [nil, nil, "Work", "Automation", nil, nil, "Workspace", "System"])
    #expect(SettingsPage.allCases == SettingsPage.Group.allCases.flatMap { SettingsPage.pages(in: $0) })
    #expect(SettingsPage.allCases.count == 22)
    #expect(SettingsPage.allCases.allSatisfy { !$0.detail(bundle: english.bundle, locale: english.locale).isEmpty })
    // Projects sits right after Sessions, with an icon the set already has
    let work = SettingsPage.pages(in: .work)
    #expect(work.firstIndex(of: .projects) == work.firstIndex(of: .sessions)! + 1)
    #expect(SettingsPage.projects.icon == .folder)
}

@Test func thePagesOfSettingsThatAreSettingsFormsAreTheOnesMadeOfSimpleRows() {
    #expect(SettingsPage.allCases.filter(\.usesForm) == [.server, .servers, .providers, .sessions, .watching, .roles, .identities, .behavior, .engine, .general, .appearance, .notifications, .keybindings, .dictation, .keepAwake, .chat, .sidebar, .terminal, .permissions, .about])
}

@Test func theLongPagesAreAColumnAndTheListsAndTablesTakeTheWidth() {
    #expect(SettingsPage.allCases.filter { !$0.isColumn } == [.health])
}

@Test func theLastSettingsPageIsSavedByItsIdentifierAndAnEarlierBuildsTitleStillOpensIt() {
    let suite = "last-settings-page-\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suite)!
    defer { defaults.removePersistentDomain(forName: suite) }
    let preferences = AppPreferences(defaults: defaults)
    // nothing stored yet opens General
    #expect(preferences.lastSettingsPage == .general)
    // an identifier is what is stored, and it opens its page
    preferences.lastSettingsPage = .keepAwake
    #expect(defaults.string(forKey: "settingsLastPage") == "keep-awake" && preferences.lastSettingsPage == .keepAwake)
    // an earlier build stored the page's English title: it still opens its page
    defaults.set("Keep awake", forKey: "settingsLastPage")
    #expect(preferences.lastSettingsPage == .keepAwake)
    defaults.set("Watching", forKey: "settingsLastPage")
    #expect(preferences.lastSettingsPage == .watching)
    // the Agents page of an earlier build, by identifier or by title, opens General: that page is Roles now
    defaults.set("agents", forKey: "settingsLastPage")
    #expect(preferences.lastSettingsPage == .general)
    defaults.set("Agents", forKey: "settingsLastPage")
    #expect(preferences.lastSettingsPage == .general)
    // anything else opens General
    defaults.set("Not a page", forKey: "settingsLastPage")
    #expect(preferences.lastSettingsPage == .general)
    for page in SettingsPage.allCases { #expect(SettingsPage(stored: page.rawValue) == page && SettingsPage(stored: page.title(bundle: english.bundle, locale: english.locale)) == page) }
}
