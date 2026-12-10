import Foundation
import Testing
@testable import CarrierCore

// Starting Carrier through `ProcessRunner`: what the model asks the platform for and what it makes of the answer, with a fake runner and a fake socket.

private struct Scratch {
    let folder = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("launcher-\(UUID().uuidString)")
    init() throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    func command(path: String = "/usr/bin", node: String? = nil) -> StartCommand {
        StartCommand(
            program: "/opt/carrier", arguments: ["start"], environment: ["PATH": path], processDir: folder.appendingPathComponent("engine").path,
            logPath: folder.appendingPathComponent("engine/logs/app-start.log").path, socketPath: folder.appendingPathComponent("control.sock").path, node: node)
    }
}

private final class FakeSocket: HostSocket, @unchecked Sendable {
    private let lock = NSLock()
    private var open: Bool
    private(set) var asked: [String] = []
    init(open: Bool) { self.open = open }
    func open(_ now: Bool) { lock.withLock { open = now } }
    func answers(at path: String) -> Bool { lock.withLock { asked.append(path); return open } }
    func hello(at path: String) -> HostHello { .nobody }
}

private func launcher(_ runner: FakeProcessRunner, _ socket: FakeSocket) -> CarrierLauncher {
    CarrierLauncher(runner: runner, socket: socket, poll: .milliseconds(1))
}

private final class Kept: @unchecked Sendable { var settings = SetupSettings(node: "/n/node", path: "/old") }

private func retry(_ kept: Kept, scratch: Scratch) -> StartRetry {
    StartRetry(settings: { kept.settings }, command: { scratch.command(path: $0.path) }, save: { kept.settings = $0 })
}

@Test func aStartDoesNotBeginWithoutEngineJsonOrWithoutACommand() async throws {
    let scratch = try Scratch()
    let runner = FakeProcessRunner(spawns: [.init(exitCode: nil)])
    // the server says whether it has an engine.json (`getEngineConfig`'s `exists`); the launcher takes that and reads no file
    let start = CarrierStart(launcher: launcher(runner, FakeSocket(open: true)))
    #expect(await start.start(scratch.command(), configExists: false) == .notStarted)
    #expect(await start.start(nil, configExists: true) == .notStarted)
    #expect(runner.spawned.isEmpty)
}

@Test func aStartWhileAnotherIsUnderWayDoesNothingAndTheFirstGoesOn() async throws {
    let scratch = try Scratch()
    let runner = FakeProcessRunner(spawns: [.init(exitCode: nil)])
    let socket = FakeSocket(open: false)
    let start = CarrierStart(launcher: launcher(runner, socket))
    let first = Task { await start.start(scratch.command(), configExists: true) }
    while runner.spawned.isEmpty { try await Task.sleep(for: .milliseconds(1)) }
    #expect(start.starting)
    #expect(await start.start(scratch.command(), configExists: true) == .notStarted)
    socket.open(true)
    #expect(await first.value == .up)
    #expect(runner.spawned.count == 1 && start.starting == false)
}

@Test func aStartSpawnsTheCommandAndGoesUpWhenTheSocketAnswers() async throws {
    let scratch = try Scratch()
    let runner = FakeProcessRunner(spawns: [.init(exitCode: nil)])
    let socket = FakeSocket(open: true)
    let result = await launcher(runner, socket).launch(scratch.command())
    #expect(result == nil)
    let spawn = try #require(runner.spawned.first)
    #expect(spawn.command == ProcessCommand(program: "/opt/carrier", arguments: ["start"], environment: ["PATH": "/usr/bin"]) && spawn.log == scratch.command().logPath)
    #expect(socket.asked == [scratch.command().socketPath])
    var isFolder: ObjCBool = false
    #expect(FileManager.default.fileExists(atPath: scratch.command().logsDir, isDirectory: &isFolder) && isFolder.boolValue)
}

@Test func anExitBeforeTheSocketOpensIsAFailureWithTheEndOfTheLog() async throws {
    let scratch = try Scratch()
    let log = (1...40).map { "line \($0)" }.joined(separator: "\n")
    let runner = FakeProcessRunner(spawns: [.init(exitCode: 3, log: log)])
    let failure = try #require(await launcher(runner, FakeSocket(open: false)).launch(scratch.command(), bundle: english.bundle, locale: english.locale))
    #expect(failure.reason == "Carrier exited with code 3 before it opened its control socket.")
    #expect(failure.tail.hasPrefix("line 11") && failure.tail.hasSuffix("line 40"))
    #expect(runner.shellAsked == 0)
}

@Test func aSocketThatAnswersWinsOverAnExit() async throws {
    let scratch = try Scratch()
    let runner = FakeProcessRunner(spawns: [.init(exitCode: 0)])
    #expect(await launcher(runner, FakeSocket(open: true)).launch(scratch.command()) == nil)
}

@Test func aProgramThatCannotBeStartedIsAFailure() async throws {
    struct Refused: Error {}
    final class Refusing: ProcessRunner, @unchecked Sendable {
        func run(_ command: ProcessCommand) async throws -> ProcessResult { throw Refused() }
        func spawnDetached(_ command: ProcessCommand, log: String) throws -> any SpawnedProcess { throw Refused() }
        func detectShell() async -> Detection? { nil }
    }
    let scratch = try Scratch()
    let failure = try #require(await CarrierLauncher(runner: Refusing(), socket: FakeSocket(open: false), poll: .milliseconds(1)).launch(scratch.command(), name: "The sessions service", bundle: english.bundle, locale: english.locale))
    #expect(failure.reason.hasPrefix("The sessions service could not be started:") && failure.tail == "(the start log is empty)")
}

