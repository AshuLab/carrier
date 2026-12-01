import Foundation
import Testing

@testable import CarrierCore

@Test func aCommandIsToldByItsProgramWhateverItsPathOrArguments() {
    #expect(TerminalProcess(running: "/opt/homebrew/bin/claude --resume") == .claude)
    #expect(TerminalProcess(running: "codex") == .codex)
    #expect(TerminalProcess(running: "agy") == .antigravity)
    #expect(TerminalProcess(running: "gemini -m pro") == .agent)
    #expect(["npm run dev", "pnpm test", "bun install", "yarn"].map { TerminalProcess(running: $0) } == Array(repeating: .packages, count: 4))
    #expect(TerminalProcess(running: "python3 app.py") == .python)
    #expect(TerminalProcess(running: "cargo build") == .rust)
    #expect(TerminalProcess(running: "zsh") == .shell)
    #expect(TerminalProcess(running: nil) == .shell)
}

@Test func everyKindOfCommandIsToldByItsProgram() {
    let cases: [(String, TerminalProcess)] = [
        ("go test ./...", .go), ("docker compose up", .docker), ("psql app", .database), ("make build", .make), ("nvim notes.md", .editor),
        ("cargo run", .rust), ("swift build", .swift), ("node server.js", .node), ("ollama run llama", .ollama), ("opencode", .agent),
        ("git status", .git), ("ssh staging", .ssh), ("tail -f log", .tail),
    ]
    for (command, expected) in cases { #expect(TerminalProcess(running: command) == expected, "\(command)") }
}

@Test func theAIAgentsWearTheirProvidersMarkAndAShellTheTerminal() {
    #expect(TerminalProcess.claude.mark == .provider("claude"))
    #expect(TerminalProcess.antigravity.mark == .provider("antigravity"))
    #expect(TerminalProcess.shell.mark == .symbol(.terminal))
}

// a shell's title is often its folder: a folder called `go` is not the Go toolchain
@MainActor @Test func aShellAtItsPromptInAFolderCalledLikeAProgramIsAPlainShell() {
    var registry = TerminalRegistry()
    let tab = registry.openTab(owner: .terminal(UUID()), spec: TerminalLaunchSpec(workingDirectory: "/Users/me/go", title: "go"))
    let terminal = registry.standaloneTerminals()[0]
    let pane = terminal.activeTab.activePane!
    let model = TerminalProcessModel(sampler: PromptSampler()) { _ in "ttys001" }
    // before the tty is read the pane is what its launch command says: none
    #expect(model.kind(of: pane) == .shell)
    model.refresh([tab.activePaneId])
    #expect(model.kind(of: pane) == .shell && model.kind(of: terminal) == .shell)
}

// a terminal nobody has opened since it was made has no shell, so nothing is read: it stays what its launch command says
@MainActor @Test func aPaneWithNoShellYetStaysWhatItsLaunchCommandSays() {
    var registry = TerminalRegistry()
    let tab = registry.openTab(owner: .terminal(UUID()), spec: TerminalLaunchSpec(workingDirectory: "/tmp", command: "pnpm dev", title: "dev"))
    let terminal = registry.standaloneTerminals()[0]
    let pane = terminal.activeTab.activePane!
    let model = TerminalProcessModel(sampler: PromptSampler()) { _ in nil }
    model.refresh([tab.activePaneId])
    #expect(model.kind(of: pane) == .packages && model.kind(of: terminal) == .packages)
}

private struct PromptSampler: ProcessSampler {
    func sample(ttys: [String]) throws -> [String: TTYProcesses] {
        Dictionary(uniqueKeysWithValues: ttys.map { ($0, TTYProcesses(processes: [SampledProcess(name: "zsh", startedAt: Date(), foreground: true, arguments: ["zsh"], pid: 100)])) })
    }
}

// the sampler names a process by its resolved executable, which is not what the person calls it
@Test func aProgramIsNamedByWhatItWasStartedAsAndByTheScriptAnInterpreterRuns() {
    func program(_ name: String, _ arguments: [String]) -> String { SampledProcess(name: name, startedAt: Date(), foreground: true, arguments: arguments, pid: 1).program }
    // Claude Code's own installer: a versioned file that `claude` links to
    #expect(program("2.1.333", ["claude", "--resume"]) == "claude")
    // the system Python is Python.app
    #expect(program("Python", ["python3", "app.py"]) == "python3")
    #expect(TerminalProcess(running: program("Python", ["python3", "app.py"])) == .python)
    #expect(TerminalProcess(running: "python3.12") == .python && TerminalProcess(running: "Python") == .python)
    // a script that node runs is the tool it is
    #expect(program("node", ["node", "/opt/homebrew/lib/node_modules/npm/bin/npm-cli.js", "run", "dev"]) == "npm")
    #expect(program("node", ["node", "/usr/local/bin/pnpm", "test"]) == "pnpm")
    #expect(TerminalProcess(running: program("node", ["node", "/Users/me/.nvm/lib/node_modules/@anthropic-ai/claude-code/cli.js"])) == .claude)
    #expect(TerminalProcess(running: program("node", ["node", "/Users/me/lib/node_modules/@google/gemini-cli/dist/index.js"])) == .agent)
    // any other script is the interpreter, and a folder called like a tool in the person's own tree is not that tool
    #expect(program("node", ["node", "/Users/me/go/src/app/server.js"]) == "node")
    #expect(TerminalProcess(running: program("python3", ["python3", "/Users/me/docker/tools/run.py"])) == .python)
    // no argv: the executable's own name
    #expect(program("vite", []) == "vite")
}
