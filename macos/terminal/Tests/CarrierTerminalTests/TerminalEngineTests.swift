@testable import CarrierTerminal
import Foundation
import Testing

/// The engine fed bytes directly: no pty, no shell.
struct TerminalEngineTests {
    private func engine(clock: @escaping () -> Date = Date.init) throws -> TerminalEngine {
        try TerminalEngine(cols: 40, rows: 10, now: clock)
    }

    @Test func promptMarksDriveThePhase() throws {
        let vt = try engine()
        #expect(vt.phase == .unknown)
        vt.feed("\u{1b}]133;A\u{07}$ ")
        #expect(vt.phase == .prompt)
        vt.feed("\u{1b}]133;B\u{07}")
        #expect(vt.phase == .input)
        vt.feed("\u{1b}]133;C;cmdline_url=ls%20-la\u{07}")
        #expect(vt.phase == .running)
        vt.feed("\u{1b}]133;D;0\u{07}")
        #expect(vt.phase == .prompt)
    }

    @Test func eachCommandBecomesABlockWithItsExitCodeAndDuration() throws {
        var now = Date(timeIntervalSince1970: 100)
        let vt = try engine { now }
        vt.feed("\u{1b}]133;A\u{07}\u{1b}]133;B\u{07}\u{1b}]133;C;cmdline_url=echo%20%C3%B1and%C3%BA\u{07}ñandú\r\n")
        now = now.addingTimeInterval(1.5)
        vt.feed("\u{1b}]133;D;0\u{07}\u{1b}]133;A\u{07}\u{1b}]133;B\u{07}\u{1b}]133;C;cmdline_url=false\u{07}")
        vt.feed("\u{1b}]133;D;1\u{07}")

        #expect(vt.blocks.map(\.command) == ["echo ñandú", "false"])
        #expect(vt.blocks.map(\.exitCode) == [0, 1])
        #expect(vt.blocks.first?.duration == 1.5)
    }

    @Test func aRedrawnPromptWhileTypingKeepsInput() throws {
        let vt = try engine()
        vt.feed("\u{1b}]133;A\u{07}\u{1b}]133;B\u{07}")
        vt.feed("\u{1b}]133;A\u{07}")
        #expect(vt.phase == .input)
    }

    @Test func osc7GivesADecodedPath() throws {
        let vt = try engine()
        vt.feed("\u{1b}]7;file://\(TerminalEngine.localHost)/Users/ana/mis%20cosas\u{07}")
        #expect(vt.workingDirectory == "/Users/ana/mis cosas")
        vt.feed("\u{1b}]7;file://some-server/srv\u{07}")
        #expect(vt.workingDirectory == nil, "an ssh session's folder is not one on this machine")
    }

    @Test func titleComesFromOsc2() throws {
        let vt = try engine()
        vt.feed("\u{1b}]2;vim notes.md\u{07}")
        #expect(vt.title == "vim notes.md")
    }

    @Test func alternateScreenIsReported() throws {
        let vt = try engine()
        vt.feed("\u{1b}[?1049h")
        #expect(vt.isAltScreen)
        vt.feed("\u{1b}[?1049l")
        #expect(vt.isAltScreen == false)
    }

    @Test func theSnapshotHoldsTextColoursAndWideCells() throws {
        let vt = try engine()
        vt.apply(TerminalConfiguration())
        vt.feed("\u{1b}[31mrojo\u{1b}[0m 日本")
        let snapshot = vt.snapshot()
        #expect(snapshot.lines[0].hasPrefix("rojo 日本"))
        #expect(snapshot.rows[0][0].fg == TerminalTheme.dark.palette[1])
        #expect(snapshot.rows[0][5].width == 2)
        #expect(snapshot.rows[0][6].width == 0)
        #expect(snapshot.cursor?.x == 9)
    }

    @Test func pasteIsBracketedOnlyWhenAsked() throws {
        let vt = try engine()
        #expect(vt.pasteBytes("a\nb") == Array("a\rb".utf8))
        vt.feed("\u{1b}[?2004h")
        #expect(vt.pasteBytes("a\nb") == Array("\u{1b}[200~a\nb\u{1b}[201~".utf8))
    }

    @Test func keysGoThroughTheEncoder() throws {
        let vt = try engine()
        let enter = TerminalEngine.KeyInput(key: KeyMapping.key(0x24), mods: 0, text: "", unshifted: 0)
        #expect(vt.encode(enter) == [0x0D])
        let ctrlC = TerminalEngine.KeyInput(key: KeyMapping.key(0x08), mods: 1 << 1, text: "c", unshifted: 0x63)
        #expect(vt.encode(ctrlC) == [0x03])
        let up = TerminalEngine.KeyInput(key: KeyMapping.key(0x7E), mods: 0, text: "", unshifted: 0)
        #expect(vt.encode(up) == Array("\u{1b}[A".utf8))
    }

    @Test func optionAsAltSendsAnEscapePrefix() throws {
        let vt = try engine()
        var configuration = TerminalConfiguration()
        configuration.behavior.optionAsAlt = .both
        vt.apply(configuration)
        let altB = TerminalEngine.KeyInput(key: KeyMapping.key(0x0B), mods: 1 << 2, text: "b", unshifted: 0x62)
        #expect(vt.encode(altB) == Array("\u{1b}b".utf8))
    }
}
