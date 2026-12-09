import Foundation
import Testing

@testable import CarrierCore

// The Health section of a remote host's View sheet (docs/macos/settings-servers.md): that host's doctor, asked only on a press, drawn as the Health page draws it, and gone with the sheet.

private let appFixture = testPaths().root.appendingPathComponent("macos/AppFixture").path

private func check(_ name: String, _ status: DoctorCheck.Status) -> DoctorCheck { DoctorCheck(name: name, status: status) }

private final class Readers: @unchecked Sendable {
    private let lock = NSLock()
    private var links: [ServiceAddress: SessionsLink] = [:]
    func link(for address: ServiceAddress) -> SessionsLink {
        lock.withLock {
            if let known = links[address] { return known }
            let made = SessionsLink(address: address, pace: { 0.02 }, looking: { true }, safety: { _ in 20 }, log: { _ in })
            links[address] = made
            return made
        }
    }
}

@MainActor @Test func eachFixtureHostAnswersItsOwnChecksAndOneWithNoEngineJsonSaysSo() async throws {
    let plan = try FixtureHosts.Plan(fixtures: appFixture)
    let registry = ServerRegistry(
        file: StateFile(fileURL: URL(fileURLWithPath: NSTemporaryDirectory() + "carrier-host-health-\(UUID().uuidString)/servers.json"), label: "servers"), tokens: MemoryTokenStore(),
        places: { CarrierPlaces(folder: NSTemporaryDirectory()) })
    let fixtureHosts = try FixtureHosts(plan: plan, registry: registry, down: false, reading: false)
    let readers = Readers()
    let hosts = HostConnections(registry: registry, links: { readers.link(for: $0) })
    defer { hosts.stop(); fixtureHosts.stop() }
    func store(_ name: String) throws -> DoctorStore {
        let connection = try #require(hosts.connections.first { $0.name == name })
        return try #require(hosts.doctor(for: connection.id))
    }
    let (studio, box, copy) = (try store("Mac Studio"), try store("build-box"), try store("Mac (Tailscale)"))
    #expect(studio.state == .idle && box.state == .idle)
    await studio.check(configExists: true, bundle: english.bundle, locale: english.locale)
    await box.check(configExists: true, bundle: english.bundle, locale: english.locale)
    await copy.check(configExists: true, bundle: english.bundle, locale: english.locale)
    guard case .checks(let studioChecks) = studio.state, case .checks(let boxChecks) = box.state else { Issue.record("both answered"); return }
    #expect(studioChecks.filter { $0.status == .fail }.isEmpty && studioChecks.filter { $0.status == .warn }.count == 1)
    #expect(boxChecks.filter { $0.status == .fail }.count == 2)
    #expect(studio.state.summary(bundle: english.bundle, locale: english.locale) == "1 check warns")
    #expect(box.state.summary(bundle: english.bundle, locale: english.locale) == "2 checks failed")
    #expect(copy.state == .unknown("Carrier is not set up on this host, so there is nothing to check"))
    // a store is made each time and starts idle: nothing of the last sheet is kept
    #expect(try store("Mac Studio").state == .idle)
}

@MainActor @Test func theStoreOfAHostThatIsGoneIsNil() {
    #expect(HostConnections.shared.doctor(for: UUID().uuidString) == nil)
}

@Test func theSummaryCountsFailedThenWarnedThenSaysAllPassed() {
    let ok = check("a", .ok), warn = check("b", .warn), fail = check("c", .fail)
    func said(_ checks: [DoctorCheck], _ language: (bundle: Bundle, locale: Locale)) -> String? { DoctorState.checks(checks).summary(bundle: language.bundle, locale: language.locale) }
    #expect(said([ok, warn, fail, fail], english) == "2 checks failed")
    #expect(said([ok, fail], english) == "1 check failed")
    #expect(said([ok, warn, warn], english) == "2 checks warn")
    #expect(said([ok, ok, ok], english) == "All 3 checks passed")
    #expect(said([ok], english) == "The check passed")
    #expect(said([ok, warn, fail, fail], spanish) == "Fallaron 2 comprobaciones")
    #expect(said([ok, warn], spanish) == "1 comprobación con aviso")
    #expect(said([ok, ok, ok], spanish) == "Pasaron las 3 comprobaciones")
    for state in [DoctorState.idle, .running, .unknown("x"), .refused("y")] { #expect(state.summary(bundle: english.bundle, locale: english.locale) == nil) }
}

@MainActor @Test func twoHostsKeepTheirOwnChecksAndEachStateHasItsWords() async {
    let (a, b) = (ServerReadsHost(), ServerReadsHost())
    a.doctor = .success([check("git installed", .ok)])
    b.doctor = .success([check("git installed", .fail)])
    let (one, two) = (DoctorStore(host: a), DoctorStore(host: b))
    await one.check(configExists: true, bundle: english.bundle, locale: english.locale)
    await two.check(configExists: true, bundle: english.bundle, locale: english.locale)
    #expect(one.state.failedCount == 0 && two.state.failedCount == 1)
    #expect(a.asked("listDoctorChecks") == 1 && b.asked("listDoctorChecks") == 1)

    func section(_ error: Error) async -> HealthSection {
        let host = ServerReadsHost()
        host.doctor = .failure(error)
        let store = DoctorStore(host: host)
        await store.check(configExists: true, bundle: english.bundle, locale: english.locale)
        return setupSection(store.state, configExists: true, bundle: english.bundle, locale: english.locale)
    }
    // the host does not answer, has no engine.json, refuses the config, or stopped its doctor: one grey row with its words, never a pass
    #expect(await section(ControlError.closed).rows.map(\.detail) == ["Could not check: The sessions service is not answering"])
    #expect(await section(ControlError.remote(Refusal(code: "doctor.notSetUp", text: "Carrier is not set up on this host, so there is nothing to check"))).rows.map(\.detail) == ["Could not check: Carrier is not set up on this host, so there is nothing to check"])
    #expect(await section(ControlError.remote(Refusal(code: "doctor.configInvalid", text: "Invalid config: boom"))).rows.map(\.detail) == ["Carrier refuses the config: Invalid config: boom"])
    #expect(await section(ControlError.remote(Refusal(code: "doctor.timedOut", text: "The doctor did not finish in 120 seconds and was stopped"))).rows.map(\.detail) == ["Could not check: The doctor did not finish in 120 seconds and was stopped"])
    #expect(await section(ControlError.remote(Refusal(code: "doctor.timedOut", text: "x"))).rows.allSatisfy { $0.mark == .neutral })
    // not asked yet and running are lines, not rows
    #expect(setupSection(.idle, configExists: true, bundle: english.bundle, locale: english.locale).note == "Not checked yet.")
    #expect(setupSection(.running, configExists: true, bundle: english.bundle, locale: english.locale).note == "Running carrier doctor…")
    // the fix is text: the row carries it and no tool to press
    let failing = DoctorState.checks([DoctorCheck(name: "labels", status: .fail, detail: "missing", fix: "carrier init")])
    let rows = setupSection(failing, configExists: true, bundle: english.bundle, locale: english.locale).rows
    #expect(rows.first?.fix == "carrier init" && rows.allSatisfy { $0.tool == nil })
    #expect(doctorWait > 120)
}
