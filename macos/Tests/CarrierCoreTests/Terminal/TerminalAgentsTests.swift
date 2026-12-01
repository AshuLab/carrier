import Foundation
import Testing

@testable import CarrierCore

// What a row says of a Claude Code left waiting: the parser of `claude agents --json` against recorded output (waiting, busy, idle, an entry without a pid,
// a malformed one), the poll through a fake runner (what it changes and what it leaves alone), which process is a Claude, and the environment a shell is
// spawned with.

/// Recorded with Claude Code 2.1.333: a session at a permission prompt, one at work and one idle.
private let recorded = """
    [{"pid":4242,"cwd":"/Users/x/carrier","kind":"interactive","startedAt":1764000000,"sessionId":"a","name":"carrier","status":"waiting","waitingFor":"permission prompt"},
     {"pid":4243,"cwd":"/Users/x/web","kind":"interactive","startedAt":1764000100,"sessionId":"b","name":"web","status":"busy"},
     {"pid":4244,"cwd":"/Users/x/api","kind":"interactive","startedAt":1764000200,"sessionId":"c","name":"api","status":"idle"}]
    """

private final class FakeRunner: ProcessRunner, @unchecked Sendable {
    private let lock = NSLock()
    private var queued: [Result<ProcessResult, Error>]
    private var ran: [ProcessCommand] = []

    init(_ results: Result<ProcessResult, Error>...) { queued = results }

    var commands: [ProcessCommand] { lock.lock(); defer { lock.unlock() }; return ran }

    func run(_ command: ProcessCommand) async throws -> ProcessResult { try take(command).get() }

    private func take(_ command: ProcessCommand) -> Result<ProcessResult, Error> {
        lock.lock()
        defer { lock.unlock() }
        ran.append(command)
        return queued.count > 1 ? queued.removeFirst() : queued[0]
    }

    func spawnDetached(_ command: ProcessCommand, log: String) throws -> any SpawnedProcess { throw CocoaError(.featureUnsupported) }
    func detectShell() async -> Detection? { nil }
}

private func answer(_ output: String, status: Int32 = 0, timedOut: Bool = false) -> Result<ProcessResult, Error> {
    .success(ProcessResult(output: output, status: status, timedOut: timedOut))
}

private func waiting(_ pid: Int32, _ reason: String? = "permission prompt") -> String {
    #"[{"pid":\#(pid),"kind":"interactive","status":"waiting"\#(reason.map { #","waitingFor":"\#($0)""# } ?? "")}]"#
}

struct TerminalAgentsTests {
    // MARK: the parser

