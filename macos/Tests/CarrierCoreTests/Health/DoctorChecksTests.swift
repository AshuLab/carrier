import Foundation
import Testing
@testable import CarrierCore

// The engine's setup in the Health tab: the checks `listDoctorChecks` gives, what a host that does not answer or refuses comes to, and when the store asks.

private let sample = #"[{"name":"config","status":"ok"},{"name":"gh","status":"warn","detail":"old","fix":"brew upgrade gh"},{"name":"labels","status":"fail","detail":"missing","fix":"carrier init"}]"#

private func checks(_ json: String) -> [DoctorCheck] {
    do { return try JSONDecoder().decode([DoctorCheck].self, from: Data(json.utf8)) } catch { fatalError("\(error)") }
}

private func state(_ json: String) -> DoctorState { .checks(checks(json)) }

@MainActor private func doctor(_ result: Result<[DoctorCheck], Error>, delay: Int = 0) -> (ServerReadsHost, DoctorStore) {
    let host = ServerReadsHost()
    host.doctor = result
    host.delay = delay
    return (host, DoctorStore(host: host))
}

@MainActor @Test func theHostsChecksBecomeTheStatesChecks() async {
    let (host, store) = doctor(.success(checks(sample)))
    await store.check(configExists: true, bundle: english.bundle, locale: english.locale)
    #expect(store.state == .checks([
        .init(name: "config", status: .ok), .init(name: "gh", status: .warn, detail: "old", fix: "brew upgrade gh"),
        .init(name: "labels", status: .fail, detail: "missing", fix: "carrier init"),
    ]))
    #expect(host.asked("listDoctorChecks") == 1)
}

@Test func theNewFieldsOfARepoCheckDecodeAndAnOutputWithoutThemStillDoes() {
    let with = #"[{"name":"forge agent a can mint a token for o/r","status":"fail","detail":"x","repo":"o/r","profiles":["a","b"]}]"#
    #expect(state(with) == .checks([.init(name: "forge agent a can mint a token for o/r", status: .fail, detail: "x", repo: "o/r", profiles: ["a", "b"])]))
    // `sample` has no `repo`, no `profiles`
    #expect(checks(sample).allSatisfy { $0.repo == nil && $0.profiles == nil })
}

@MainActor @Test func aHostThatDoesNotAnswerIsUnknownWithTheReasonAndNeverAPass() async {
    let refusals: [Error] = [ControlError.closed, ControlError.timeout, ControlError.remote(Refusal(code: "doctor.timedOut", text: "The doctor did not finish in 120 seconds and was stopped")), CocoaError(.fileReadUnknown)]
    for error in refusals {
        let (_, store) = doctor(.failure(error))
        await store.check(configExists: true, bundle: english.bundle, locale: english.locale)
        guard case .unknown(let reason) = store.state else { Issue.record("not unknown: \(error)"); continue }
        #expect(reason.isEmpty == false)
    }
    let (_, none) = doctor(.failure(ControlError.closed))
    await none.check(configExists: true, bundle: english.bundle, locale: english.locale)
    #expect(none.state == .unknown("The sessions service is not answering"))
    let (_, empty) = doctor(.success([]))
    await empty.check(configExists: true, bundle: english.bundle, locale: english.locale)
    #expect(empty.state == .unknown("carrier doctor printed no checks"))
}

@MainActor @Test func aHostThatDoesNotAnswerSaysWhyInSpanish() async {
    let (_, none) = doctor(.failure(ControlError.closed))
    await none.check(configExists: true, bundle: spanish.bundle, locale: spanish.locale)
    #expect(none.state == .unknown("El servicio de sesiones no responde"))
}

@MainActor @Test func aConfigTheEngineRefusesComesBackWithTheDoctorsReason() async {
    let words = "Invalid config /tmp/engine.json:\n  repos.0.agents.reviewer.effort: Invalid option: expected one of \"low\""
    let (_, store) = doctor(.failure(ControlError.remote(Refusal(code: "doctor.configInvalid", text: words))))
    await store.check(configExists: true, bundle: english.bundle, locale: english.locale)
    #expect(store.state == .refused(words))
    // a host with no engine.json is not a refusal of the config: it is a doctor with nothing to check
    let (_, notSetUp) = doctor(.failure(ControlError.remote(Refusal(code: "doctor.notSetUp", text: "Carrier is not set up on this host, so there is nothing to check"))))
    await notSetUp.check(configExists: true, bundle: english.bundle, locale: english.locale)
    #expect(notSetUp.state == .unknown("Carrier is not set up on this host, so there is nothing to check"))
    let page = repoChecks(repo: "o/r", roles: [], doctor: .refused("Invalid config: boom"))
    #expect(page.note == "Carrier refuses the config: Invalid config: boom")
}

