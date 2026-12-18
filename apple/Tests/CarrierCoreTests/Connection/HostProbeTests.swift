import Foundation
import Testing
@testable import CarrierCore

// What the Server page reads off the machine: the sessions service's socket and hello, and the installed `carrier`'s version.

private struct FakeSocket: HostSocket {
    let hello: HostHello
    func answers(at path: String) -> Bool { hello != .nobody }
    func hello(at path: String) -> HostHello { hello }
}

private let command = StartCommand(
    program: "/opt/carrier", arguments: ["--flag", "sessions-host"], environment: ["PATH": "/p"], processDir: "/d", logPath: "/d/l", socketPath: "/d/sessions.sock")

private func probe(_ hello: HostHello, version: Result<ProcessResult, Error> = .success(ProcessResult(output: "1.4.0\n", status: 0))) -> (HostProbe, FakeProcessRunner) {
    let runner = FakeProcessRunner(runs: [version])
    return (HostProbe(runner: runner, socket: FakeSocket(hello: hello)), runner)
}

@Test func noAnswerFromTheSocketIsAHostThatIsNotRunning() async {
    let (probe, _) = probe(.nobody)
    let facts = await probe.read(command)
    #expect(facts.hostRunning == false && facts.hostVersion == nil && facts.installedVersion == "1.4.0")
}

@Test func aHostThatAnswersButWhoseHelloCannotBeReadIsRunning() async {
    let facts = await probe(.unreadable).0.read(command)
    #expect(facts.hostRunning && facts.hostVersion == nil)
}

@Test func withoutACommandThereIsNoInstalledVersionAndNothingIsRun() async {
    let (probe, runner) = probe(.nobody)
    #expect(await probe.read(nil).installedVersion == nil && runner.ran.isEmpty)
}

@Test func aVersionThatCannotBeReadIsNil() async {
    struct Refused: Error {}
    for result: Result<ProcessResult, Error> in [
        .success(ProcessResult(output: "1.4.0", status: 1)), .success(ProcessResult(output: "", status: 15, timedOut: true)),
        .success(ProcessResult(output: "unknown\n", status: 0)), .failure(Refused()),
    ] {
        #expect(await probe(.nobody, version: result).0.installedVersion(command) == nil)
    }
}

@Test func theHellosStartTimeIsWhenTheHostStarted() async {
    var hello = ControlClient.Hello(protocolVersion: 2, version: "1.4.0", capabilities: [])
    hello.startedAt = 1_500
    let facts = await probe(.said(hello)).0.read(command)
    #expect(facts.hostStartedAt == Date(timeIntervalSince1970: 1.5))
}
