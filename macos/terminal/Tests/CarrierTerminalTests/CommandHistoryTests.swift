@testable import CarrierTerminal
import Foundation
import Testing

/// The editor's history: zsh's file read as zsh wrote it, ↑/↓ by prefix, and Ctrl+R's search.
struct CommandHistoryTests {
    private func history(_ commands: [String], limit: Int = 100) -> CommandHistory {
        var history = CommandHistory(limit: limit)
        commands.forEach { history.add($0) }
        return history
    }

    @Test func aRepeatMovesToTheNewestPlaceAndTheLimitDropsTheOldest() {
        let kept = history(["ls", "cd x", "ls", "git status"], limit: 2)
        #expect(kept.entries == ["ls", "git status"])
    }

    @Test func emptyCommandsAndOnesStartingWithASpaceAreNotKept() {
        #expect(history(["", "   ", " secret --token x", "ls\n"]).entries == ["ls"])
        #expect(history(["ls"], limit: 0).entries.isEmpty, "0 turns it off")
    }

    @Test func theFileGoesBeforeWhatRanHere() {
        var kept = history(["git status", "make"])
        kept.prepend(["ls", "make", "cd x"])
        #expect(kept.entries == ["ls", "cd x", "git status", "make"])
    }

    @Test func upAndDownWalkOnlyTheCommandsStartingWithWhatWasTyped() {
        let kept = history(["git status", "ls", "git push", "git"])
        // From the newest: "git" itself is what was typed, so it is skipped.
        let first = kept.older(than: nil, prefix: "git")
        #expect(first.map { kept.entries[$0] } == "git push")
        let second = first.flatMap { kept.older(than: $0, prefix: "git") }
        #expect(second.map { kept.entries[$0] } == "git status")
        #expect(second.flatMap { kept.older(than: $0, prefix: "git") } == nil, "nothing older")
        #expect(second.flatMap { kept.newer(than: $0, prefix: "git") } == first)
        #expect(kept.older(than: nil, prefix: "").map { kept.entries[$0] } == "git", "nothing typed: every command")
    }

    @Test func searchListsTheNewestFirstIgnoringCase() {
        let kept = history(["git status", "ls", "Git push"])
        #expect(kept.search("git", limit: 10) == ["Git push", "git status"])
        #expect(kept.search("", limit: 2) == ["Git push", "ls"])
        #expect(kept.search("nothing", limit: 10).isEmpty)
    }

    @Test func zshFilesAreReadPlainExtendedMultiLineAndMetafied() {
        // "→" is E2 86 92; zsh writes 86 and 92 (in its meta range) as 0x83 then the byte ^ 0x20.
        let data = Data("ls -la\n: 1700000000:0;git status\n: 1700000001:2;for i in 1 2; do\\\necho $i\\\ndone\necho ".utf8)
            + Data([0xE2, 0x83, 0x86 ^ 0x20, 0x83, 0x92 ^ 0x20]) + Data("\n: 99:0;: not a timestamp ; kept\n".utf8)
        #expect(CommandHistory.parseZsh(data) == [
            "ls -la", "git status", "for i in 1 2; do\necho $i\ndone", "echo →", ": not a timestamp ; kept",
        ])
    }

    @Test func onlyTheTailOfABigFileIsReadAndNeverAnythingButARegularFile() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appendingPathComponent("history")
        try Data("first-command\nsecond\nthird\n".utf8).write(to: file)
        // 12 bytes from the end land inside "second": that cut line is dropped.
        #expect(CommandHistory.read(at: file.path, shell: .zsh, maxBytes: 12) == ["third"])
        #expect(CommandHistory.read(at: file.path, shell: .zsh, maxBytes: 1_000) == ["first-command", "second", "third"])
        #expect(CommandHistory.read(at: folder.path, shell: .zsh, maxBytes: 1_000).isEmpty, "a folder")
        #expect(CommandHistory.read(at: "/dev/zero", shell: .zsh, maxBytes: 1_000).isEmpty, "a device would never end")
        #expect(CommandHistory.read(at: folder.appendingPathComponent("missing").path, shell: .zsh, maxBytes: 1_000).isEmpty)
    }
}

/// Reading and merging a big or linked history file.
struct CommandHistoryFileTests {
    @Test func aBigFileMergesQuicklyAndKeepsTheNewest() {
        var history = CommandHistory(limit: 10_000)
        history.add("newest here")
        let file = (0..<100_000).map { "command \($0 % 20_000)" }
        let start = Date()
        history.prepend(file)
        #expect(Date().timeIntervalSince(start) < 1, "one pass, not one scan per line")
        #expect(history.entries.count == 10_000)
        #expect(history.entries.last == "newest here")
        #expect(history.entries.first == "command 10001", "the oldest that still fits")
    }

    @Test func aLinkedFileIsFollowed() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appendingPathComponent("real"), link = folder.appendingPathComponent("link")
        try Data("ls\n".utf8).write(to: file)
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: file)
        #expect(CommandHistory.read(at: link.path, shell: .zsh, maxBytes: 1_000) == ["ls"])
    }
}
