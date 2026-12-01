import Foundation
import Testing

@testable import CarrierCore

// What a row's tooltip says: the lines as a pure value of a pane's facts, each present when its fact is known and absent when it is not, with no empty label,
// the names of the splits, and the Spanish words. How the card looks is checked in the running app against `--fixture`.

private let now = Date(timeIntervalSince1970: 1_000_000)

private func lines(_ facts: TerminalTooltipFacts, in language: (bundle: Bundle, locale: Locale) = english) -> [TerminalTooltipLine] {
    terminalTooltipLines(facts, now: now, bundle: language.bundle, locale: language.locale)
}

/// "Running · 12m", made by the status function, which a running pane gives with the fewest inputs.
private func runningStatus() -> TerminalStatus {
    terminalPaneStatus(TerminalPaneFacts(runningSince: now.addingTimeInterval(-12 * 60)), unread: false, now: now, time: TimeFormat(style: .relative, locale: english.locale), bundle: english.bundle)!
}

private let everything = TerminalTooltipFacts(
    folder: "/Users/diego/code/carrier/macos",
    process: PaneProcess(runningSince: now.addingTimeInterval(-12 * 60), ports: [3000], program: "pnpm", pid: 4821),
    status: runningStatus(),
    git: GitState(head: .branch("feat/terminal-sidebar"), changed: true, ahead: 2),
    last: TerminalLastCommand(command: "swift build", exitCode: 1, durationNanos: 42_000_000_000, endedAt: now.addingTimeInterval(-180)),
    ports: [3000, 3001], host: "staging.example.com", splits: ["claude", "zsh", "pnpm dev"])

