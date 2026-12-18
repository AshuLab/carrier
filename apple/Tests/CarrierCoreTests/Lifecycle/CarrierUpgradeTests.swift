import Testing
@testable import CarrierCore

/// A fake `brew`: each command gets the next outcome, and the commands it was asked to run are kept.
private final class FakeBrew {
    var outcomes: [BrewOutcome]
    var ran: [BrewCommand] = []
    init(_ outcomes: [BrewOutcome]) { self.outcomes = outcomes }
    func run(_ command: BrewCommand) -> BrewOutcome {
        ran.append(command)
        return outcomes.isEmpty ? .done : outcomes.removeFirst()
    }
}

@Test func anOlderCarrierRunsTheUpdateThenTheUpgradeWithNoAsk() {
    let brew = FakeBrew([.done, .done])
    #expect(upgradeCarrier(installed: "0.1.0", app: "0.1.4", brew: brew.run, bundle: english.bundle, locale: english.locale) == .upgraded)
    #expect(brew.ran.map(\.arguments) == [["update"], ["upgrade", "--formula", "ashulab/tap/carrier"]])
    #expect(brew.ran.last?.environment == ["HOMEBREW_NO_ASK": "1"])
}

@Test func anEqualNewerOrUnreadableCarrierRunsNothingAndSaysNothing() {
    for installed in ["0.1.4", "0.2.0", "", "unknown"] {
        let brew = FakeBrew([])
        #expect(upgradeCarrier(installed: installed, app: "0.1.4", brew: brew.run, bundle: english.bundle, locale: english.locale) == .notNeeded)
        #expect(brew.ran.isEmpty)
    }
    let brew = FakeBrew([])
    #expect(upgradeCarrier(installed: "0.1.0", app: "unknown", brew: brew.run, bundle: english.bundle, locale: english.locale) == .notNeeded)
    #expect(brew.ran.isEmpty)
}

@Test func onlyAFailedEngineUpdateCanBeTriedAgainAndItCarriesItsNotice() {
    let notice = SessionsHostNotice(title: "Carrier could not be updated", line: "`brew update` failed")
    #expect(EngineUpdateState.failed(notice).canRetry && EngineUpdateState.failed(notice).notice == notice)
    for state in [EngineUpdateState.unknown, .inApp, .running, .upToDate, .updated] { #expect(state.canRetry == false && state.notice == nil) }
}

@Test func eachStateOfTheEngineUpdateHasItsOwnLine() {
    let lines = [EngineUpdateState.unknown, .inApp, .running, .upToDate, .updated, .failed(SessionsHostNotice(title: "t", line: "l"))].map { $0.line(bundle: english.bundle, locale: english.locale) }
    #expect(Set(lines).count == 6)
    #expect(EngineUpdateState.inApp.line(bundle: english.bundle, locale: english.locale) == "Comes with this app and updates with it")
    #expect(EngineUpdateState.running.line(bundle: english.bundle, locale: english.locale) == "Updating Carrier…")
}

@Test func theUpgradeFailuresAndTheEngineUpdateLinesAreSaidInSpanish() {
    guard case .failed(let notice) = upgradeCarrier(installed: "0.1.0", app: "0.1.4", brew: FakeBrew([.done, .failed("pinned")]).run, bundle: spanish.bundle, locale: spanish.locale) else {
        Issue.record("expected a notice"); return
    }
    #expect(notice.title == "No se pudo actualizar Carrier")
    #expect(notice.line == "`brew upgrade` falló, así que la app conservó el Carrier que tiene:\npinned")
    guard case .failed(let missing) = upgradeCarrier(installed: "0.1.0", app: "0.1.4", brew: FakeBrew([.brewMissing]).run, bundle: spanish.bundle, locale: spanish.locale) else {
        Issue.record("expected a notice"); return
    }
    #expect(missing.line == "No se encontró Homebrew en \(brewPath). La app conservó el Carrier que tiene.")
    let lines = [EngineUpdateState.unknown, .inApp, .running, .upToDate, .updated, .failed(notice)].map { $0.line(bundle: spanish.bundle, locale: spanish.locale) }
    #expect(lines == ["La app lo actualiza solo cuando Carrier viene de Homebrew", "Viene con esta app y se actualiza con ella", "Actualizando Carrier…", "Al día", "Actualizado", "No se pudo actualizar"])
}
