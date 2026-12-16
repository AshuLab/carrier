import Testing
@testable import CarrierCore

private let complete = SetupSettings(
    node: "/n/bin/node", path: "/usr/bin:/n/bin:/bin"
)

private let homebrew = homebrewCarrier

@Test func aBinaryRunsItselfWithSessionsHostAndNoNode() throws {
    let command = try #require(startSessionsHostCommand(settings: SetupSettings(path: "/usr/bin"), carrier: homebrew, environment: ["HOME": "/h", "PATH": "/usr/bin"], home: "/h"))
    #expect(command.program == homebrew)
    #expect(command.arguments == ["sessions-host"])
}

@Test func withoutCarrierThereIsNoHostCommandAndOnlyItIsNamed() {
    #expect(startSessionsHostCommand(settings: complete, carrier: nil, environment: [:], home: "/h") == nil)
    #expect(startMissing(complete, carrier: nil) == ["carrier"])
}

@Test func opening_startsTheHostOnlyWhenNothingAnswersOrRunsAndCarrierIsKnown() {
    func decide(answers: Bool = false, running: Bool = false, fixture: Bool = false, carrier: String? = homebrew, allowed: Bool = true) -> SessionsHostAtOpen {
        sessionsHostAtOpen(settings: complete, carrier: carrier, hostAnswers: answers, startRunning: running, fixture: fixture, startAllowed: allowed)
    }
    #expect(decide() == .start)
    // "Start this Mac's server when the app opens" off: opening only asks, and says nothing of what is missing either
    #expect(decide(allowed: false) == .leave)
    #expect(decide(carrier: nil, allowed: false) == .leave)
    #expect(decide(answers: true) == .leave)
    #expect(decide(running: true) == .leave)
    #expect(decide(fixture: true) == .leave)
    #expect(decide(carrier: nil) == .missing(["carrier"]))
}

