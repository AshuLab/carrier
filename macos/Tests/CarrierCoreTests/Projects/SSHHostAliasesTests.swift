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

/// A clock the test moves.
private final class Clock: @unchecked Sendable {
    private let lock = NSLock()
    private var current = Date(timeIntervalSince1970: 1_000_000)
    var now: Date { lock.withLock { current } }
    func advance(_ seconds: TimeInterval) { lock.withLock { current = current.addingTimeInterval(seconds) } }
}

@Test func aHostSshCouldNotSayIsAskedAgainAfterAMinuteAndAnAnswerIsKept() async {
    let clock = Clock()
    let runner = FakeProcessRunner(runs: [.success(ProcessResult(output: "", status: 255)), answer("github.com")])
    let aliases = SSHHostAliases(runner: runner, now: { clock.now })
    _ = aliases.known("flaky")
    #expect(await aliases.resolvePending())
    #expect(aliases.known("flaky") == "flaky") // it stands for itself for now
    clock.advance(61)
    #expect(aliases.known("flaky") == nil && aliases.hasPending) // and is asked again
    #expect(await aliases.resolvePending())
    #expect(aliases.known("flaky") == "github.com")
    clock.advance(3600)
    #expect(aliases.known("flaky") == "github.com" && aliases.hasPending == false) // an answer does not expire
    #expect(runner.ran.count == 2)
}

@Test func anAnswerThatTimedOutOrNamesNoSingleHostIsNoAnswer() async {
    let runner = FakeProcessRunner(runs: [
        .success(ProcessResult(output: "hostname github.com\n", status: 0, timedOut: true)),
        .success(ProcessResult(output: "hostname github.com extra\n", status: 0)),
    ])
    let aliases = SSHHostAliases(runner: runner)
    _ = aliases.known("slow")
    _ = aliases.known("odd")
    #expect(await aliases.resolvePending())
    #expect(aliases.known("slow") == "slow" && aliases.known("odd") == "odd")
}
