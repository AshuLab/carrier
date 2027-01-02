import Foundation
import Testing
@testable import CarrierCore

private let complete = SetupSettings(node: "/n/bin/node", path: "/usr/bin:/n/bin:/bin")
private let homebrew = "/opt/homebrew/bin/carrier"

@Test func theEngineStartNeedsNodeOnlyForAScript() {
    let noNode = SetupSettings(path: "/usr/bin")
    #expect(startMissing(noNode, carrier: "/work/main.ts") == ["node"])
    #expect(startCommand(settings: noNode, carrier: "/work/main.ts", environment: [:], home: "/h") == nil)
    #expect(startMissing(noNode, carrier: homebrew).isEmpty)
}

@Test func fifteenSecondsWithoutTheSocketFailsWhileTheProcessRuns() {
    #expect(startOutcome(exitCode: nil, socketAnswered: false, elapsed: 15) == .failed(.noSocket))
    #expect(startOutcome(exitCode: nil, socketAnswered: false, elapsed: 40) == .failed(.noSocket))
}

@Test func theFailureTextsSayWhatHappenedInSpanish() {
    #expect(startFailureText(.exited(2), bundle: spanish.bundle, locale: spanish.locale) == "Carrier salió con el código 2 antes de abrir su socket de control.")
    #expect(startFailureText(.noSocket, name: "El servicio de sesiones", bundle: spanish.bundle, locale: spanish.locale) == "El servicio de sesiones no abrió su socket de control en 15 segundos. Puede que siga en marcha.")
}

@Test func theTailOfTheLogIsItsLastLinesAndAnErrorCarrierPrintedIsInIt() {
    let log = (1...50).map { "line \($0)" }.joined(separator: "\n") + "\nconfig invalid: github.token is required\n\n"
    #expect(logTail(Data(log.utf8), lines: 3, bundle: english.bundle, locale: english.locale) == "line 49\nline 50\nconfig invalid: github.token is required")
}

@Test func noConfigMeansANoticeWithNoActionAndItsAbsenceMeansNone() throws {
    let notice = try #require(engineNotConfiguredNotice(configExists: false, bundle: english.bundle, locale: english.locale))
    #expect(notice == "The engine is not configured: there is no engine.json in the Carrier folder.")
    #expect(engineNotConfiguredNotice(configExists: false, bundle: spanish.bundle, locale: spanish.locale) == "El motor no está configurado: no hay engine.json en la carpeta de Carrier.")
    #expect(engineNotConfiguredNotice(configExists: true, bundle: english.bundle, locale: english.locale) == nil)
}

@Test func openingTheAppStartsCarrierOnlyWhenEveryConditionHolds() throws {
    let running = ConnectionState.running(try decodeSnapshot(Data(contentsOf: testPaths().fixtures.appendingPathComponent("snapshot.json"))))
    func decide(enabled: Bool = true, first: ConnectionState = .stopped, ready: Bool = true, fixture: Bool = false, tried: Bool = false, asked: Bool = false) -> Bool {
        shouldStartOnOpen(enabled: enabled, firstState: first, startReady: ready, fixture: fixture, alreadyTried: tried, askedByAddress: asked)
    }
    #expect(decide())
    #expect(decide(enabled: false) == false)
    #expect(decide(first: running) == false)
    #expect(decide(first: .incompatible(update: nil)) == false)
    #expect(decide(ready: false) == false)
    #expect(decide(fixture: true) == false)
    #expect(decide(tried: true) == false)
    // any web page can open an address, and the launch it causes must not set agents to work
    #expect(decide(asked: true) == false)
}

@Test func aToolNodeCouldNotSpawnIsNamedFromTheLog() {
    #expect(missingTool(in: "carrier failed to start: gh failed: spawn agent-forge ENOENT") == "agent-forge")
    #expect(missingTool(in: "Error: spawn gh ENOENT\n    at ChildProcess._handle.onexit") == "gh")
    #expect(missingTool(in: "config invalid: github.token is required") == nil)
    #expect(missingTool(in: "spawn /a/b ENOENT") == nil)
    #expect(missingTool(in: "") == nil)
}

@Test func theShellsNewAnswerReplacesWhatItFoundAndNeverRemovesWhatItDidNot() {
    let ran = SetupSettings(node: "/n/node", path: "/usr/bin")
    #expect(redetected(ran, with: Detection(node: "/n/node", path: "/usr/bin:/p/bin")) == SetupSettings(node: "/n/node", path: "/usr/bin:/p/bin"))
    #expect(redetected(ran, with: Detection(node: "/m/node", path: "/x")) == SetupSettings(node: "/m/node", path: "/x"))
    // a partial answer keeps the value that worked
    #expect(redetected(ran, with: Detection(node: nil, path: "/x")) == SetupSettings(node: "/n/node", path: "/x"))
    #expect(redetected(ran, with: Detection()) == ran)
}

@Test func onlyAScriptCarrierCarriesTheNodeTheAppFoundSoALauncherCanRefuseAnOldOne() throws {
    let engine = try #require(startCommand(settings: complete, carrier: "/work/carrier/src/terminal/cli/main.ts", environment: [:], home: "/h"))
    #expect(engine.node == "/n/bin/node")
    let host = try #require(startSessionsHostCommand(settings: complete, carrier: "/work/carrier/src/terminal/cli/main.ts", environment: [:], home: "/h"))
    #expect(host.node == "/n/bin/node")
    // Homebrew's carrier is the executable too (ADR 0108): an old node on the PATH must not stop it
    let homebrew = try #require(startCommand(settings: complete, carrier: "/opt/homebrew/bin/carrier", environment: [:], home: "/h"))
    #expect(homebrew.node == nil)
    let homebrewHost = try #require(startSessionsHostCommand(settings: complete, carrier: "/opt/homebrew/bin/carrier", environment: [:], home: "/h"))
    #expect(homebrewHost.node == nil)
}
