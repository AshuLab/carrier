import Foundation
import Testing

// Settings configure the server of This Mac and the app has no server in use there (docs/adr/server/0080). The behavior is tested in `CarrierCoreTests/Settings/ThisMacSettingsTests` with the objects the app builds;
// what builds them, and so what no view can be seen to do, is read from the source here: no Settings page, no Health page and no store of theirs asks the server in use or builds a client with the default
// address, and the starter of the sessions service does not look at which server is in use.

private func code(_ relative: String) throws -> String {
    let file = testPaths().sources.appendingPathComponent("Carrier").appendingPathComponent(relative)
    return try String(contentsOf: file, encoding: .utf8)
}

/// What names the server in use, or builds a client that goes to it without being told where.
private let inUseMarkers = ["inUse", "inUseId", "ServerRegistry.shared.active", "activeIsLocal", "SessionsClient()", "EngineConfigSender()", "ProjectsModel.shared", "ModelCatalog.shared"]

@Test func noFileOfTheSettingsPagesOrOfHealthNamesTheServerInUse() throws {
    let root = testPaths().sources.appendingPathComponent("Carrier/Features")
    let files = try swiftFiles(under: root.appendingPathComponent("Settings"), minimum: 50) + swiftFiles(under: root.appendingPathComponent("Health"), minimum: 3)
    // the Remote Hosts page lists the registry's hosts and picks none; the dev gallery has no host of its own
    for file in files {
        let text = try String(contentsOf: file, encoding: .utf8)
        for marker in inUseMarkers where text.contains(marker) {
            Issue.record("\(file.lastPathComponent) holds `\(marker)`: a Settings page is This Mac's server's and reads no default host")
        }
    }
}

@Test func theStoresAndSendersOfTheSettingsPagesAreBuiltFromThisMacsConnection() throws {
    let health = try code("App/AppHealth.swift")
    #expect(health.contains("ProvidersStore(host: HostConnections.shared.thisMac.client.launching(config: .app))"))
    #expect(health.contains("HealthStore(host: HostConnections.shared.thisMac.client)"))
    #expect(health.contains("func settingsHost() -> SessionsClient { HostConnections.shared.thisMac.client }"))
    #expect(health.contains("hostIsThisMac") == false)
    // the one default-address client left is the New session draft's health, which goes with the draft's host
    #expect(health.components(separatedBy: "SessionsClient()").count == 2 && health.contains("static let draft = HealthStore(host: SessionsClient())"))
    #expect(try code("Platform/EngineConfigSender+App.swift").contains("HostConnections.shared.thisMacConfigSender(launcher: .app)"))
    #expect(try code("Features/Sessions/SessionsTab.swift").contains("HostConnections.shared.thisMac.client.launching(config: .app)"))
    #expect(try code("Features/Projects/ProjectsTab.swift").contains("static let thisMac = ProjectsModel("))
    #expect(try code("Features/Settings/Watching/WatchingTab.swift").contains("ProjectsModel.thisMac"))
}

@Test func theSessionsServiceOfThisMacIsStartedWhicheverServerTheAppLooksAt() throws {
    let text = try code("Features/Lifecycle/SessionsHostStarter.swift")
    let start = try #require(text.range(of: "private func run(alertWhenMissing"))
    let end = try #require(text.range(of: "private func checkRemote"))
    let body = String(text[start.lowerBound..<end.lowerBound])
    #expect(body.contains("activeIsLocal") == false && body.contains("ServerRegistry") == false && body.contains("checkRemote") == false, "the open-time check and Start look after This Mac and nothing else")
    // `ensureRunning` is the New session draft's, which still goes to the server in use: a remote one is only asked whether it answers
    let ensure = try #require(text.range(of: "func ensureRunning"))
    #expect(text[ensure.lowerBound..<start.lowerBound].contains("guard ServerRegistry.shared.activeIsLocal else { return checkRemote(done: done) }"))
    #expect(text.contains("func checkAtOpen(done: @escaping (Bool) -> Void = { _ in }) { run(alertWhenMissing: false, done: done) }"))
    #expect(text.contains("func startThisMac(done: @escaping (Bool) -> Void) { run(alertWhenMissing: true, done: done) }"))
}

@Test func editingOrRemovingAHostOnlyTouchesItsOwnConnection() throws {
    for name in ["Features/Settings/ServersTab.swift", "Features/Settings/HostSheet.swift"] {
        let text = try code(name)
        for marker in ["wasInUse", "changedServer", "serversInUseFooter", "refreshSessions", "checkAtOpen"] { #expect(text.contains(marker) == false, "\(name) holds `\(marker)`") }
    }
}
