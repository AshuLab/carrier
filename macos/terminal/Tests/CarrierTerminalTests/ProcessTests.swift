@testable import CarrierTerminal
import Darwin
import Foundation
import Testing

/// The shell's lifecycle with real, short processes (sh, sleep), no dotfiles. Main thread, as the session requires.
@MainActor
struct ProcessTests {
    private func session(_ script: String) throws -> TerminalSession {
        var configuration = TerminalConfiguration()
        configuration.shell.path = "/bin/sh"
        configuration.shell.arguments = ["-c", script]
        let session = try TerminalSession(configuration: configuration)
        try session.start()
        return session
    }

    /// Yields the main actor, so the main queue (where the pty and exit sources fire) gets to run.
    private func wait(_ seconds: TimeInterval, until condition: () -> Bool) async -> Bool {
        let deadline = Date().addingTimeInterval(seconds)
        while condition() == false, Date() < deadline { try? await Task.sleep(for: .milliseconds(10)) }
        return condition()
    }

    @Test func theExitCodeArrives() async throws {
        let shell = try session("exit 3")
        #expect(await wait(60) { shell.exitStatus != nil })
        #expect(shell.exitStatus == 3)
        #expect(shell.fd == -1)
    }

    @Test func aBackgroundJobHoldingTheTtyDoesNotHideTheExit() async throws {
        // The sleep keeps the tty open, so the pty never reaches EOF; the shell's exit must still be seen.
        let shell = try session("sleep 30 & exit 0")
        #expect(await wait(25) { shell.exitStatus != nil })
        #expect(shell.exitStatus == 0)
    }

    @Test func theShellOwnsItsTerminalAtItsSizeAndNothingElseOfTheApp() async throws {
        // A descriptor the app has open, without close-on-exec: posix_spawn's CLOEXEC_DEFAULT must still keep it out.
        let open = Darwin.open("/dev/null", O_RDONLY)
        defer { close(open) }
        let shell = try session("stty size; ps -o tty=,stat=,tpgid= -p $$; [ -e /dev/fd/\(open) ] && echo leaked || echo clean; sleep 0.3")
        #expect(await wait(60) { shell.exitStatus != nil })
        let text = shell.engine.snapshot().lines.joined(separator: "\n")
        #expect(text.contains("24 80"), "the size is set before the shell starts (\(text))")
        #expect(text.contains("ttys"), "the terminal is the shell's controlling one (\(text))")
        #expect(text.contains("clean"))
        #expect(shell.ttyName?.hasPrefix("/dev/ttys") == true, "the host gets the tty for its process sampler")
    }

    @Test func laterShellsDoNotInheritThisPanesPty() throws {
        let shell = try session("sleep 5")
        let flags = fcntl(shell.fd, F_GETFD)
        #expect(flags >= 0 && flags & FD_CLOEXEC != 0)
        shell.hangUp()
    }

    @Test func droppingASessionHangsUpAndReapsItsShell() async throws {
        var shell: TerminalSession? = try session("sleep 30")
        let child = try #require(shell?.pid)
        #expect(kill(child, 0) == 0)
        shell = nil
        // A zombie still answers kill(0); only a reaped child is gone (ESRCH).
        #expect(await wait(60) { kill(child, 0) == -1 && errno == ESRCH })
        #expect(ChildReaper.shared.isWaiting(for: child) == false)
    }

    @Test func aSignalBecomes128PlusItsNumber() {
        // A process killed by SIGINT (2) has status 2 in the low bits.
        #expect(TerminalSession.exitCode(2) == 130)
        #expect(TerminalSession.exitCode(3 << 8) == 3)
    }
}

extension ProcessTests {
    @Test func hangingUpReapsTheShell() async throws {
        let shell = try session("sleep 30")
        let child = shell.pid
        shell.hangUp()
        #expect(await wait(60) { kill(child, 0) == -1 && errno == ESRCH })
    }
}

/// What the shell's environment is made of.
@MainActor
struct EnvironmentTests {
    @Test func unsetNamesAndPrefixesGoAndTheHostCanGiveOneBack() async throws {
        #expect(TerminalSession.isUnset("CLAUDECODE", by: ["CLAUDECODE"]))
        #expect(TerminalSession.isUnset("CLAUDE_CODE_SESSION", by: ["CLAUDE_*"]))
        #expect(TerminalSession.isUnset("PATH", by: ["CLAUDE_*"]) == false)
        var configuration = TerminalConfiguration()
        configuration.shell.path = "/bin/sh"
        configuration.shell.arguments = ["-c", "echo home=${HOME:+set} term=$TERM_PROGRAM kept=$KEEP_ME"]
        configuration.shell.unsetEnvironment = ["HOME", "TERM_*"]
        configuration.shell.environment = ["KEEP_ME": "yes"]
        let session = try TerminalSession(configuration: configuration)
        try session.start()
        let deadline = Date().addingTimeInterval(60)
        while session.exitStatus == nil, Date() < deadline { try? await Task.sleep(for: .milliseconds(10)) }
        let text = session.engine.snapshot().lines.joined()
        #expect(text.contains("home= term= kept=yes"), "\(text.trimmingCharacters(in: .whitespaces))")
    }
}
