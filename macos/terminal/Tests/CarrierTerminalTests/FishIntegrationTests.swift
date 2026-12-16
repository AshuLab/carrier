@testable import CarrierTerminal
import Foundation
import Testing

/// Our fish hooks in a real fish (skipped where none is installed), with a home of its own. fish 4 marks its own
/// prompts and commands too: still one block per command.
@MainActor
final class FishIntegrationTests {
    nonisolated static let fish = ["/opt/homebrew/bin/fish", "/usr/local/bin/fish"].first { FileManager.default.isExecutableFile(atPath: $0) }
    let root: URL
    let home: URL
    let integration: URL

    init() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("carrier-fish-\(UUID().uuidString)")
        home = root.appendingPathComponent("home")
        integration = root.appendingPathComponent("integration")
        try FileManager.default.createDirectory(at: home.appendingPathComponent(".config/fish"), withIntermediateDirectories: true)
    }

    nonisolated deinit {
        try? FileManager.default.removeItem(at: root)
    }

    private func session(config: String = "", style: TerminalStyle = .carrier) throws -> TerminalSession {
        try config.write(to: home.appendingPathComponent(".config/fish/config.fish"), atomically: true, encoding: .utf8)
        var configuration = TerminalConfiguration()
        configuration.style = style
        configuration.shell.path = Self.fish
        configuration.shell.integrationDirectory = integration.path
        configuration.shell.workingDirectory = home.path
        configuration.shell.environment = ["HOME": home.path, "XDG_CONFIG_HOME": home.appendingPathComponent(".config").path,
                                           "XDG_DATA_HOME": home.appendingPathComponent(".local/share").path]
        configuration.shell.unsetEnvironment = ["XDG_DATA_DIRS"]
        let session = try TerminalSession(configuration: configuration)
        session.resize(cols: 80, rows: 24, cellWidth: 8, cellHeight: 16)
        try session.start()
        return session
    }

    /// The bound only says how long a failure waits: a pass costs what the work took, so a loaded machine can be slow without failing the test.
    private func wait(_ ok: () -> Bool) async throws {
        let deadline = Date().addingTimeInterval(60)
        while ok() == false, Date() < deadline { try await Task.sleep(for: .milliseconds(20)) }
    }

    private func run(_ session: TerminalSession, _ command: String) async throws {
        let before = session.blocks.count
        session.inputText = command
        session.submit()
        try await wait { session.blocks.count > before && session.blocks.last?.finishedAt != nil && session.isAtPrompt }
    }

    @Test(.enabled(if: fish != nil)) func blocksExitCodesFolderAndHistoryComeFromFish() async throws {
        let session = try session(config: "set -gx FROM_CONFIG yes\n")
        defer { session.hangUp() }
        try await wait { session.isNativeInputActive }
        #expect(session.isNativeInputActive)
        try await run(session, "echo $FROM_CONFIG")
        try await run(session, "false")
        try await run(session, "cd /tmp")
        try await run(session, "echo ñandú 日本 🚀")
        #expect(session.blocks.map(\.command) == ["echo $FROM_CONFIG", "false", "cd /tmp", "echo ñandú 日本 🚀"])
        #expect(session.blocks.map(\.exitCode) == [0, 1, 0, 0])
        #expect(session.blocks.allSatisfy { $0.isReportedByShell })
        #expect(session.engine.outputText(of: session.blocks[0]) == "yes")
        #expect(["/tmp", "/private/tmp"].contains(session.workingDirectory ?? ""))
        #expect(session.engine.shellVariables["HISTFILE"]?.hasSuffix("fish/fish_history") == true)
        #expect(session.engine.shellVariables["PATH"]?.contains(":") == true, "PATH joined as a string")
    }

    @Test(.enabled(if: fish != nil)) func aCommandOfSeveralLinesIsOneBlock() async throws {
        let session = try session()
        defer { session.hangUp() }
        try await wait { session.isNativeInputActive }
        try await run(session, "echo one\necho two")
        #expect(session.blocks.map(\.command) == ["echo one\necho two"])
        #expect(session.blocks.first.flatMap(session.engine.outputText(of:)) == "one\ntwo")
    }

    @Test(.enabled(if: fish != nil)) func theCarrierStyleHidesFishsPromptAndTheClassicOneKeepsIt() async throws {
        let config = "function fish_prompt; echo -n 'MYPROMPT> '; end\nfunction fish_right_prompt; echo -n RIGHTSIDE; end\n"
        let carrier = try session(config: config, style: .carrier)
        defer { carrier.hangUp() }
        try await wait { carrier.isNativeInputActive }
        try await run(carrier, "echo hi")
        let shown = carrier.engine.snapshot().lines.joined()
        #expect(shown.contains("MYPROMPT") == false && shown.contains("RIGHTSIDE") == false)

        let classic = try session(config: config, style: .classic)
        defer { classic.hangUp() }
        try await wait { classic.phase == .input && classic.engine.snapshot().lines.joined().contains("MYPROMPT>") }
        let lines = classic.engine.snapshot().lines.joined()
        #expect(lines.contains("MYPROMPT>") && lines.contains("RIGHTSIDE"))
    }

    @Test(.enabled(if: fish != nil)) func anEmptyEnterMakesNoBlockAndTheFolderLeavesXDGDataDirs() async throws {
        let session = try session()
        defer { session.hangUp() }
        try await wait { session.isNativeInputActive }
        session.send("\r")
        try await run(session, "set -q XDG_DATA_DIRS; and echo set; or echo unset")
        #expect(session.blocks.last.flatMap(session.engine.outputText(of:)) == "unset", "unset before, unset again")
        try await run(session, "set -q CARRIER_TERM_TOKEN; and echo leaked; or echo clean")
        #expect(session.blocks.last.flatMap(session.engine.outputText(of:)) == "clean")
        #expect(session.blocks.count == 2, "the empty enter made no block")
    }
}
