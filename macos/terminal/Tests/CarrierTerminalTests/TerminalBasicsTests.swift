@testable import CarrierTerminal
import AppKit
import Carbon.HIToolbox
import Foundation
import Testing

/// What a program asks of the terminal beyond drawing: focus reports, held frames, the clipboard; and find.
@MainActor
struct TerminalBasicsTests {
    private func feed(_ vt: TerminalEngine, _ text: String) {
        Array(text.utf8).withUnsafeBytes { vt.feed($0) }
    }

    @Test func focusIsReportedOnlyToAProgramThatAsked() throws {
        let vt = try TerminalEngine(cols: 20, rows: 5)
        #expect(vt.focusBytes(focused: true).isEmpty)
        feed(vt, "\u{1b}[?1004h")
        #expect(vt.focusBytes(focused: true) == Array("\u{1b}[I".utf8))
        #expect(vt.focusBytes(focused: false) == Array("\u{1b}[O".utf8))
    }

    @Test func synchronizedOutputHoldsTheScreenUntilTheFrameEnds() throws {
        let vt = try TerminalEngine(cols: 20, rows: 5)
        feed(vt, "\u{1b}[?2026h")
        #expect(vt.isRenderHeld)
        feed(vt, "frame\u{1b}[?2026l")
        #expect(vt.isRenderHeld == false)
    }

    @Test func aHoldNeverLetGoIsEndedOnRequest() throws {
        let vt = try TerminalEngine(cols: 20, rows: 5)
        feed(vt, "\u{1b}[?2026h")
        vt.releaseRenderHold()
        #expect(vt.isRenderHeld == false)
        #expect(vt.mode(2026) == false)
    }

    /// Two marks for the same command (fish 4 and our hook) are one; a different command at the same spot (a line
    /// before it printed nothing) is the same command's next line.
    @Test func aRepeatedMarkAndANextLineAreToldApart() throws {
        let vt = try TerminalEngine(cols: 30, rows: 6)
        let a = "\u{1b}]133;A\u{07}", b = "\u{1b}]133;B\u{07}"
        feed(vt, a + b + "ls\r\n\u{1b}]133;C;cmdline_url=ls\u{07}\u{1b}]133;C;cmdline_url=ls\u{07}x\r\n\u{1b}]133;D;0\u{07}")
        feed(vt, a + b + "cd\r\n\u{1b}]133;C;cmdline_url=cd%20%2Ftmp\u{07}\u{1b}]133;C;cmdline_url=echo%20two\u{07}two\r\n\u{1b}]133;D;0\u{07}" + a + b)
        #expect(vt.blocks.map(\.command) == ["ls", "cd /tmp\necho two"])
    }

    @Test func aProgramCanCopyTextButNotReadTheClipboard() throws {
        let vt = try TerminalEngine(cols: 20, rows: 5)
        var copied: [String] = []
        vt.onClipboardWrite = { copied.append($0); return true }
        feed(vt, "\u{1b}]52;c;\(Data("hola ñandú".utf8).base64EncodedString())\u{07}")
        #expect(copied == ["hola ñandú"])
        var replies: [UInt8] = []
        vt.writeToPty = { replies += $0 }
        feed(vt, "\u{1b}]52;c;?\u{07}")
        #expect(replies.isEmpty, "a read request gets no answer")
    }

    @Test func findCountsEveryMatchAndHighlightsTheSelectedOne() throws {
        let vt = try TerminalEngine(cols: 20, rows: 5)
        // 30 lines: most of them are in the scrollback.
        feed(vt, (1...30).map { $0 % 10 == 0 ? "needle \($0)" : "hay \($0)" }.joined(separator: "\r\n"))
        vt.search("NEEDLE")
        while vt.stepSearch(for: 0.001) {}
        #expect(vt.searchState?.total == 3)
        #expect(vt.searchState?.isSearching == false)
        #expect(vt.searchState?.selected == nil)
        vt.selectNextMatch()
        #expect(vt.searchState?.selected == 0, "the newest first")
        let snapshot = vt.snapshot()
        let row = try #require(snapshot.lines.firstIndex { $0.hasPrefix("needle 30") })
        #expect(snapshot.searchCurrent[row] == [0...5])
        #expect(snapshot.searchMatches[row] == [0...5])
        vt.selectNextMatch()
        #expect(vt.searchState?.selected == 1)
        #expect(vt.snapshot().lines.contains { $0.hasPrefix("needle 20") }, "the match is scrolled into view")
        vt.search("")
        #expect(vt.searchState == nil)
        #expect(vt.snapshot().searchMatches.isEmpty)
    }

