import Foundation
import Testing

@testable import CarrierCore

// The process sampler as the rows and the close confirmation use it, through its protocol with a fake: the ssh host from an argv (options with a value, `-J`,
// `-o`), a tty with no process, no port or no answer, and what the rows make of it (the running line, the ports, the host). The libproc reading itself
// is `SystemProcessSamplerTests`, on a real pty.

private let started = Date(timeIntervalSince1970: 1_000_000)

private func process(_ name: String, foreground: Bool = true, _ arguments: [String] = []) -> SampledProcess {
    SampledProcess(name: name, startedAt: started, foreground: foreground, arguments: arguments)
}

private struct FakeSampler: ProcessSampler {
    var byTTY: [String: TTYProcesses] = [:]
    var fails = false

    func sample(ttys: [String]) throws -> [String: TTYProcesses] {
        if fails { throw CocoaError(.fileReadUnknown) }
        return byTTY.filter { ttys.contains($0.key) }
    }
}

struct TerminalProcessSamplingTests {
    @Test(arguments: [
        (["ssh", "staging"], "staging"),
        (["ssh", "deploy@staging.example.com"], "staging.example.com"),
        (["ssh", "-J", "jump.example.com", "deploy@build.example.com"], "build.example.com"),
        (["ssh", "-o", "ProxyJump=jump", "-o", "Port=22", "build"], "build"),
        (["ssh", "-p", "2222", "-i", "~/.ssh/key", "build"], "build"),
        (["ssh", "-p2222", "-l", "admin", "build"], "build"),
        (["ssh", "-tt", "-A", "build"], "build"),
        (["ssh", "build", "-p", "2203"], "build"),
        (["ssh", "build", "ls", "-la"], "build"),
        (["ssh", "-Jjump", "build"], "build"),
        (["ssh", "--", "build"], "build"),
        (["ssh", "ssh://deploy@build.example.com:2222"], "build.example.com"),
        (["ssh", "ssh://[fe80::1]:22/"], "fe80::1"),
        (["/usr/bin/ssh", "-v", "build"], "build"),
    ] as [([String], String)])
    func theHostIsTheFirstOperandAsItWasTyped(arguments: [String], host: String) {
        #expect(typedSSHHost(arguments: arguments) == host)
    }

    @Test(arguments: [["ssh"], ["ssh", "-v"], ["ssh", "-p", "22"], ["ssh", "-J"], []] as [[String]])
    func noDestinationIsNoHost(arguments: [String]) {
        #expect(typedSSHHost(arguments: arguments) == nil)
    }

    @Test func aShellAtItsPromptRunsNothingAndASeparateProgramDoes() {
        let prompt = TTYProcesses(processes: [process("zsh"), process("login", foreground: false)])
        #expect(prompt.running == nil && prompt.commands.isEmpty)
        #expect(PaneProcess(prompt) == PaneProcess())
        let job = TTYProcesses(processes: [process("zsh", foreground: false), process("node"), process("node"), process("esbuild", foreground: false)], ports: [3000])
        #expect(job.running?.name == "node")
        #expect(job.commands == ["node", "esbuild"])
        #expect(PaneProcess(job) == PaneProcess(runningSince: started, ports: [3000], sshHost: nil, program: "node"))
    }

    @Test func aForegroundSshShowsItsHostAndAnotherProgramShowsNone() {
        let remote = TTYProcesses(processes: [process("zsh", foreground: false), process("ssh", ["ssh", "-J", "jump", "deploy@staging"])])
        #expect(PaneProcess(remote).sshHost == "staging")
        // ssh in the background of a shell is not the shell's host
        let background = TTYProcesses(processes: [process("zsh"), process("ssh", foreground: false, ["ssh", "staging"])])
        #expect(PaneProcess(background) == PaneProcess())
        #expect(PaneProcess(TTYProcesses(processes: [process("vim", ["vim", "staging"])])).sshHost == nil)
    }

    // MARK: the model the rows read

    @MainActor private func twoTerminals() -> (StandaloneTerminalSummary, StandaloneTerminalSummary) {
        var registry = TerminalRegistry()
        for index in 0..<2 { _ = registry.openTab(owner: .terminal(UUID()), spec: TerminalLaunchSpec(workingDirectory: "/tmp/t\(index)", title: "t\(index)")) }
        let terminals = registry.standaloneTerminals()
        return (terminals[0], terminals[1])
    }

    @MainActor @Test func theRowsSayWhatRunsWhichPortsAreServedAndWhichHostIsRemote() {
        let (web, remote) = twoTerminals()
        let status = TerminalStatusModel()
        let ttys = [web.activeTab.activePaneId: "ttys001", remote.activeTab.activePaneId: "ttys002"]
        let sampler = FakeSampler(byTTY: [
            "ttys001": TTYProcesses(processes: [process("node", ["node", "dev"])], ports: [3000, 3001]),
            "ttys002": TTYProcesses(processes: [process("ssh", ["ssh", "deploy@staging.example.com"])]),
        ])
        let model = TerminalProcessModel(sampler: sampler, status: status) { ttys[$0] }
        model.refresh([web.activeTab.activePaneId, remote.activeTab.activePaneId])
        #expect(model.ports(of: web) == [3000, 3001] && model.sshHost(of: web) == nil)
        #expect(model.ports(of: remote).isEmpty && model.sshHost(of: remote) == "staging.example.com")
        // a row says Running with how long, in its place in the order of weight
        let time = TimeFormat(style: .relative, locale: english.locale)
        let now = started.addingTimeInterval(12 * 60)
        #expect(status.status(of: web, now: now, time: time, bundle: english.bundle)?.text == "Running · 12m")
    }

