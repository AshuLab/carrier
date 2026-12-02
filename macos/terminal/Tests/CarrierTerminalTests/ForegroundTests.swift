@testable import CarrierTerminal
import Darwin
import Foundation
import Testing

/// The shell gives the terminal to the program it runs (job control), and the session sees it. zsh needs the
/// terminal as its controlling one from the start for that: posix_spawn could not give it one.
@MainActor
struct ForegroundTests {
    @Test func aProgramTheShellRunsOwnsTheTerminal() async throws {
        var configuration = TerminalConfiguration()
        configuration.shell.path = "/bin/zsh"
        configuration.shell.arguments = ["-f", "-i"]
        let session = try TerminalSession(configuration: configuration)
        try session.start()
        defer { session.hangUp() }
        try await Task.sleep(for: .milliseconds(500))
        session.send("sh -c 'echo started; sleep 2'\r")
        let deadline = Date().addingTimeInterval(5)
        while session.hasForegroundJob == false, Date() < deadline { try await Task.sleep(for: .milliseconds(20)) }
        #expect(session.hasForegroundJob, "pgrp \(tcgetpgrp(session.fd)) shell \(session.shellProcessID ?? -1)")
    }
}
