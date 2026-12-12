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

@Test func aScriptRunsUnderNodeWithSessionsHost() throws {
    let command = try #require(startSessionsHostCommand(settings: complete, carrier: "/work/carrier/main.ts", environment: ["HOME": "/h", "PATH": "/usr/bin"], home: "/h"))
    #expect(command.program == "/n/bin/node")
    #expect(command.arguments == ["/work/carrier/main.ts", "sessions-host"])
}

@Test func theHostGetsTheEnginePathTheFolderAndKeepsTheRestOfTheEnvironment() throws {
    let command = try #require(startSessionsHostCommand(settings: complete, carrier: homebrew, environment: ["HOME": "/h", "PATH": "/usr/bin"], home: "/h"))
    #expect(command.environment["PATH"] == "/n/bin:/usr/bin:/bin:" + homebrewBin)
    #expect(command.environment["HOME"] == "/h")
    #expect(command.environment["CARRIER_HOME"] == "/h/.carrier")
}

@Test func theHostsLogAndSocketLiveUnderTheFoldersSessionsFolder() throws {
    let command = try #require(startSessionsHostCommand(settings: complete, carrier: homebrew, environment: [:], home: "/h"))
    #expect(command.processDir == "/h/.carrier/sessions")
    #expect(command.logsDir == "/h/.carrier/sessions/logs")
    #expect(command.logPath == "/h/.carrier/sessions/logs/app-start.log")
    #expect(command.socketPath == "/h/.carrier/sessions/state/sessions.sock")
}

@Test func carrierHomeInTheEnvironmentMovesTheFolder() throws {
    let command = try #require(startSessionsHostCommand(settings: complete, carrier: homebrew, environment: ["CARRIER_HOME": "/scratch"], home: "/h"))
    #expect(command.environment["CARRIER_HOME"] == "/scratch")
    #expect(command.logPath == "/scratch/sessions/logs/app-start.log")
    #expect(command.socketPath == "/scratch/sessions/state/sessions.sock")
}

@Test func withoutCarrierThereIsNoHostCommandAndOnlyItIsNamed() {
    #expect(startSessionsHostCommand(settings: complete, carrier: nil, environment: [:], home: "/h") == nil)
    #expect(startMissing(complete, carrier: nil) == ["carrier"])
}

@Test func aScriptWithoutNodeNeedsNodeButABinaryDoesNot() {
    #expect(startSessionsHostCommand(settings: SetupSettings(), carrier: "/work/main.ts", environment: [:], home: "/h") == nil)
    #expect(startMissing(SetupSettings(), carrier: "/work/main.js") == ["node"])
    #expect(startMissing(SetupSettings(), carrier: homebrew).isEmpty)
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

@Test func opening_saysNothingAboutWhatIsMissingWhenThereIsNothingToStart() {
    #expect(sessionsHostAtOpen(settings: complete, carrier: nil, hostAnswers: true, startRunning: false, fixture: false, startAllowed: true) == .leave)
    #expect(sessionsHostAtOpen(settings: complete, carrier: nil, hostAnswers: false, startRunning: false, fixture: true, startAllowed: true) == .leave)
}

@Test func theFailureTextNamesTheHost() {
    #expect(startFailureText(.exited(1), name: "The sessions service", bundle: english.bundle, locale: english.locale).hasPrefix("The sessions service exited with code 1"))
}
