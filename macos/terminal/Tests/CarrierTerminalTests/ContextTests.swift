@testable import CarrierTerminal
import Foundation
import Testing

/// The context chips: what the shell reports, what git and node say, and how the configuration orders them.
struct ContextTests {
    private let token = "0123456789abcdef0123456789abcdef"
    private func report(_ name: String, _ value: String, token: String? = nil) -> String {
        "\u{1b}]6973;\(token ?? self.token);\(name)=\(value)\u{07}"
    }

    // MARK: What the shell reports

    @Test func aReportNeedsOurNumberTheTokenAndAnAllowedVariable() {
        #expect(ShellContext.parse("6973;\(token);PATH=/usr/bin:/bin", token: token)! == ("PATH", "/usr/bin:/bin"))
        #expect(ShellContext.parse("6973;\(token);VIRTUAL_ENV=", token: token)! == ("VIRTUAL_ENV", ""))
        #expect(ShellContext.parse("6973;wrong;PATH=/x", token: token) == nil)
        #expect(ShellContext.parse("6973;\(token);HOME=/x", token: token) == nil)
        #expect(ShellContext.parse("7777;\(token);PATH=/x", token: token) == nil)
        #expect(ShellContext.parse("6973;\(token);PATH=/x\u{1b}y", token: token) == nil)
        #expect(ShellContext.parse("6973;\(token);PATH=/x", token: nil) == nil)
    }

    @Test func theEngineTakesReportsOnlyAroundThePrompt() throws {
        let vt = try TerminalEngine(cols: 40, rows: 5)
        vt.contextToken = token
        vt.feed(report("PATH", "/opt/a"))
        #expect(vt.shellVariables["PATH"] == "/opt/a")
        // A program that prints the sequence while it runs is ignored, token or not.
        vt.feed("\u{1b}]133;A\u{07}\u{1b}]133;B\u{07}\u{1b}]133;C;cmdline_url=cat\u{07}" + report("PATH", "/evil"))
        #expect(vt.shellVariables["PATH"] == "/opt/a")
        vt.feed("\u{1b}]133;D;0\u{07}" + report("PATH", "/opt/b"))
        #expect(vt.shellVariables["PATH"] == "/opt/b")
        vt.feed(report("PATH", "/evil", token: "nope"))
        #expect(vt.shellVariables["PATH"] == "/opt/b")
    }

    @Test func tokensAreRandomAndLongEnough() {
        let a = ShellContext.makeToken(), b = ShellContext.makeToken()
        #expect(a.count == 32 && b.count == 32 && a != b)
    }

    @Test func theHookReportsWithTheTokenAndKeepsItOutOfTheEnvironment() {
        #expect(ShellIntegration.hooks.contains("_carrier_report"))
        #expect(ShellIntegration.hooks.contains("unset CARRIER_TERM_TOKEN"))
        #expect(ShellIntegration.bashHooks.contains("unset CARRIER_TERM_TOKEN"))
        #expect(ShellIntegration.fishHooks.contains("set -e CARRIER_TERM_TOKEN"))
        for name in ShellContext.variables {
            for hooks in [ShellIntegration.hooks, ShellIntegration.bashHooks, ShellIntegration.fishHooks] {
                #expect(hooks.contains(name))
            }
        }
    }

    // MARK: git

    @Test func gitStatusReadsTheBranchAndCountsChanges() {
        let output = """
        # branch.oid 1234567890abcdef
        # branch.head release/2.12.1
        # branch.upstream origin/release/2.12.1
        # branch.ab +2 -1
        1 .M N... 100644 100644 100644 aaa bbb Sources/a.swift
        ? notes.md
        """
        let status = GitStatus.parse(output)
        #expect(status == GitStatus(branch: "release/2.12.1", changes: 2, ahead: 2, behind: 1))
    }

    @Test func aDetachedHeadShowsTheShortCommit() {
        let status = GitStatus.parse("# branch.oid 1234567890abcdef\n# branch.head (detached)\n")
        #expect(status?.branch == "1234567")
        #expect(status?.isDetached == true)
        #expect(status?.changes == 0)
    }

    @Test func outsideARepositoryThereIsNoStatus() {
        #expect(GitStatus.parse("") == nil)
    }

    // MARK: Programs

    @Test func programsAreFoundOnTheShellsPath() {
        #expect(ProcessRunner.find("sh", in: "/nowhere:/bin") == "/bin/sh")
        #expect(ProcessRunner.find("sh", in: "relative:/nowhere") == nil)
        #expect(ProcessRunner.find("sh", in: nil) == nil)
    }

    @Test func aProgramThatHangsIsStopped() {
        // the program would outlive the test by minutes: a nil is the timeout having stopped it, however late a loaded machine runs it
        #expect(ProcessRunner.output(of: "/bin/sleep", ["600"], directory: nil, environment: [:], timeout: 0.2) == nil)
        #expect(ProcessRunner.output(of: "/bin/echo", ["hola"], directory: nil, environment: [:]) == "hola\n")
    }

    // MARK: Configuration

    @Test func chipsKeepTheirOrderSkipUnknownOnesAndRepeatNone() throws {
        let json = #"{"input": {"chips": ["time", "kubernetes", "directory", "time"]}}"#
        let configuration = try JSONDecoder().decode(TerminalConfiguration.self, from: Data(json.utf8)).validated()
        #expect(configuration.input.chips == [.time, .directory])
        #expect(TerminalConfiguration().input.chips == ContextChip.defaultOrder)
    }
}
