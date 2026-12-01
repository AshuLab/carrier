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

@Test func theAIAgentsWearTheirProvidersMarkAndAShellTheTerminal() {
    #expect(TerminalProcess.claude.mark == .provider("claude"))
    #expect(TerminalProcess.antigravity.mark == .provider("antigravity"))
    #expect(TerminalProcess.shell.mark == .symbol(.terminal))
}
