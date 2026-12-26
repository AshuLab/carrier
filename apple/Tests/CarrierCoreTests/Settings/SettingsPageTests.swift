import Foundation
import Testing
@testable import CarrierCore

@Test func onlyADevelopmentBuildFindsTheCallsPage() {
    #expect(SettingsPage.listed(devBuild: false) == SettingsPage.allCases.filter { [.calls, .audio].contains($0) == false } && SettingsPage.listed(devBuild: true) == SettingsPage.allCases)
    // the tests run as a release does
    #expect(settingsIndex.contains { $0.page == .calls || $0.page == .audio } == false)
}

@Test func theWorkAndFleetGroupsHoldWhatTheServerOfThisMacConfigures() {
    #expect(SettingsPage.Group.work.heading(bundle: english.bundle, locale: english.locale) == "Work")
    #expect(SettingsPage.Group.work.heading(bundle: spanish.bundle, locale: spanish.locale) == "Trabajo")
    #expect(SettingsPage.Group.fleet.heading(bundle: english.bundle, locale: english.locale) == "Fleet")
    #expect(SettingsPage.Group.fleet.heading(bundle: spanish.bundle, locale: spanish.locale) == "Fleet")
    #expect(SettingsPage.pages(in: .work) == [.providers, .sessions, .projects])
    #expect(SettingsPage.pages(in: .fleet) == [.watching, .roles, .identities, .behavior])
    #expect(SettingsPage.sessions.detail(bundle: english.bundle, locale: english.locale) == "New sessions, sleep and cleanup")
    #expect(SettingsPage.identities.title(bundle: english.bundle, locale: english.locale) == "Identities" && SettingsPage.identities.rawValue == "identities" && SettingsPage.identities.icon == .user)
    #expect(SettingsPage.identities.detail(bundle: english.bundle, locale: english.locale) == "The GitHub accounts roles sign as, and which role uses each")
    #expect(SettingsPage.behavior.detail(bundle: english.bundle, locale: english.locale) == "How Fleet runs epics, and its logs")
    #expect(SettingsPage.roles.title(bundle: english.bundle, locale: english.locale) == "Roles" && SettingsPage.roles.rawValue == "roles")
    #expect(SettingsPage.roles.detail(bundle: english.bundle, locale: english.locale) == "Who works on an epic and where it goes when its tokens run out")
    #expect(SettingsPage(stored: "engine") == .general)
}

@Test func theDividerSeparatesTheServersSideFromTheAppsAndRemoteHostsIsOnTheServers() {
    let above = SettingsPage.Group.allCases.prefix { $0.isServerSide }
    #expect(Array(above) == [.server, .hosts, .work, .fleet])
    #expect(SettingsPage.Group.allCases.drop { $0.isServerSide }.allSatisfy { $0.isServerSide == false })
    let serverSide = SettingsPage.allCases.filter { $0.group.isServerSide }
    #expect(serverSide == [.server, .servers, .providers, .sessions, .projects, .watching, .roles, .identities, .behavior])
    #expect(SettingsPage.allCases.filter { $0.group.isServerSide == false } == [.general, .appearance, .notifications, .keybindings, .audio, .dictation, .calls, .keepAwake, .chat, .sidebar, .terminal, .permissions, .about])
}

@Test func thePagesOfSettingsThatAreSettingsFormsAreTheOnesMadeOfSimpleRows() {
    #expect(SettingsPage.allCases.filter(\.usesForm) == [.server, .servers, .providers, .sessions, .watching, .roles, .identities, .behavior, .general, .appearance, .notifications, .keybindings, .audio, .dictation, .calls, .keepAwake, .chat, .sidebar, .terminal, .permissions, .about])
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
