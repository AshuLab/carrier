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

private struct PromptSampler: ProcessSampler {
    func sample(ttys: [String]) throws -> [String: TTYProcesses] {
        Dictionary(uniqueKeysWithValues: ttys.map { ($0, TTYProcesses(processes: [SampledProcess(name: "zsh", startedAt: Date(), foreground: true, arguments: ["zsh"], pid: 100)])) })
    }
}