    @Test func zoomStepsAndTheSearchColoursAreSettings() throws {
        #expect(TerminalConfiguration.Appearance.fontSizeStep > 0)
        let json = #"{"appearance": {"theme": {"searchMatch": {"r": 1, "g": 2, "b": 3}}}, "behavior": {"clipboardWrite": "ask", "secureKeyboardEntry": "always"}}"#
        let configuration = try JSONDecoder().decode(TerminalConfiguration.self, from: Data(json.utf8))
        #expect(configuration.appearance.theme.searchColors.match == RGB(hex: 0x010203))
        #expect(configuration.appearance.theme.searchColors.current == configuration.appearance.theme.palette[11])
        #expect(configuration.behavior.clipboardWrite == .ask)
        #expect(TerminalConfiguration().behavior.clipboardWrite == .allow)
        #expect(configuration.behavior.secureKeyboardEntry == .always)
        #expect(TerminalConfiguration().behavior.secureKeyboardEntry == .passwords)
    }

    @Test func aPasswordPromptIsTold() async throws {
        var configuration = TerminalConfiguration()
        configuration.shell.path = "/bin/sh"
        configuration.shell.arguments = ["-c", "stty -echo; printf 'Password:'; read secret; stty echo; printf done; sleep 5"]
        let session = try TerminalSession(configuration: configuration)
        try session.start()
        defer { session.hangUp() }
        func wait(_ ok: () -> Bool) async throws {
            let deadline = Date().addingTimeInterval(60)
            while ok() == false, Date() < deadline { try await Task.sleep(for: .milliseconds(20)) }
        }
        try await wait { session.isReadingPassword }
        #expect(session.isReadingPassword)
        #expect(session.isSecureKeyboardEntryOn == false, "only while the pane has the keys")
        session.send("x\r")
        try await wait { session.isReadingPassword == false }
        #expect(session.isReadingPassword == false)
    }

    /// A long scrollback is searched a step at a time: each step stops at its budget, the count grows, and it ends.
    @Test func aLongScrollbackIsSearchedInSteps() throws {
        let vt = try TerminalEngine(cols: 40, rows: 10)
        var configuration = TerminalConfiguration()
        configuration.behavior.scrollbackBytes = 50_000_000
        vt.apply(configuration)
        feed(vt, (1...60_000).map { $0 % 100 == 0 ? "needle \($0)" : "hay hay hay hay hay \($0)" }.joined(separator: "\r\n"))
        vt.search("needle")
        var steps = 0
        while vt.stepSearch(for: 0.001) { steps += 1 }
        #expect(steps > 1, "more than one step")
        #expect(vt.searchState?.total == 600)
    }

    @Test func promptsAreJumpedToAndPagesScrolled() throws {
        let vt = try TerminalEngine(cols: 20, rows: 5)
        let a = "\u{1b}]133;A\u{07}", b = "\u{1b}]133;B\u{07}"
        for name in ["one", "two", "three"] {
            feed(vt, a + b + name + "\r\n\u{1b}]133;C;cmdline_url=\(name)\u{07}" + (1...8).map { "\(name) \($0)" }.joined(separator: "\r\n") + "\r\n\u{1b}]133;D;0\u{07}")
        }
        feed(vt, a + b)
        vt.jumpToPrompt(-1)
        #expect(vt.snapshot().lines.first?.hasPrefix("three") == true, "the newest command's prompt on top")
        vt.jumpToPrompt(-1)
        #expect(vt.snapshot().lines.first?.hasPrefix("two") == true)
        vt.jumpToPrompt(1)
        #expect(vt.snapshot().lines.first?.hasPrefix("three") == true)
        vt.jumpToPrompt(1)
        #expect(vt.isFollowingOutput, "past the newest: following the output again")
    }