@Test func theAppWaitsLongerForTheDoctorThanTheHostDoes() {
    // the host stops its doctor at 120 seconds and says so; the app reads that, so it waits past it
    #expect(doctorWait > 120)
}

@MainActor @Test func theStoreAsksTheDoctorOnlyWithAConfigAndOnceAtATime() async {
    let (host, store) = doctor(.success(checks(sample)), delay: 50)
    await store.check(configExists: false, bundle: english.bundle, locale: english.locale)
    #expect(store.state == .idle && host.asked("listDoctorChecks") == 0)

    async let first: Void = store.check(configExists: true, bundle: english.bundle, locale: english.locale)
    try? await Task.sleep(for: .milliseconds(10))
    #expect(store.state == .running)
    await store.check(configExists: true, bundle: english.bundle, locale: english.locale)
    await first
    #expect(host.asked("listDoctorChecks") == 1)
    if case .checks(let checks) = store.state { #expect(checks.count == 3) } else { Issue.record("no checks") }

    await store.check(configExists: true, bundle: english.bundle, locale: english.locale)
    #expect(host.asked("listDoctorChecks") == 2)
}

@MainActor @Test func theDoctorIsAskedOnlyWhenAskedForOnOpeningThePageAndOnCheckAgain() async {
    let (host, store) = doctor(.success(checks(sample)))
    try? await Task.sleep(for: .milliseconds(30))
    #expect(host.asked("listDoctorChecks") == 0 && store.state == .idle)
    await store.check(configExists: true, bundle: english.bundle, locale: english.locale)
    try? await Task.sleep(for: .milliseconds(30))
    #expect(host.asked("listDoctorChecks") == 1)
    await store.check(configExists: true, bundle: english.bundle, locale: english.locale)
    #expect(host.asked("listDoctorChecks") == 2)
}

@Test func theHealthRowOfTheSidebarCountsFailedChecksAndNothingElse() {
    // `sample` has one ok, one warn and one fail: a warning is not a failure
    #expect(state(sample).failedCount == 1)
    #expect(state(#"[{"name":"a","status":"ok"},{"name":"b","status":"warn"}]"#).failedCount == 0)
    // a doctor that gave no answer, or has not run, marks nothing
    for unmarked: DoctorState in [.idle, .running, .unknown("boom"), .refused("Invalid config")] { #expect(unmarked.failedCount == 0) }
    #expect(Copy.healthSidebarFailedChecks(count: 1, bundle: english.bundle, locale: english.locale) == "1 check failed")
    #expect(Copy.healthSidebarFailedChecks(count: 3, bundle: english.bundle, locale: english.locale) == "3 checks failed")
    #expect(Copy.healthSidebarFailedChecks(count: 3, bundle: spanish.bundle, locale: spanish.locale) == "Fallaron 3 comprobaciones")
}

@Test func theFixturesDoctorMarksTheHealthRowForARepoThatIsNotAProject() throws {
    // the repos of engine.json that are not projects of projects.json fail "<repo> is a project": the host's doctor answers on its own, so the row is marked with the engine stopped too
    let path = testPaths().fixtures.appendingPathComponent("doctor.json")
    let doctor = state(String(decoding: try Data(contentsOf: path), as: UTF8.self))
    guard case .checks(let checks) = doctor else { Issue.record("the golden doctor output was not read"); return }
    #expect(checks.contains { $0.name == "acme/api is a project" && $0.status == .fail })
    #expect(checks.contains { $0.name == "acme/web is a project" && $0.status == .ok })
    #expect(doctor.failedCount == checks.filter { $0.status == .fail }.count && doctor.failedCount > 0)
    // with nothing else missing the badge is that count; what Carrier is missing is added to it
    #expect(doctor.healthBadge(missing: 0) == doctor.failedCount)
    #expect(doctor.healthBadge(missing: 2) == doctor.failedCount + 2)
}

@Test func theHealthRowBadgeAndTooltipFollowTheDoctor() throws {
    let failing = state(sample)
    #expect(failing.healthBadge(missing: 0) == 1 && failing.healthBadge(missing: 2) == 3)
    #expect(failing.healthRowHelp(detail: "Health detail", bundle: english.bundle, locale: english.locale) == "1 check failed")
    #expect(failing.healthRowHelp(detail: "Health detail", bundle: spanish.bundle, locale: spanish.locale) == "Falló 1 comprobación")
    // nothing failed, or no answer: the badge is what is missing and the tooltip the page's own detail
    for quiet: DoctorState in [.idle, .running, .unknown("boom"), .refused("Invalid config"), state(#"[{"name":"a","status":"warn"}]"#)] {
        #expect(quiet.healthBadge(missing: 2) == 2)
        #expect(quiet.healthRowHelp(detail: "Health detail", bundle: english.bundle, locale: english.locale) == "Health detail")
    }
}