    @Test func recordedOutputGivesEachSessionItsStateAndWhatItWaitsFor() {
        #expect(parseClaudeAgents(recorded) == [
            ClaudeAgent(pid: 4242, state: .waiting, waitingFor: "permission prompt"),
            ClaudeAgent(pid: 4243, state: .busy, waitingFor: nil),
            ClaudeAgent(pid: 4244, state: .idle, waitingFor: nil),
        ])
    }

    @Test func anEntryWithoutAPidOrNotAnObjectIsLeftOutAndTheRestStay() {
        let output = #"[{"kind":"interactive","status":"waiting"}, "text", 7, null, {"pid":"12","status":"waiting"}, {"pid":true,"status":"waiting"}, {"pid":0,"status":"waiting"}, {"pid":-3,"status":"idle"}, {"pid":9,"status":"idle"}]"#
        #expect(parseClaudeAgents(output) == [ClaudeAgent(pid: 9, state: .idle, waitingFor: nil)])
    }

    @Test func anOutputThatIsNotAListOfSessionsIsNilSoThePollChangesNothing() {
        for output in ["", "   ", "not json", "{\"pid\":1}", "[{\"pid\":", "null", "claude: command not found", "\"waiting\""] {
            #expect(parseClaudeAgents(output) == nil, "\(output)")
        }
        #expect(parseClaudeAgents("[]") == [])
    }

    @Test func aStatusItDoesNotKnowIsNotWaitingAndOnlyAWaitingOneKeepsItsReason() {
        let output = #"[{"pid":1,"status":"starting","waitingFor":"x"},{"pid":2},{"pid":3,"status":"busy","waitingFor":"y"},{"pid":4,"status":"waiting","waitingFor":42}]"#
        #expect(parseClaudeAgents(output) == [
            ClaudeAgent(pid: 1, state: .other, waitingFor: nil), ClaudeAgent(pid: 2, state: .other, waitingFor: nil),
            ClaudeAgent(pid: 3, state: .busy, waitingFor: nil), ClaudeAgent(pid: 4, state: .waiting, waitingFor: nil),
        ])
    }

    @Test func whatItWaitsForIsTextFromAnotherProgramAndComesOutAsOneShortLine() {
        let long = String(repeating: "a", count: 200)
        #expect(oneLineReason("  permission \n\t prompt\u{1B}[31m  ") == "permission prompt [31m")
        #expect(oneLineReason("\n \t ") == nil)
        #expect(oneLineReason(long)?.count == 60 && oneLineReason(long)?.hasSuffix("…") == true)
        #expect(oneLineReason("permission prompt") == "permission prompt")
    }

    // MARK: which process is a Claude

    @Test(arguments: [
        ("claude", ["claude"], true),
        ("2.1.333", ["/Users/x/.local/bin/claude", "--resume"], true),
        ("2.1.333", ["claude"], true),
        ("node", ["node", "/opt/homebrew/bin/claude"], true),
        ("node", ["node", "server.js"], false),
        ("zsh", ["-zsh"], false),
        ("claude-code-notifier", ["claude-code-notifier"], false),
        ("vim", ["vim", "claude"], false),
    ])
    func aClaudeIsKnownByItsNameItsFirstArgumentOrTheScriptNodeRuns(name: String, arguments: [String], claude: Bool) {
        #expect(SampledProcess(name: name, startedAt: Date(), foreground: true, arguments: arguments, pid: 5).isClaude == claude)
    }

    @Test func theSamplersFactsCarryThePidOfTheForegroundClaudeOnly() {
        func process(_ name: String, _ arguments: [String], foreground: Bool, pid: Int32) -> SampledProcess {
            SampledProcess(name: name, startedAt: Date(), foreground: foreground, arguments: arguments, pid: pid)
        }
        let shell = process("zsh", ["-zsh"], foreground: false, pid: 10)
        #expect(PaneProcess(TTYProcesses(processes: [shell, process("claude", ["claude"], foreground: true, pid: 11)])).claudePid == 11)
        #expect(PaneProcess(TTYProcesses(processes: [shell, process("claude", ["claude"], foreground: false, pid: 11)])).claudePid == nil)
        #expect(PaneProcess(TTYProcesses(processes: [shell, process("claude", ["claude"], foreground: true, pid: 0)])).claudePid == nil)
        #expect(PaneProcess(TTYProcesses(processes: [process("zsh", ["-zsh"], foreground: true, pid: 10)])).claudePid == nil)
    }

    // MARK: the environment a shell is spawned with

    @Test func aShellDoesNotCarryTheVariablesOfAnotherClaudeSession() {
        let inSession = [
            "CLAUDECODE": "1", "CLAUDE_CODE_SESSION_ID": "abc", "CLAUDE_CODE_ENTRYPOINT": "cli", "CLAUDE_PID": "9", "CLAUDE_CONFIG_DIR": "/work",
            "PATH": "/usr/bin", "HOME": "/Users/x", "CLAUDIA": "no",
        ]
        #expect(ClaudeSessionEnvironment.variables(in: inSession) == ["CLAUDECODE", "CLAUDE_CODE_ENTRYPOINT", "CLAUDE_CODE_SESSION_ID", "CLAUDE_PID"])
        #expect(ClaudeSessionEnvironment.stripped(inSession) == ["CLAUDE_CONFIG_DIR": "/work", "PATH": "/usr/bin", "HOME": "/Users/x", "CLAUDIA": "no"])
    }

    @Test func theirOwnSettingsAreLeftWhenTheAppWasNotStartedFromAClaudeSession() {
        let own = ["CLAUDE_CODE_USE_BEDROCK": "1", "CLAUDE_CONFIG_DIR": "/work", "PATH": "/usr/bin"]
        #expect(ClaudeSessionEnvironment.variables(in: own).isEmpty)
        #expect(ClaudeSessionEnvironment.stripped(own) == own)
    }

    @Test func claudeIsLookedForWhereItIsInstalledAndNilOnAMacWithNone() {
        #expect(ClaudeSessionEnvironment.installed(home: "/Users/x", fileExists: { $0 == "/opt/homebrew/bin/claude" }) == "/opt/homebrew/bin/claude")
        #expect(ClaudeSessionEnvironment.installed(home: "/Users/x", fileExists: { $0.hasPrefix("/Users/x/.local") || $0.hasPrefix("/usr/local") }) == "/Users/x/.local/bin/claude")
        #expect(ClaudeSessionEnvironment.installed(home: "/Users/x", fileExists: { _ in false }) == nil)
    }

    // MARK: the poll

    @MainActor private func rig(_ runner: FakeRunner, claude: String? = "/bin/claude", environment: [String: String] = [:]) -> (TerminalAgentModel, TerminalStatusModel, UUID) {
        let status = TerminalStatusModel()
        return (TerminalAgentModel(runner: runner, claude: claude, status: status, interval: 3, environment: environment), status, UUID())
    }

    @MainActor @Test func aClaudeThatWaitsShowsItsReasonAndItGoesBackWhenAnswered() async {
        let runner = FakeRunner(answer(waiting(7)), answer(#"[{"pid":7,"status":"busy"}]"#), answer(waiting(7, nil)))
        let (model, status, pane) = rig(runner)
        model.sawClaude(pid: 7, pane: pane)
        await model.poll()
        #expect(status.claudeWaits[pane] == ClaudeWait(reason: "permission prompt"))
        await model.poll()
        #expect(status.claudeWaits[pane] == nil)
        await model.poll()
        #expect(status.claudeWaits[pane] == ClaudeWait(reason: nil))
        #expect(runner.commands.allSatisfy { $0.program == "/bin/claude" && $0.arguments == ["agents", "--json"] })
    }

    @MainActor @Test func theSessionIsMatchedToThePaneByPidAndAnotherPanesClaudeIsNotWaiting() async {
        let (model, status, first) = rig(FakeRunner(answer(recorded)))
        let second = UUID(), third = UUID()
        model.sawClaude(pid: 4242, pane: first)
        model.sawClaude(pid: 4243, pane: second)
        model.sawClaude(pid: 9999, pane: third)
        await model.poll()
        #expect(status.claudeWaits.keys.sorted { $0.uuidString < $1.uuidString } == [first])
    }

    @MainActor @Test func aPollThatFailsTimesOutOrDoesNotParseChangesNothing() async {
        let runner = FakeRunner(answer(waiting(7)), answer("claude: boom", status: 1), answer(waiting(7), timedOut: true), answer("garbage"), .failure(CocoaError(.fileNoSuchFile)))
        let (model, status, pane) = rig(runner)
        model.sawClaude(pid: 7, pane: pane)
        await model.poll()
        let waiting = status.claudeWaits
        #expect(waiting[pane] != nil)
        for _ in 0..<4 {
            await model.poll()
            #expect(status.claudeWaits == waiting)
        }
        #expect(runner.commands.count == 5)
    }

    @MainActor @Test func aMacWithoutClaudeRunsNothingAndSaysNothing() async {
        let runner = FakeRunner(answer(waiting(7)))
        let (model, status, pane) = rig(runner, claude: nil)
        model.sawClaude(pid: 7, pane: pane)
        model.pollIfDue()
        await model.poll()
        #expect(runner.commands.isEmpty && status.claudeWaits.isEmpty)
    }

    @MainActor @Test func nothingIsAskedWhileNoPaneHasAClaudeAndALeavingClaudeTakesBackItsWait() async {
        let runner = FakeRunner(answer(waiting(7)))
        let (model, status, pane) = rig(runner)
        model.pollIfDue()
        await model.poll()
        #expect(runner.commands.isEmpty && model.hasClaude == false)
        model.sawClaude(pid: 7, pane: pane)
        await model.poll()
        #expect(status.claudeWaits[pane] != nil)
        model.sawClaude(pid: nil, pane: pane)
        #expect(status.claudeWaits[pane] == nil && model.hasClaude == false)
    }

    @MainActor @Test func theProgramIsGivenTheEnvironmentWithoutAnotherSessionsVariables() async {
        let runner = FakeRunner(answer("[]"))
        let (model, _, pane) = rig(runner, environment: ["CLAUDECODE": "1", "CLAUDE_CODE_SESSION_ID": "x", "CLAUDE_CONFIG_DIR": "/work", "HOME": "/Users/x"])
        model.sawClaude(pid: 7, pane: pane)
        await model.poll()
        #expect(runner.commands.first?.environment == ["CLAUDE_CONFIG_DIR": "/work", "HOME": "/Users/x"])
    }

    @MainActor @Test func aPollStartsOnlyWhenTheLastIsOlderThanTheIntervalAndOneAtATime() async {
        final class Clock: @unchecked Sendable { var date = Date(timeIntervalSince1970: 1_000_000) }
        let clock = Clock()
        let runner = FakeRunner(answer(waiting(7)))
        let status = TerminalStatusModel()
        let model = TerminalAgentModel(runner: runner, claude: "/bin/claude", status: status, interval: 3, now: { clock.date })
        let pane = UUID()
        model.sawClaude(pid: 7, pane: pane)
        model.pollIfDue()
        model.pollIfDue()
        for _ in 0..<200 where status.claudeWaits[pane] == nil { try? await Task.sleep(for: .milliseconds(5)) }
        #expect(runner.commands.count == 1 && status.claudeWaits[pane] != nil)
        clock.date.addTimeInterval(2)
        model.pollIfDue()
        try? await Task.sleep(for: .milliseconds(50))
        #expect(runner.commands.count == 1)
        clock.date.addTimeInterval(1)
        model.pollIfDue()
        for _ in 0..<200 where runner.commands.count < 2 { try? await Task.sleep(for: .milliseconds(5)) }
        #expect(runner.commands.count == 2)
    }

    @MainActor @Test func theProcessSamplerStartsThePollOfTheRowsAndTheFixtureShowsATerminalThatNeedsYou() async {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("carrier-agents-\(UUID().uuidString)").path
        defer { try? FileManager.default.removeItem(atPath: root) }
        let fixture = fixtureTerminals(home: root)
        let status = TerminalStatusModel()
        let model = fixtureTerminalProcess(fixture.processes, status: status)
        let terminals = fixture.registry.standaloneTerminals()
        model.refresh(terminals.flatMap { $0.panes.map(\.id) })
        for _ in 0..<200 where status.claudeWaits.isEmpty { try? await Task.sleep(for: .milliseconds(5)) }
        let needing = terminals.filter { status.status(of: $0, now: Date())?.kind == .needsYou }
        #expect(needing.count == 1)
        #expect(needing.first.flatMap { status.status(of: $0, now: Date(), bundle: english.bundle)?.text } == "Needs you · permission prompt")
    }
}