@Test func aMissingToolAsksTheShellAgainAndStartsOnceMoreWithTheCommandItMakes() async throws {
    let scratch = try Scratch()
    let runner = FakeProcessRunner(
        spawns: [.init(exitCode: 1, log: "Error: spawn agent-forge ENOENT"), .init(exitCode: nil)], detection: Detection(node: nil, path: "/new"))
    let socket = FakeSocket(open: false)
    let kept = Kept()
    // the second spawn is the one that comes up
    let attempt = Task { await launcher(runner, socket).launch(scratch.command(path: "/old"), retry: retry(kept, scratch: scratch)) }
    while runner.spawned.count < 2 { try await Task.sleep(for: .milliseconds(1)) }
    socket.open(true)
    #expect(await attempt.value == nil)
    #expect(runner.shellAsked == 1 && runner.spawned[1].command.environment == ["PATH": "/new"])
    #expect(kept.settings == SetupSettings(node: "/n/node", path: "/new"))
}

@Test func aMissingToolIsNotTriedAgainWhenTheShellGivesTheSameCommand() async throws {
    let scratch = try Scratch()
    let runner = FakeProcessRunner(spawns: [.init(exitCode: 1, log: "spawn agent-forge ENOENT")], detection: Detection(node: nil, path: "/old"))
    let failure = try #require(await launcher(runner, FakeSocket(open: false)).launch(scratch.command(path: "/old"), retry: retry(Kept(), scratch: scratch), bundle: english.bundle, locale: english.locale))
    #expect(runner.spawned.count == 1 && runner.shellAsked == 1)
    #expect(failure.reason.hasSuffix("agent-forge is not on the PATH of your shell either, which was read again just now. Install it, or add its folder to the PATH of your shell, and start again."))
}

@Test func aMissingToolWithAShellThatDoesNotAnswerSaysSoAndStartsNothingMore() async throws {
    let scratch = try Scratch()
    let runner = FakeProcessRunner(spawns: [.init(exitCode: 1, log: "spawn agent-forge ENOENT")], detection: nil)
    let failure = try #require(await launcher(runner, FakeSocket(open: false)).launch(scratch.command(), retry: retry(Kept(), scratch: scratch), bundle: english.bundle, locale: english.locale))
    #expect(runner.spawned.count == 1 && failure.reason.hasSuffix(toolNotFoundText("agent-forge", shellAnswered: false, bundle: english.bundle, locale: english.locale)))
}

@Test func aMissingToolIsNotRetriedWithoutAWayToBuildAnotherCommand() async throws {
    let scratch = try Scratch()
    let runner = FakeProcessRunner(spawns: [.init(exitCode: 1, log: "spawn agent-forge ENOENT")], detection: Detection(path: "/new"))
    let failure = await launcher(runner, FakeSocket(open: false)).launch(scratch.command(), name: "The sessions service", bundle: english.bundle, locale: english.locale)
    #expect(failure?.reason == "The sessions service exited with code 1 before it opened its control socket." && runner.shellAsked == 0 && runner.spawned.count == 1)
}

@Test func aFailedStartSaysItsReasonInSpanish() async throws {
    let scratch = try Scratch()
    let runner = FakeProcessRunner(spawns: [.init(exitCode: 3)])
    let failure = try #require(await launcher(runner, FakeSocket(open: false)).launch(scratch.command(), name: "El servicio de sesiones", bundle: spanish.bundle, locale: spanish.locale))
    #expect(failure.reason == "El servicio de sesiones salió con el código 3 antes de abrir su socket de control.")
    #expect(failure.tail == "(el registro de arranque está vacío)")
}

@Test func aNodeOlderThanTheEngineRunsOnIsRefusedWithItsVersionAndNothingIsSpawned() async throws {
    let scratch = try Scratch()
    let runner = FakeProcessRunner(runs: [.success(ProcessResult(output: "v20.11.1\n", status: 0))], spawns: [.init(exitCode: nil)])
    let failure = try #require(await launcher(runner, FakeSocket(open: true)).launch(scratch.command(node: "/n/bin/node"), bundle: english.bundle, locale: english.locale))
    #expect(failure.reason == "Carrier needs Node.js 22 or newer, and the node the app found is 20.11.1 (/n/bin/node). Install a newer one, then press Detect on the Server page in Settings.")
    #expect(failure.tail.isEmpty)
    #expect(runner.spawned.isEmpty)
    #expect(runner.ran.first?.program == "/n/bin/node" && runner.ran.first?.arguments == ["--version"])
    let spanishFailure = try #require(await launcher(runner, FakeSocket(open: true)).launch(scratch.command(node: "/n/bin/node"), bundle: spanish.bundle, locale: spanish.locale))
    #expect(spanishFailure.reason.hasPrefix("Carrier necesita Node.js 22 o posterior, y el node que encontró la app es el 20.11.1"))
}

@Test func aNodeThatIsNewEnoughOrThatDoesNotAnswerLeavesTheStartToGoOn() async throws {
    let scratch = try Scratch()
    let fine = FakeProcessRunner(runs: [.success(ProcessResult(output: "v22.0.0\n", status: 0))], spawns: [.init(exitCode: nil)])
    #expect(await launcher(fine, FakeSocket(open: true)).launch(scratch.command(node: "/n/bin/node")) == nil)
    #expect(fine.spawned.count == 1)
    for answer in [ProcessResult(output: "", status: 1), ProcessResult(output: "garbage", status: 0), ProcessResult(output: "", status: 0, timedOut: true)] {
        let runner = FakeProcessRunner(runs: [.success(answer)], spawns: [.init(exitCode: nil)])
        #expect(await launcher(runner, FakeSocket(open: true)).launch(scratch.command(node: "/n/bin/node")) == nil)
        #expect(runner.spawned.count == 1)
    }
}
