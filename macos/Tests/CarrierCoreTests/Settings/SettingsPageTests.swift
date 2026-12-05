import Foundation
import Testing
@testable import CarrierCore

@Test func theAppGroupHasNoHeadingAndHoldsWhatIsSharedAndWhatIsOfTheMac() {
    #expect(SettingsPage.Group.app.heading(bundle: english.bundle, locale: english.locale) == nil)
    #expect(SettingsPage.pages(in: .app) == [.general, .providers, .appearance, .notifications, .keybindings, .dictation, .keepAwake])
    #expect(SettingsPage.terminal.icon == .terminal && SettingsPage.terminal.detail(bundle: english.bundle, locale: english.locale) == "Theme, font, cursor, padding and shell behavior")
    #expect(SettingsPage.dictation.icon == .microphone && SettingsPage.dictation.detail(bundle: english.bundle, locale: english.locale) == "Speak instead of typing")
}

@Test func theWorkspaceGroupHoldsChatSessionsProjectsSidebarAndTerminal() {
    #expect(SettingsPage.Group.workspace.heading(bundle: english.bundle, locale: english.locale) == "Workspace")
    #expect(SettingsPage.pages(in: .workspace) == [.chat, .sessions, .projects, .sidebar, .terminal])
    #expect(SettingsPage.sessions.group == .workspace)
    #expect(SettingsPage.sessions.detail(bundle: english.bundle, locale: english.locale) == "How sessions start and age out")
}

@Test func theCarrierGroupHoldsRolesIdentitiesWatchingAndBehavior() {
    #expect(SettingsPage.Group.carrier.heading(bundle: english.bundle, locale: english.locale) == "Carrier")
    #expect(SettingsPage.pages(in: .carrier) == [.roles, .identities, .watching, .behavior])
    #expect(SettingsPage.identities.title(bundle: english.bundle, locale: english.locale) == "Identities" && SettingsPage.identities.rawValue == "identities" && SettingsPage.identities.icon == .user)
    #expect(SettingsPage.identities.detail(bundle: english.bundle, locale: english.locale) == "The GitHub accounts roles sign as, and where each can sign")
    #expect(SettingsPage.behavior.detail(bundle: english.bundle, locale: english.locale) == "How Carrier runs epics")
    #expect(SettingsPage.roles.title(bundle: english.bundle, locale: english.locale) == "Roles" && SettingsPage.roles.rawValue == "roles")
    #expect(SettingsPage.roles.detail(bundle: english.bundle, locale: english.locale) == "Who works on an epic and where it goes when its tokens run out")
}

@Test func theSystemGroupHoldsServersEngineHealthPermissionsAndAboutAtTheFoot() {
    #expect(SettingsPage.Group.system.heading(bundle: english.bundle, locale: english.locale) == "System")
    #expect(SettingsPage.pages(in: .system) == [.servers, .engine, .health, .permissions, .about])
    #expect(SettingsPage.servers.rawValue == "servers" && SettingsPage.servers.icon == .server)
    #expect(SettingsPage.servers.title(bundle: english.bundle, locale: english.locale) == "Remote Hosts")
    #expect(SettingsPage.servers.title(bundle: spanish.bundle, locale: spanish.locale) == "Servidores remotos")
    #expect(SettingsPage.servers.detail(bundle: english.bundle, locale: english.locale) == "The servers of other Macs this app can use")
    #expect(SettingsPage.servers.detail(bundle: spanish.bundle, locale: spanish.locale) == "Los servidores de otras Macs que la app puede usar")
    #expect(SettingsPage.engine.detail(bundle: english.bundle, locale: english.locale) == "How the app runs Carrier")
    #expect(SettingsPage.allCases.last == .about)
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
    #expect(SettingsPage.Group.allCases == [.server, .app, .workspace, .carrier, .system])
    #expect(SettingsPage.Group.allCases.map { $0.heading(bundle: english.bundle, locale: english.locale) } == [nil, nil, "Workspace", "Carrier", "System"])
    #expect(SettingsPage.allCases == SettingsPage.Group.allCases.flatMap { SettingsPage.pages(in: $0) })
    #expect(SettingsPage.allCases.count == 22)
    #expect(SettingsPage.allCases.allSatisfy { !$0.detail(bundle: english.bundle, locale: english.locale).isEmpty })
    // Projects sits between Sessions and Sidebar, with an icon the set already has
    let workspace = SettingsPage.pages(in: .workspace)
    #expect(workspace.firstIndex(of: .projects) == workspace.firstIndex(of: .sessions)! + 1 && workspace.firstIndex(of: .sidebar) == workspace.firstIndex(of: .projects)! + 1)
    #expect(SettingsPage.projects.icon == .folder)
}

@Test func thePagesOfSettingsThatAreSettingsFormsAreTheOnesMadeOfSimpleRows() {
    #expect(SettingsPage.allCases.filter(\.usesForm) == [.server, .general, .providers, .appearance, .notifications, .keybindings, .dictation, .keepAwake, .chat, .sessions, .sidebar, .terminal, .roles, .identities, .watching, .behavior, .servers, .engine, .permissions, .about])
}

@Test func theLongPagesAreAColumnAndTheListsAndTablesTakeTheWidth() {
    #expect(SettingsPage.allCases.filter { !$0.isColumn } == [.projects, .health])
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
