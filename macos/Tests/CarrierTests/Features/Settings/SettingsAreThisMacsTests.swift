import Foundation
import Testing

// Settings configure the server of This Mac and the app has no server in use there (docs/adr/server/0080). The behavior is tested in `CarrierCoreTests/Settings/ThisMacSettingsTests` with the objects the app builds;
// what builds them, and so what no view can be seen to do, is read from the source here: no Settings page and no store of theirs asks the server in use or builds a client with the default
// address, and the starter of the sessions service does not look at which server is in use.

private func code(_ relative: String) throws -> String {
    let file = testPaths().sources.appendingPathComponent("Carrier").appendingPathComponent(relative)
    return try String(contentsOf: file, encoding: .utf8)
}

/// What names the server in use, or builds a client that goes to it without being told where.
private let inUseMarkers = ["inUse", "inUseId", "ServerRegistry.shared.active", "activeIsLocal", "SessionsClient()", "EngineConfigSender()", "ProjectsModel.shared", "ModelCatalog.shared"]

@Test func noFileOfTheSettingsPagesNamesTheServerInUse() throws {
    let root = testPaths().sources.appendingPathComponent("Carrier/Features")
    let files = try swiftFiles(under: root.appendingPathComponent("Settings"), minimum: 50)
    // the Remote Hosts page lists the registry's hosts and picks none; the dev gallery has no host of its own
    for file in files {
        let text = try String(contentsOf: file, encoding: .utf8)
        for marker in inUseMarkers where text.contains(marker) {
            Issue.record("\(file.lastPathComponent) holds `\(marker)`: a Settings page is This Mac's server's and reads no default host")
        }
    }
}

@Test func theStoresAndSendersOfTheSettingsPagesAreBuiltFromThisMacsConnection() throws {
    let stores = try code("App/ThisMacStores.swift")
    #expect(stores.contains("ProvidersStore(host: HostConnections.shared.thisMac.client.launching(config: .app))"))
    #expect(stores.contains("HealthStore(host: HostConnections.shared.thisMac.client)"))
    #expect(stores.contains("func settingsHost() -> SessionsClient { HostConnections.shared.thisMac.client }"))
    #expect(stores.contains("hostIsThisMac") == false)
    // no client is built with a default address: the draft's health is the draft's own host's (`draftHealth(of:)`), This Mac's store for This Mac
    #expect(stores.contains("SessionsClient()") == false && stores.contains("static let draft") == false)
    #expect(stores.contains("static func draftHealth(of host: String) -> HealthStore?"))
    #expect(try code("Platform/EngineConfigSender+App.swift").contains("HostConnections.shared.thisMacConfigSender(launcher: .app)"))
    #expect(try code("Features/Sessions/SessionsTab.swift").contains("HostConnections.shared.thisMac.client.launching(config: .app)"))
    #expect(try code("Features/Projects/ProjectsHostsModel.swift").contains("static let thisMac = ProjectsModel("))
    #expect(try code("Features/Settings/Watching/WatchingTab.swift").contains("ProjectsModel.thisMac"))
}

@Test func theSessionsServiceOfThisMacIsStartedWhicheverHostIsOnScreen() throws {
    let text = try code("Features/Lifecycle/SessionsHostStarter.swift")
    let start = try #require(text.range(of: "private func run(alertWhenMissing"))
    let end = try #require(text.range(of: "private func checkRemote"))
    let body = String(text[start.lowerBound..<end.lowerBound])
    #expect(body.contains("activeIsLocal") == false && body.contains("ServerRegistry") == false && body.contains("checkRemote") == false, "the open-time check and Start look after This Mac and nothing else")
    // `ensureRunning` is the New session draft's and names the draft's host: This Mac's service is started, another host is only asked whether it answers
    let ensure = try #require(text.range(of: "func ensureRunning"))
    #expect(text[ensure.lowerBound..<start.lowerBound].contains("guard host == ServerChoice.thisMacID else { return checkRemote(host, done: done) }"))
    #expect(text.contains("run(alertWhenMissing: false, alertOnFailure: true, startAllowed: AppPreferences().value(Preference.serverStartOnOpen), done: done)"))
    #expect(text.contains("run(alertWhenMissing: false, alertOnFailure: false, startAllowed: AppPreferences().value(Preference.serverStartOnOpen), done: done)"))
    #expect(text.contains("func startThisMac(done: @escaping (Bool) -> Void) { run(alertWhenMissing: true, alertOnFailure: true, startAllowed: true, done: done) }"))
}

@Test func editingOrRemovingAHostOnlyTouchesItsOwnConnection() throws {
    for name in ["Features/Settings/ServersTab.swift", "Features/Settings/HostSheet.swift"] {
        let text = try code(name)
        for marker in ["wasInUse", "changedServer", "serversInUseFooter", "refreshSessions", "checkAtOpen"] { #expect(text.contains(marker) == false, "\(name) holds `\(marker)`") }
    }
}
