import Foundation
import Testing
@testable import CarrierCore

// The hosts of an ssh config that a remote names (`git@github.com-work:o/n.git`): what ssh says each one reaches, asked once and kept.

private func answer(_ hostname: String) -> Result<ProcessResult, Error> { .success(ProcessResult(output: "user git\nhostname \(hostname)\nport 22\n", status: 0)) }

@Test func aHostIsUnknownUntilSshHasBeenAskedAndThenSshsAnswerIsKept() async {
    let runner = FakeProcessRunner(runs: [answer("github.com")])
    let aliases = SSHHostAliases(runner: runner)
    #expect(aliases.known("github.com-emu") == nil)
    #expect(aliases.hasPending)
    #expect(await aliases.resolvePending())
    #expect(aliases.known("github.com-emu") == "github.com")
    #expect(aliases.hasPending == false)
    #expect(await aliases.resolvePending() == false)
    #expect(runner.ran.count == 1)
}

@Test func aHostSshCannotSayStaysItselfAndIsNotAskedAgain() async {
    let runner = FakeProcessRunner(runs: [.success(ProcessResult(output: "", status: 255)), .failure(CocoaError(.fileNoSuchFile))])
    let aliases = SSHHostAliases(runner: runner)
    _ = aliases.known("broken")
    _ = aliases.known("missing")
    #expect(await aliases.resolvePending())
    #expect(aliases.known("broken") == "broken")
    #expect(aliases.known("missing") == "missing")
    #expect(aliases.hasPending == false)
    #expect(runner.ran.count == 2)
}

@Test func withoutARunnerNothingIsAskedAndNothingIsKnown() async {
    let aliases = SSHHostAliases(runner: nil)
    #expect(aliases.known("github.com-emu") == nil)
    #expect(aliases.hasPending == false)
    #expect(await aliases.resolvePending() == false)
}
