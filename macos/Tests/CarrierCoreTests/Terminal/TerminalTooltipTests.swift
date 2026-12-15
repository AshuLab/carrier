import Foundation
import Testing

@testable import CarrierCore

// What a row's tooltip says: the lines as a pure value of a pane's facts, each present when its fact is known and absent when it is not, with no empty label,
// the names of the splits, and the Spanish words. How the card looks is checked in the running app against `--fixture`.

private let now = Date(timeIntervalSince1970: 1_000_000)

private func lines(_ facts: TerminalTooltipFacts, in language: (bundle: Bundle, locale: Locale) = english) -> [TerminalTooltipLine] {
    terminalTooltipLines(facts, now: now, bundle: language.bundle, locale: language.locale)
}

private let everything = TerminalTooltipFacts(
    folder: "/Users/diego/code/carrier/macos",
    process: PaneProcess(runningSince: now.addingTimeInterval(-12 * 60), program: "pnpm", pid: 4821),
    last: TerminalLastCommand(command: "swift build", exitCode: 1, durationNanos: 42_000_000_000, endedAt: now.addingTimeInterval(-180)),
    host: "staging.example.com", splits: ["claude", "zsh", "pnpm dev"])

struct TerminalTooltipTests {
    @Test func everyLineIsThereWhenEveryFactIsKnown() {
        let all = lines(everything)
        #expect(all.map(\.kind) == TerminalTooltipLine.Kind.allCases)
        #expect(all.map(\.label) == ["Folder", "Process", "Last command", "Host", "Panes"])
        #expect(all.map(\.value) == [
            "/Users/diego/code/carrier/macos", "pnpm · PID 4821 · running 12m", "swift build", "staging.example.com", "claude\nzsh\npnpm dev",
        ])
        #expect(all.map(\.detail) == [nil, nil, "exit 1 · 42s", nil, nil])
    }

    @Test func noLineHasAnEmptyLabelOrValue() {
        let odd = TerminalTooltipFacts(
            folder: "  ", process: PaneProcess(), host: " ", splits: ["", "  "])
        let shown = lines(odd)
        #expect(shown.isEmpty)
        for line in lines(everything) + shown { #expect(line.label.isEmpty == false && line.value.isEmpty == false && line.detail != "") }
    }

    @Test func theLastCommandSaysItsExitCodeAndDurationWhenKnown() {
        func last(_ command: String?, exit: Int?, nanos: UInt64) -> TerminalTooltipLine {
            lines(TerminalTooltipFacts(folder: "/", last: TerminalLastCommand(command: command, exitCode: exit, durationNanos: nanos, endedAt: now)))[1]
        }
        #expect(last("pnpm test", exit: 0, nanos: 3_000_000_000).detail == "exit 0 · 3s")
        #expect(last("pnpm test", exit: nil, nanos: 125_000_000_000).detail == "2m")
        #expect(last(nil, exit: 2, nanos: 0).value == "Command")
        #expect(last("  ", exit: 2, nanos: 0).value == "Command")
    }
}
