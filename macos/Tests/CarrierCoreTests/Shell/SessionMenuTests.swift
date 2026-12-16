import Foundation
import Testing

@testable import CarrierCore

private func row(_ id: String, state: SessionState = .idle, archived: Bool = false, branch: String? = nil, workspace: String = "web") -> SessionRow {
    var row = SessionRow(id: id, title: "t", workspace: workspace, agent: "claude", state: state, updatedAt: Date(timeIntervalSince1970: 1_000), folder: "/Users/dev/web")
    row.archived = archived
    row.branch = branch
    return row
}

private func titles(_ sections: [[SessionMenuItem]]) -> [[String]] { sections.map { $0.map(\.title) } }

@Test func sendToSleepIsOfferedOnlyToASessionWhoseAgentIsIdleAndAwake() {
    let sleep = { (row: SessionRow) in sessionMenu(row, bundle: english.bundle, locale: english.locale).flatMap { $0 }.first { $0.title == "Send to sleep" } }
    #expect(sleep(row("a"))?.action == .sleep)
    // working and waiting end with Stop or an answer, an archived one has no agent, and one asleep already has nothing to close
    #expect(sleep(row("a", state: .working)) == nil && sleep(row("a", state: .waiting)) == nil && sleep(row("a", archived: true)) == nil)
    var asleep = row("a")
    asleep.asleep = true
    #expect(sleep(asleep) == nil)
    var background = row("a")
    background.background = [BackgroundTask(id: "t", kind: "bash", description: "make")]
    #expect(sleep(background) == nil)
}

@Test func aWorkspaceFilterKeepsThatWorkspaceAndHasAChip() {
    let filter = SessionFilter(workspaces: ["web"])
    #expect(filter.matches(row("a")) && filter.matches(row("b", workspace: "api")) == false)
    #expect(filter.chips().map { $0.title(bundle: english.bundle, locale: english.locale) } == ["web"] && filter.count == 1)
}

private func process(_ id: String, _ description: String) -> BackgroundTask { BackgroundTask(id: id, kind: "local_bash", description: description, agentWork: false) }

@Test func aSessionWithOnlyProcessesCanBeArchivedAndDeletedAndNamesWhatThatStops() {
    var running = row("a")
    #expect(processesStopped(running).isEmpty && archiveStopsQuestion(running, bundle: english.bundle, locale: english.locale) == nil)
    running.background = [process("p", "pnpm dev")]
    #expect(archiveBlock(running, bundle: english.bundle, locale: english.locale) == nil && deleteBlock(running, bundle: english.bundle, locale: english.locale) == nil)
    #expect(processesStopped(running).map(\.id) == ["p"])
    let question = archiveStopsQuestion(running, bundle: english.bundle, locale: english.locale)
    #expect(question == Question(title: "Archive \u{201C}t\u{201D}?", message: "This stops pnpm dev", confirm: "Archive"))
    #expect(deleteSessionQuestion(running, bundle: english.bundle, locale: english.locale).message == "This stops pnpm dev\nIts transcript is removed and cannot be brought back.")
    running.background = [process("p", "pnpm dev"), process("q", "tsc"), process("r", "vitest")]
    #expect(processesStopped(running).map(\.id) == ["p", "q", "r"])
    #expect(archiveStopsQuestion(running, bundle: english.bundle, locale: english.locale)?.message == "This stops pnpm dev, tsc, vitest")
    running.background.append(process("s", "build"))
    running.background.append(process("u", "watch"))
    #expect(archiveStopsQuestion(running, bundle: english.bundle, locale: english.locale)?.message == "This stops pnpm dev, tsc, vitest +2 more")
    // a session the host refuses anyway stops nothing
    running.state = .working
    #expect(processesStopped(running).isEmpty)
    running.state = .waiting
    #expect(processesStopped(running).isEmpty)
    #expect(sessionMenu(row("a"), bundle: english.bundle, locale: english.locale).flatMap { $0 }.first { $0.title == "Archive" }?.disabledReason == nil)
}