struct TerminalTooltipTests {
    @Test func everyLineIsThereWhenEveryFactIsKnown() {
        let all = lines(everything)
        #expect(all.map(\.kind) == TerminalTooltipLine.Kind.allCases)
        #expect(all.map(\.label) == ["Folder", "Process", "Status", "Git", "Last command", "Ports", "Host", "Panes"])
        #expect(all.map(\.value) == [
            "/Users/diego/code/carrier/macos", "pnpm · PID 4821 · running 12m", "Running · 12m", "feat/terminal-sidebar", "swift build",
            ":3000, :3001", "staging.example.com", "claude\nzsh\npnpm dev",
        ])
        #expect(all.map(\.detail) == [nil, nil, nil, "Uncommitted changes · 2 commits to push", "exit 1 · 42s", nil, nil, nil])
    }

    @Test func aLineWhoseFactIsNotKnownIsNotShown() {
        let bare = lines(TerminalTooltipFacts(folder: "/tmp/api"))
        #expect(bare.map(\.kind) == [.folder])
        // each fact on its own brings only its own line
        #expect(lines(TerminalTooltipFacts(folder: "/tmp", process: PaneProcess(program: "node"))).map(\.kind) == [.folder, .process])
        #expect(lines(TerminalTooltipFacts(folder: "/tmp", git: GitState(head: .branch("main")))).map(\.kind) == [.folder, .git])
        #expect(lines(TerminalTooltipFacts(folder: "/tmp", ports: [8080])).map(\.kind) == [.folder, .ports])
        #expect(lines(TerminalTooltipFacts(folder: "/tmp", host: "build")).map(\.kind) == [.folder, .host])
        #expect(lines(TerminalTooltipFacts(folder: "/tmp", status: runningStatus())).map(\.kind) == [.folder, .status])
    }

    @Test func noLineHasAnEmptyLabelOrValue() {
        let odd = TerminalTooltipFacts(
            folder: "  ", process: PaneProcess(ports: [3000]), git: GitState(head: .branch("main")), ports: [], host: " ", splits: ["", "  "])
        let shown = lines(odd)
        #expect(shown.map(\.kind) == [.git])
        for line in lines(everything) + shown { #expect(line.label.isEmpty == false && line.value.isEmpty == false && line.detail != "") }
    }

    @Test func aProcessWithoutAPidOrAStartSaysWhatItKnows() {
        #expect(lines(TerminalTooltipFacts(folder: "/", process: PaneProcess(program: "vim")))[1].value == "vim")
        #expect(lines(TerminalTooltipFacts(folder: "/", process: PaneProcess(program: "vim", pid: 77)))[1].value == "vim · PID 77")
        #expect(lines(TerminalTooltipFacts(folder: "/", process: PaneProcess(runningSince: now.addingTimeInterval(-3_700), program: "vim")))[1].value == "vim · running 1h 01m")
        // nothing in the foreground is no process, whatever else the pane holds
        #expect(lines(TerminalTooltipFacts(folder: "/", process: PaneProcess(runningSince: now, pid: 5))).map(\.kind) == [.folder])
    }

    @Test func gitSaysItsBranchAndOnlyTheChangesItHas() {
        func git(_ state: GitState) -> TerminalTooltipLine { lines(TerminalTooltipFacts(folder: "/", git: state))[1] }
        #expect(git(GitState(head: .branch("main"))).detail == nil)
        #expect(git(GitState(head: .branch("main"), changed: true)).detail == "Uncommitted changes")
        #expect(git(GitState(head: .branch("main"), ahead: 1)).detail == "1 commit to push")
        #expect(git(GitState(head: .detached("a1b2c3d"))).value == "Detached at a1b2c3d")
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

    @Test func theSplitsAreNamedOnlyWhenThereAreSeveral() {
        #expect(lines(TerminalTooltipFacts(folder: "/", splits: ["zsh"])).map(\.kind) == [.folder])
        #expect(lines(TerminalTooltipFacts(folder: "/", splits: ["zsh", "logs"])).last?.value == "zsh\nlogs")
    }

    @Test func theWordsAreSaidInSpanish() {
        let all = lines(everything, in: spanish)
        #expect(all.map(\.label) == ["Carpeta", "Proceso", "Estado", "Git", "Último comando", "Puertos", "Host", "Paneles"])
        #expect(all[1].value == "pnpm · PID 4821 · lleva 12m")
        #expect(all[3].detail == "Cambios sin confirmar · 2 commits por subir")
        #expect(all[4].detail == "código 1 · 42s")
        #expect(lines(TerminalTooltipFacts(folder: "/", git: GitState(head: .branch("m"), ahead: 1)), in: spanish)[1].detail == "1 commit por subir")
    }
}

extension TerminalTooltipTests {
    /// The fixture is what the running app is looked at with, so between its terminals every line shows, for a terminal and for a split.
    @MainActor @Test func theFixtureShowsEachKindOfLineInSomeRow() async {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("carrier-tooltip-\(UUID().uuidString)").path
        defer { try? FileManager.default.removeItem(atPath: root) }
        let fixture = fixtureTerminals(home: root)
        let status = TerminalStatusModel()
        status.seed(lastCommands: fixture.lastCommands, unread: fixture.unread)
        let process = fixtureTerminalProcess(fixture.processes, status: status)
        let git = fixtureTerminalGit(home: root)
        let terminals = fixture.registry.standaloneTerminals()
        process.refresh(terminals.flatMap { $0.panes.map(\.id) })
        for terminal in terminals { await git.refresh(terminal.workingDirectory, force: true) }
        var terminalKinds: Set<TerminalTooltipLine.Kind> = []
        var splitKinds: Set<TerminalTooltipLine.Kind> = []
        for terminal in terminals {
            terminalKinds.formUnion(terminalTooltipLines(TerminalTooltipFacts(summary: terminal, git: git, status: status, process: process, now: Date()), now: Date()).map(\.kind))
            for pane in terminal.panes {
                splitKinds.formUnion(terminalTooltipLines(TerminalTooltipFacts(pane: pane, in: terminal, git: git, status: status, process: process, now: Date()), now: Date()).map(\.kind))
            }
        }
        #expect(terminalKinds == Set(TerminalTooltipLine.Kind.allCases))
        // a split's own tooltip never lists the terminal's panes
        #expect(splitKinds == Set(TerminalTooltipLine.Kind.allCases).subtracting([.panes]))
    }
}