    @MainActor @Test func aTtyThatGivesNothingLeavesNoPortsNoHostAndNoError() {
        let (web, other) = twoTerminals()
        let pane = web.activeTab.activePaneId
        let status = TerminalStatusModel()
        var ttys: [UUID: String] = [pane: "ttys001"]
        let sampler = FakeSampler(byTTY: ["ttys001": TTYProcesses(processes: [process("node")], ports: [3000])])
        let model = TerminalProcessModel(sampler: sampler, status: status) { ttys[$0] }
        model.refresh([pane])
        #expect(model.ports(of: web) == [3000] && status.runningSince[pane] == started)
        // the program ends: nothing runs and the port is gone
        ttys[pane] = "ttys009"
        model.refresh([pane])
        #expect(model.ports(of: web).isEmpty && status.runningSince[pane] == nil)
        // no shell yet, a terminal never refreshed and a machine that cannot be listed say the same
        ttys[pane] = nil
        model.refresh([pane, other.activeTab.activePaneId])
        #expect(model.panes[pane] == PaneProcess() && model.sshHost(of: web) == nil && model.ports(of: other).isEmpty)
        ttys[pane] = "ttys001"
        let broken = TerminalProcessModel(sampler: FakeSampler(fails: true), status: status) { ttys[$0] }
        broken.refresh([pane])
        #expect(broken.panes[pane] == PaneProcess() && status.runningSince[pane] == nil)
    }

    @MainActor @Test func theActivePanesPortsComeFirstEachOnce() {
        var registry = TerminalRegistry()
        let tab = registry.openTab(owner: .terminal(UUID()), spec: TerminalLaunchSpec(workingDirectory: "/tmp", title: "a"))
        let second = registry.splitPane(tab.activePaneId, edge: .trailing, spec: TerminalLaunchSpec(workingDirectory: "/tmp", title: "b"), activate: false)!
        let terminal = registry.standaloneTerminals()[0]
        let ttys = [tab.activePaneId: "ttys001", second.id: "ttys002"]
        let sampler = FakeSampler(byTTY: [
            "ttys001": TTYProcesses(processes: [process("node")], ports: [5173, 8080]),
            "ttys002": TTYProcesses(processes: [process("node")], ports: [3000, 8080]),
        ])
        let model = TerminalProcessModel(sampler: sampler, status: TerminalStatusModel()) { ttys[$0] }
        model.refresh(terminal.panes.map(\.id))
        #expect(model.ports(of: terminal) == [5173, 8080, 3000])
    }

    @MainActor @Test func aTerminalNamesTheProgramAndPidOfItsFirstPaneThatRunsOne() {
        var registry = TerminalRegistry()
        let tab = registry.openTab(owner: .terminal(UUID()), spec: TerminalLaunchSpec(workingDirectory: "/tmp", title: "a"))
        let second = registry.splitPane(tab.activePaneId, edge: .trailing, spec: TerminalLaunchSpec(workingDirectory: "/tmp", title: "b"), activate: false)!
        let terminal = registry.standaloneTerminals()[0]
        let ttys = [tab.activePaneId: "ttys001", second.id: "ttys002"]
        let sampler = FakeSampler(byTTY: [
            "ttys001": TTYProcesses(processes: [process("zsh")]),
            "ttys002": TTYProcesses(processes: [SampledProcess(name: "vite", startedAt: started, foreground: true, pid: 4821)]),
        ])
        let model = TerminalProcessModel(sampler: sampler, status: TerminalStatusModel()) { ttys[$0] }
        #expect(model.running(of: terminal) == nil)
        model.refresh(terminal.panes.map(\.id))
        // the active pane is at its prompt, so the other one's program is the terminal's
        #expect(model.running(of: terminal)?.program == "vite" && model.running(of: terminal)?.pid == 4821 && model.running(of: terminal)?.runningSince == started)
    }

    @MainActor @Test func watchingReadsAgainOnEveryTickUntilCancelled() async {
        let (web, _) = twoTerminals()
        let pane = web.activeTab.activePaneId
        let model = TerminalProcessModel(sampler: FakeSampler(byTTY: ["t": TTYProcesses(processes: [process("node")])]), status: TerminalStatusModel(), tick: .milliseconds(5)) { _ in "t" }
        let watching = Task { await model.watch([pane]) }
        for _ in 0..<200 where model.panes[pane]?.runningSince == nil { try? await Task.sleep(for: .milliseconds(5)) }
        #expect(model.panes[pane]?.runningSince == started)
        watching.cancel()
        await watching.value
    }

    @MainActor @Test func theFixtureShowsARunningProgramAPortAndARemoteShell() {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("carrier-process-\(UUID().uuidString)").path
        defer { try? FileManager.default.removeItem(atPath: root) }
        let fixture = fixtureTerminals(home: root)
        let status = TerminalStatusModel()
        let model = fixtureTerminalProcess(fixture.processes, status: status)
        let terminals = fixture.registry.standaloneTerminals()
        model.refresh(terminals.flatMap { $0.panes.map(\.id) })
        #expect(terminals.contains { status.status(of: $0, now: Date())?.kind == .running })
        #expect(terminals.contains { model.ports(of: $0).count > 1 })
        #expect(terminals.compactMap { model.sshHost(of: $0) } == ["staging.example.com"])
    }
}