    @Test func onlyAPasteThatWouldRunIsAsked() throws {
        let session = try TerminalSession(configuration: TerminalConfiguration())
        #expect(session.pasteNeedsConfirmation("ls") == false)
        #expect(session.pasteNeedsConfirmation("rm -rf build\nmake"))
        #expect(session.pasteNeedsConfirmation("one\r\ntwo"))
        Array("\u{1b}[?2004h".utf8).withUnsafeBytes { session.engine.feed($0) }
        #expect(session.pasteNeedsConfirmation("rm -rf build\nmake") == false, "bracketed: the shell gets it as one")
        var off = TerminalConfiguration()
        off.behavior.confirmUnsafePaste = false
        let quiet = try TerminalSession(configuration: off)
        #expect(quiet.pasteNeedsConfirmation("a\nb") == false)
    }

    @Test func scrollKeysAreTheUsualOnes() {
        func key(_ code: Int, _ flags: NSEvent.ModifierFlags) -> ScrollAction? {
            let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0, windowNumber: 0,
                                         context: nil, characters: "", charactersIgnoringModifiers: "", isARepeat: false,
                                         keyCode: UInt16(code))!
            return KeyMapping.scrollAction(for: event)
        }
        #expect(key(kVK_PageUp, .shift) == .pageUp)
        #expect(key(kVK_PageDown, .command) == .pageDown)
        #expect(key(kVK_Home, .command) == .top)
        #expect(key(kVK_End, .command) == .bottom)
        #expect(key(kVK_UpArrow, .command) == .previousPrompt)
        #expect(key(kVK_DownArrow, [.command, .function]) == .nextPrompt, "arrows carry the fn flag")
        #expect(key(kVK_PageUp, []) == nil, "a plain Page Up is the program's")
        #expect(key(kVK_UpArrow, []) == nil)
    }

    /// `allow` copies at once only in the pane with the keys; a background pane and `ask` ask; `deny` never copies; a
    /// program cannot pile questions up. The person's real clipboard is not touched.
    @Test func whoMayCopyToTheClipboard() throws {
        func session(_ policy: ClipboardWrite, focused: Bool) throws -> (TerminalSession, copied: () -> [String], asked: () -> [Bool], answer: (Bool) -> Void) {
            var configuration = TerminalConfiguration()
            configuration.behavior.clipboardWrite = policy
            let session = try TerminalSession(configuration: configuration)
            session.hasFocus = focused
            var copied: [String] = [], asked: [Bool] = [], pending: ((Bool) -> Void)?
            session.writeClipboard = { copied.append($0); return true }
            session.askToCopy = { _, unfocused, decide in asked.append(unfocused); pending = decide }
            return (session, { copied }, { asked }, { pending?($0) })
        }
        let osc52 = "\u{1b}]52;c;\(Data("secret".utf8).base64EncodedString())\u{07}"

        let inUse = try session(.allow, focused: true)
        feed(inUse.0.engine, osc52)
        #expect(inUse.copied() == ["secret"] && inUse.asked().isEmpty)

        let background = try session(.allow, focused: false)
        feed(background.0.engine, osc52)
        feed(background.0.engine, osc52)
        #expect(background.copied().isEmpty && background.asked() == [true], "asked once, the second dropped")
        background.answer(true)
        #expect(background.copied() == ["secret"])

        let ask = try session(.ask, focused: true)
        feed(ask.0.engine, osc52)
        ask.answer(false)
        #expect(ask.asked() == [false] && ask.copied().isEmpty)

        let deny = try session(.deny, focused: true)
        feed(deny.0.engine, osc52)
        #expect(deny.copied().isEmpty && deny.asked().isEmpty)
    }

    @Test func theQuestionShowsAShortCleanPreview() {
        #expect(TerminalSession.clipboardPreview("ls\u{1b}[31m") == "ls[31m")
        let long = (1...20).map { "line \($0)" }.joined(separator: "\n")
        let preview = TerminalSession.clipboardPreview(long)
        #expect(preview.split(separator: "\n").count == 6 && preview.hasSuffix("…"))
        #expect(TerminalSession.clipboardPreview(String(repeating: "x", count: 1000)).count == 301)
    }
}
