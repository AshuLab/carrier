import Foundation
import Testing
@testable import CarrierCore

private let fixtures = testPaths().fixtures

private func load(_ name: String, _ change: (inout PanelSnapshot) -> Void = { _ in }) throws -> PanelSnapshot {
    var snapshot = try decodeSnapshot(Data(contentsOf: fixtures.appendingPathComponent(name)))
    snapshot.stopping = nil  // the golden one is stopping
    change(&snapshot)
    return snapshot
}

@Test func aRunningCarrierShowsUptimeNextCheckAndIntake() throws {
    let box = carrierBox(try load("snapshot.json") { $0.problem = nil; $0.paused = false }, bundle: english.bundle, locale: english.locale)
    #expect(box.title == "Fleet running")
    #expect(box.uptime == "up 1m")
    #expect(box.problem == nil)
    #expect(box.rows.first == .init(label: "Next check", value: "in 1m"))
    #expect(box.intake.value == "Active" && box.intake.actionTitle == "Pause" && box.intake.command == .pause)
}

@Test func noRateLimitNoRow() throws {
    let box = carrierBox(try load("snapshot.json") { $0.engine?.rateLimit = nil }, bundle: english.bundle, locale: english.locale)
    #expect(box.rows.map(\.label) == ["Next check"])
}

@Test func eachWatchedRepoShowsItsLastCheckAndAFailureShowsItsError() throws {
    let box = carrierBox(try load("snapshot.json"), bundle: english.bundle, locale: english.locale)
    #expect(box.repos == [
        .init(name: "acme/web", url: "github.com/acme/web", status: .paused, ok: true, lastCheck: "2s ago", error: nil),
        .init(name: "acme/api", url: "github.com/acme/api", status: .failing, ok: false, lastCheck: "2s ago", error: "GitHub answered 502"),
    ])
    #expect(carrierBox(try load("snapshot.json") { $0.paused = false }, bundle: english.bundle, locale: english.locale).repos.map(\.status) == [.watching, .failing])
    let fresh = carrierBox(try load("snapshot.json") { $0.watched?[0].lastCheckedAt = nil; $0.watched?[1].error = nil }, bundle: english.bundle, locale: english.locale)
    #expect(fresh.repos[0].lastCheck == "not checked yet")
    #expect(fresh.repos[1].error == "the last check failed")
}

@Test func anOlderEngineHasNoRateLimitNoRepoListAndStillCountsRepos() throws {
    let box = carrierBox(try load("snapshot-old-engine.json"), bundle: english.bundle, locale: english.locale)
    #expect(box.rows.map(\.label) == ["Next check"])
    #expect(box.repos.isEmpty)
    #expect(box.repoCount == 2)
}

@Test func theIntakeLinkSendsItsCommandToTheFixtureServer() throws {
    let server = try FixtureServer(fixtures: fixtures.path)
    defer { server.stop() }
    let box = carrierBox(try load("snapshot.json"), bundle: english.bundle, locale: english.locale)
    try send(box.intake.command, socketPath: server.socketPath)
}

@Test func theCarrierBoxSaysItsWordsInSpanish() throws {
    let box = carrierBox(try load("snapshot.json"), bundle: spanish.bundle, locale: spanish.locale)
    #expect(box.title == "Fleet en marcha")
    #expect(box.rows[0].label == "Próxima revisión")
    #expect(box.rows[1] == .init(label: "Límite de uso de GitHub (perfil orchestrator)", value: "4.812 / 5.000 · se restablece en 30s"))
    #expect(box.intake.value == "En pausa" && box.intake.actionTitle == "Reanudar")
    let active = carrierBox(try load("snapshot.json") { $0.paused = false }, bundle: spanish.bundle, locale: spanish.locale)
    #expect(active.intake.value == "Activa" && active.intake.actionTitle == "Pausar")
    #expect(carrierBox(try load("snapshot.json") { $0.engine?.rateLimit?.resetAt = 1 }, bundle: spanish.bundle, locale: spanish.locale).rows[1].value == "4.812 / 5.000 · restablecido")
    let fresh = carrierBox(try load("snapshot.json") { $0.watched?[0].lastCheckedAt = nil; $0.watched?[1].error = nil }, bundle: spanish.bundle, locale: spanish.locale)
    #expect(fresh.repos[0].lastCheck == "aún sin revisar" && fresh.repos[1].error == "la última revisión falló")
}
