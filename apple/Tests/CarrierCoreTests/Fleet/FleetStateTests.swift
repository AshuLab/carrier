import Foundation
import Testing

@testable import CarrierCore

// Where Fleet stands: the file's state, the engine's and what is missing, and the badge word of each, which is the Carrier card's.

private func running(busy: Int = 0, problem: String? = nil, paused: Bool = false) -> ConnectionState {
    .running(PanelSnapshot(now: 0, slots: .init(busy: busy, total: 3), queue: [], epics: [], startedAt: 0, repos: 1, nextCheckAt: nil, problem: problem, paused: paused, done: []))
}

private let file = settings(#"{"repos":[{"name":"acme/web"}],"profiles":{"gh":{"kind":"gh"}},"agents":{"author":{"profile":"gh"},"reviewer":{"profile":"gh"}}}"#)
private let noRepos = settings(#"{"repos":[],"profiles":{"gh":{"kind":"gh"}},"agents":{"author":{"profile":"gh"}}}"#)

private func state(_ connection: ConnectionState?, _ config: FleetConfig, login: String? = "diego", setupRead: Bool = true, existed: Bool = false, tools: [String] = []) -> FleetState {
    var found = facts(login: login, config: config)
    found.setupRead = setupRead
    return FleetState(connection: connection, facts: found, configExisted: existed, missingTools: tools)
}

@Test func noFileIsNotSetWhateverTheEngineSays() {
    #expect(state(.stopped, .notSet) == .notSet && state(nil, .notSet) == .notSet && state(running(), .notSet) == .notSet)
}

@Test func aFileTheEngineWouldNotLoadIsInvalidWhateverTheEngineSays() {
    #expect(state(.stopped, .invalid) == .invalid && state(running(), .invalid) == .invalid)
}

@Test func aStoppedEngineIsReadyWhenNothingIsInItsWayAndSaysWhatIsMissingOtherwise() {
    #expect(state(.stopped, .set(file)) == .stoppedReady && state(.stopped, .set(file)).canStart)
    #expect(state(.stopped, .set(noRepos)) == .stoppedMissing([.repos]))
    #expect(state(.stopped, .set(file), tools: ["node"]) == .stoppedMissing([.tool("node")]))
    #expect(state(.stopped, .set(noRepos), tools: ["carrier"]) == .stoppedMissing([.repos, .tool("carrier")]))
    #expect(state(.stopped, .set(file)) != .stoppedMissing([]) && state(.stopped, .set(noRepos)).canStart == false)
}

@Test func aRoleThatSignsAsTheLoginTheHostDoesNotHaveIsMissingAnIdentityOnlyWhenTheHostSaidSo() {
    #expect(state(.stopped, .set(file), login: nil) == .stoppedMissing([.identity]))
    #expect(state(.stopped, .set(file), login: nil, setupRead: false) == .stoppedReady)
    let bot = settings(#"{"repos":[{"name":"a/b"}],"profiles":{"nova":{"kind":"forge","agent":"nova"}},"agents":{"author":{"profile":"nova"},"reviewer":{"profile":"nova"}}}"#)
    #expect(state(.stopped, .set(bot)) == .stoppedMissing([.identity]))
    var found = facts(bots: ["nova"], config: .set(bot))
    found.setupRead = true
    #expect(FleetState(connection: .stopped, facts: found) == .stoppedReady)
}

@Test func anEngineThatAnswersIsRunningUnlessItHasAProblemOrTheAppCannotReadIt() {
    #expect(state(running(), .set(file)) == .running && state(running(busy: 2), .set(file)) == .running && state(running(paused: true), .set(file)) == .running)
    #expect(state(running(problem: "GitHub is not answering"), .set(file)) == .attention)
    #expect(state(.incompatible(update: nil), .set(file)) == .attention)
    // it runs, so there is a file even when the host did not say
    #expect(state(running(), .unknown) == .running)
}

@Test func whenTheHostDoesNotAnswerTheLastAnswerStandsForWhetherThereIsAFile() {
    #expect(state(.stopped, .unknown) == .notSet)
    #expect(state(.stopped, .unknown, existed: true) == .stoppedReady)
    #expect(state(.stopped, .unknown, existed: true, tools: ["node"]) == .stoppedMissing([.tool("node")]))
}

@Test func theConfigIsReadFromWhatTheHostAnswered() throws {
    let read = try JSONDecoder().decode(EngineConfigRead.self, from: Data(#"{"rev":"r","exists":false,"config":{}}"#.utf8))
    #expect(FleetConfig(read: .value(read)) == .notSet && FleetConfig(read: .unasked) == .unknown)
    #expect(FleetConfig(read: .failed(Refusal(code: "config.problem", text: "bad"))) == .invalid)
    #expect(FleetConfig(read: .failed(.hostNotAnswering)) == .unknown)
    #expect(FleetConfig(read: .value(engineRead(#"{"repos":[]}"#))) == .set(settings(#"{"repos":[]}"#)))
}

@Test func theBadgeIsTheCarrierCardsWordForHowTheEngineRuns() {
    func badge(_ state: FleetState, _ connection: ConnectionState?) -> String { state.badge(connection, bundle: english.bundle, locale: english.locale) }
    #expect(badge(.notSet, .stopped) == "Stopped" && badge(.stoppedReady, .stopped) == "Stopped" && badge(.stoppedMissing([.repos]), .stopped) == "Stopped")
    #expect(badge(.running, running(busy: 1)) == "Running" && badge(.running, running()) == "Idle" && badge(.running, running(paused: true)) == "Paused")
    #expect(badge(.attention, running(problem: "x")) == "Problem" && badge(.invalid, .stopped) == "Problem" && badge(.attention, .incompatible(update: nil)) == "Problem")
    // the app has not heard from the engine yet
    #expect(badge(.stoppedReady, nil) == "Connecting")
    #expect(FleetState.running.badge(running(busy: 1), bundle: spanish.bundle, locale: spanish.locale) == carrierCardState(running(busy: 1)).title(bundle: spanish.bundle, locale: spanish.locale))
}
