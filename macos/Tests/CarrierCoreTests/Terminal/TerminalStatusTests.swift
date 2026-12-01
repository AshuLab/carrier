import Foundation
import Testing

@testable import CarrierCore

// What a terminal's row says it did: the status function as a pure value (the order of weight, Small's filter), `TerminalSeen` (set by a command that
// ended, cleared by opening, never for the open one), the group's pills and the Spanish words. `SessionSeenTests` is the shape of the second.

private let now = Date(timeIntervalSince1970: 1_000_000)
private let en = TimeFormat(style: .relative, locale: english.locale)
private let es = TimeFormat(style: .relative, locale: spanish.locale)

private func ended(_ command: String? = "swift build", exit: Int? = 0, minutesAgo: Double = 2) -> TerminalLastCommand {
    TerminalLastCommand(command: command, exitCode: exit, durationNanos: 5_000_000_000, endedAt: now.addingTimeInterval(-minutesAgo * 60))
}

private func status(_ facts: TerminalPaneFacts, unread: Bool = false, time: TimeFormat = en) -> TerminalStatus? {
    terminalPaneStatus(facts, unread: unread, now: now, time: time, bundle: time.locale == spanish.locale ? spanish.bundle : english.bundle)
}

struct TerminalStatusTests {
    @Test func eachStateSaysItsWordsWithItsSymbolAndTime() {
        #expect(status(TerminalPaneFacts(need: .claude(reason: nil)))?.text == "Needs you")
        #expect(status(TerminalPaneFacts(need: .claude(reason: "permission prompt")))?.text == "Needs you · permission prompt")
        #expect(status(TerminalPaneFacts(need: .attention))?.text == "Needs attention")
        #expect(status(TerminalPaneFacts(last: ended(exit: 1, minutesAgo: 3)))?.text == "✗ exit 1 · 3m")
        #expect(status(TerminalPaneFacts(last: ended(minutesAgo: 2)), unread: true)?.text == "Done · 2m")
        #expect(status(TerminalPaneFacts(runningSince: now.addingTimeInterval(-12 * 60)))?.text == "Running · 12m")
        #expect(status(TerminalPaneFacts(last: ended("swift build", minutesAgo: 2)))?.text == "✓ swift build · 2m")
        #expect(status(TerminalPaneFacts(last: ended(nil)))?.text == "✓ Command · 2m")
        #expect(status(TerminalPaneFacts()) == nil)
    }

    @Test func theOrderOfWeightIsNeedsYouFailedDoneRunningLastCommand() {
        let failed = ended(exit: 2)
        let since = now.addingTimeInterval(-60)
        var facts = TerminalPaneFacts(need: .attention, runningSince: since, last: failed)
        #expect(status(facts, unread: true)?.kind == .needsYou)
        facts.need = nil
        #expect(status(facts, unread: true)?.kind == .failed)
        facts.last = ended()
        #expect(status(facts, unread: true)?.kind == .done)
        #expect(status(facts)?.kind == .running)
        facts.runningSince = nil
        #expect(status(facts)?.kind == .lastCommand)
        // the kinds compare in that order too, for a terminal with several panes
        #expect(TerminalStatus.Kind.lastCommand < .running && TerminalStatus.Kind.running < .done && TerminalStatus.Kind.done < .failed && TerminalStatus.Kind.failed < .needsYou)
    }

    @Test func aCommandThatEndedWithoutAnExitCodeIsNotFailed() {
        #expect(status(TerminalPaneFacts(last: ended(exit: nil)))?.kind == .lastCommand)
        #expect(status(TerminalPaneFacts(last: ended(exit: 0)))?.kind == .lastCommand)
    }

    @Test func smallShowsTheStatusOnlyForNeedsYouFailedAndDone() {
        #expect(status(TerminalPaneFacts(need: .attention))?.matters == true)
        #expect(status(TerminalPaneFacts(last: ended(exit: 1)))?.matters == true)
        #expect(status(TerminalPaneFacts(last: ended()), unread: true)?.matters == true)
        #expect(status(TerminalPaneFacts(runningSince: now))?.matters == false)
        #expect(status(TerminalPaneFacts(last: ended()))?.matters == false)
    }

    @Test func aTerminalMarkedUnreadWithNoCommandYetSaysDoneAlone() {
        #expect(status(TerminalPaneFacts(), unread: true)?.text == "Done")
    }

    @Test func aTerminalTakesTheHeaviestStatusOfItsPanesAndTheFirstWinsATie() {
        let panes = [TerminalPaneFacts(last: ended("a")), TerminalPaneFacts(last: ended("b", exit: 1)), TerminalPaneFacts(last: ended("c", exit: 1, minutesAgo: 9))]
        let result = terminalStatus(panes: panes, unread: false, now: now, time: en, bundle: english.bundle)
        #expect(result?.text == "✗ exit 1 · 2m")
        // unread belongs to the panes that ended a command, so a pane with none does not say Done beside one that did
        let mixed = [TerminalPaneFacts(), TerminalPaneFacts(last: ended())]
        #expect(terminalStatus(panes: mixed, unread: true, now: now, time: en, bundle: english.bundle)?.text == "Done · 2m")
        #expect(terminalStatus(panes: [], unread: false, now: now, time: en, bundle: english.bundle) == nil)
    }

    @Test func aScreenReaderGetsWordsInPlaceOfSymbols() {
        #expect(status(TerminalPaneFacts(last: ended(exit: 1)))?.spoken == "Failed with exit 1, 2 minutes ago")
        #expect(status(TerminalPaneFacts(last: ended("swift build")))?.spoken == "swift build finished, 2 minutes ago")
        #expect(status(TerminalPaneFacts(last: ended()), unread: true)?.spoken == "Done, 2 minutes ago")
    }

    // MARK: TerminalSeen

    @Test func aCommandThatEndsInAnotherTerminalMarksItUnreadAndOpeningItClearsIt() {
        var seen = TerminalSeen()
        let a = UUID(), b = UUID()
        seen.commandFinished(in: a, viewing: b)
        #expect(seen.unread == [a])
        seen.open(a)
        #expect(seen.unread.isEmpty)
    }

    @Test func aCommandThatEndsInTheOpenTerminalLeavesItRead() {
        var seen = TerminalSeen()
        let a = UUID()
        seen.commandFinished(in: a, viewing: a)
        #expect(seen.unread.isEmpty)
        // and the open one cannot be marked unread by hand either
        seen.markUnread(a, viewing: a)
        #expect(seen.unread.isEmpty)
        seen.markUnread(a, viewing: nil)
        #expect(seen.unread == [a])
    }

    @Test func theGoneAreForgotten() {
        var seen = TerminalSeen()
        let a = UUID(), b = UUID()
        seen.commandFinished(in: a, viewing: nil)
        seen.commandFinished(in: b, viewing: nil)
        seen.keep([b])
        #expect(seen.unread == [b])
    }

    // MARK: what makes a pane need the person

    @MainActor @Test func aClaudeThatWaitsSaysWhatForAndGoesBackWhenAnswered() {
        var registry = TerminalRegistry()
        _ = registry.openTab(owner: .terminal(UUID()), spec: TerminalLaunchSpec(workingDirectory: "/tmp", title: "claude"))
        let terminal = registry.standaloneTerminals()[0]
        let pane = terminal.activeTab.activePaneId
        let model = TerminalStatusModel()
        model.setRunning(since: now.addingTimeInterval(-600), pane: pane)
        #expect(model.status(of: terminal, now: now, time: en, bundle: english.bundle)?.text == "Running · 10m")
        model.setClaudeWait(ClaudeWait(reason: "permission prompt"), pane: pane)
        let waiting = model.status(of: terminal, now: now, time: en, bundle: english.bundle)
        #expect(waiting?.text == "Needs you · permission prompt" && waiting?.kind == .needsYou)
        #expect(model.pills(of: [terminal], now: now) == TerminalPills(needsYou: 1, failed: 0, done: 0))
        // answered: it is what it was before
        model.setClaudeWait(nil, pane: pane)
        #expect(model.status(of: terminal, now: now, time: en, bundle: english.bundle)?.text == "Running · 10m")
    }

    @MainActor @Test func aBellOnAPaneNobodyLooksAtIsPlainAttentionAndAClaudeKeepsItsReason() {
        var registry = TerminalRegistry()
        _ = registry.openTab(owner: .terminal(UUID()), spec: TerminalLaunchSpec(workingDirectory: "/tmp", title: "codex"))
        let terminal = registry.standaloneTerminals()[0]
        let pane = terminal.activeTab.activePaneId
        let model = TerminalStatusModel()
        #expect(model.status(of: terminal, now: now, time: en, bundle: english.bundle) == nil)
        model.setAttention(true, pane: pane)
        #expect(model.status(of: terminal, now: now, time: en, bundle: english.bundle)?.text == "Needs attention")
        #expect(model.status(ofPane: pane, in: terminal, now: now, time: en, bundle: english.bundle)?.kind == .needsYou)
        model.setClaudeWait(ClaudeWait(reason: nil), pane: pane)
        #expect(model.status(of: terminal, now: now, time: en, bundle: english.bundle)?.text == "Needs you")
        model.setClaudeWait(nil, pane: pane)
        // focusing the pane takes it back, and a pane that is gone leaves nothing behind
        model.setAttention(false, pane: pane)
        #expect(model.status(of: terminal, now: now, time: en, bundle: english.bundle) == nil)
        model.setAttention(true, pane: pane)
        model.setClaudeWait(ClaudeWait(reason: "question"), pane: pane)
        model.keep(terminals: [], panes: [])
        #expect(model.attention.isEmpty && model.claudeWaits.isEmpty)
    }

    @MainActor @Test func aSplitThatRunsAProcessSaysRunning() throws {
        var registry = TerminalRegistry()
        let id = UUID()
        let tab = registry.openTab(owner: .terminal(id), spec: TerminalLaunchSpec(workingDirectory: "/tmp/a", title: "a"))
        let split = registry.splitPane(tab.activePaneId, edge: .trailing, spec: TerminalLaunchSpec(workingDirectory: "/tmp/b"), activate: false)
        let second = try #require(split).id
        let summary = try #require(registry.standaloneTerminal(id: id))
        let model = TerminalStatusModel()
        model.setRunning(since: now.addingTimeInterval(-600), pane: second)
        #expect(model.status(ofPane: second, in: summary, now: now, time: en, bundle: english.bundle)?.text == "Running · 10m")
        #expect(model.status(ofPane: tab.activePaneId, in: summary, now: now, time: en, bundle: english.bundle) == nil)
    }

    // MARK: the model the rows read

    @MainActor @Test func theModelMarksTheTerminalsNobodyIsLookingAtAndCountsTheirPills() {
        var registry = TerminalRegistry()
        for index in 0..<3 { _ = registry.openTab(owner: .terminal(UUID()), spec: TerminalLaunchSpec(workingDirectory: "/tmp/t\(index)", title: "t\(index)")) }
        let terminals = registry.standaloneTerminals()
        let pane = { (index: Int) in terminals[index].activeTab.activePaneId }
        let model = TerminalStatusModel()
        model.view(terminals[0].id)
        model.commandFinished(pane: pane(0), terminal: terminals[0].id, exitCode: 0, durationNanos: 1, command: "ls", at: now)
        model.commandFinished(pane: pane(1), terminal: terminals[1].id, exitCode: 0, durationNanos: 1, command: "ls", at: now)
        model.commandFinished(pane: pane(2), terminal: terminals[2].id, exitCode: 1, durationNanos: 1, command: "false", at: now)
        // the open one is seen as it moves, the others are unread
        #expect(model.isUnread(terminals[0].id) == false && model.isUnread(terminals[1].id) && model.isUnread(terminals[2].id))
        #expect(model.pills(of: terminals, now: now) == TerminalPills(needsYou: 0, failed: 1, done: 1))
        #expect(model.status(of: terminals[1], now: now, time: en, bundle: english.bundle)?.text == "Done · now")
        // opening it reads it, and Mark as Unread is offered for every terminal but the open one
        model.view(terminals[1].id)
        #expect(model.isUnread(terminals[1].id) == false)
        #expect(model.canMarkUnread(terminals[1].id) == false && model.canMarkUnread(terminals[0].id))
        model.markUnread(terminals[0].id)
        #expect(model.isUnread(terminals[0].id))
        // a terminal that is gone leaves nothing
        model.keep(terminals: [terminals[0].id], panes: [pane(0)])
        #expect(model.lastCommands.keys.sorted { $0.uuidString < $1.uuidString } == [pane(0)] && model.isUnread(terminals[2].id) == false)
    }

    @MainActor @Test func aSplitSaysItsOwnStatusAndTheUnreadMarkIsOnTheSplitThatEndedACommand() throws {
        var registry = TerminalRegistry()
        let id = UUID()
        let tab = registry.openTab(owner: .terminal(id), spec: TerminalLaunchSpec(workingDirectory: "/tmp/a", title: "a"))
        let split = registry.splitPane(tab.activePaneId, edge: .trailing, spec: TerminalLaunchSpec(workingDirectory: "/tmp/b"), activate: false)
        let second = try #require(split).id
        let summary = try #require(registry.standaloneTerminal(id: id))
        let model = TerminalStatusModel()
        let say = { (pane: UUID) in model.status(ofPane: pane, in: summary, now: now, time: en, bundle: english.bundle) }
        #expect(say(tab.activePaneId) == nil && say(second) == nil)
        // marked unread by hand with nothing ended: the active split says Done, the other nothing
        model.markUnread(id)
        #expect(say(tab.activePaneId)?.text == "Done" && say(second) == nil)
        // a command ended in the second split: it carries the mark and the first split says nothing
        model.commandFinished(pane: second, terminal: id, exitCode: 1, durationNanos: 1, command: "false", at: now)
        #expect(say(second)?.text == "✗ exit 1 · now" && say(tab.activePaneId) == nil)
        #expect(model.status(of: summary, now: now, time: en, bundle: english.bundle)?.kind == .failed)
    }

    // MARK: the menu

    @Test func aTabAndASplitHaveTheirOwnMenusAndOnlyATerminalOffersTheOthers() {
        let tab = terminalTabMenu(bundle: english.bundle, locale: english.locale)
        #expect(tab.map { $0.map(\.title) } == [["Rename Tab"], ["Close Tab"]])
        #expect(tab.flatMap { $0 }.map(\.action) == [.renameTerminal, .close])
        let pane = terminalPaneMenu(bundle: english.bundle, locale: english.locale)
        #expect(pane.map { $0.map(\.title) } == [["Rename Pane", "Duplicate Pane"], ["Close Pane"]])
        #expect(pane.flatMap { $0 }.map(\.action) == [.renameTerminal, .duplicate, .close])
        #expect(pane[1][0].destructive)
        // Duplicate is a terminal's too, and not of a selection of several
        let layout = TerminalSidebarLayout()
        #expect(terminalMenu(terminal: UUID(), layout: layout)[0].map(\.action) == [.open, .newTab, .duplicate])
        #expect(terminalMenu(terminal: UUID(), layout: layout, selection: [UUID(), UUID()]).flatMap { $0 }.contains { $0.action == .duplicate } == false)
    }

    @Test func markAsUnreadIsOfferedOnlyWhenAskedFor() {
        let layout = TerminalSidebarLayout()
        let without = terminalMenu(terminal: UUID(), layout: layout, bundle: english.bundle, locale: english.locale)
        #expect(without.flatMap { $0 }.contains { $0.action == .markUnread } == false)
        let with = terminalMenu(terminal: UUID(), layout: layout, marksUnread: true, bundle: english.bundle, locale: english.locale)
        #expect(with.map { $0.map(\.title) } == [["Open", "New Tab", "Duplicate"], ["Rename", "Pin"], ["Change Icon…", "Move to Group"], ["Mark as Unread"], ["Close"]])
    }

    // MARK: Spanish

    @Test func theWordsAreSaidInSpanish() {
        #expect(status(TerminalPaneFacts(need: .claude(reason: nil)), time: es)?.text == "Te necesita")
        #expect(status(TerminalPaneFacts(need: .claude(reason: "permission prompt")), time: es)?.text == "Te necesita · permission prompt")
        #expect(status(TerminalPaneFacts(need: .attention), time: es)?.text == "Pide atención")
        #expect(status(TerminalPaneFacts(last: ended(exit: 1, minutesAgo: 3)), time: es)?.text == "✗ código 1 · 3 min")
        #expect(status(TerminalPaneFacts(last: ended()), unread: true, time: es)?.text == "Lista · 2 min")
        #expect(status(TerminalPaneFacts(runningSince: now.addingTimeInterval(-12 * 60)), time: es)?.text == "En marcha · 12 min")
        #expect(status(TerminalPaneFacts(last: ended("swift build")), time: es)?.text == "✓ swift build · 2 min")
        #expect(status(TerminalPaneFacts(last: ended(nil)), time: es)?.text == "✓ Comando · 2 min")
        #expect(status(TerminalPaneFacts(last: ended(exit: 1)), time: es)?.spoken.hasPrefix("Falló con código 1") == true)
        let menu = terminalMenu(terminal: UUID(), layout: TerminalSidebarLayout(), marksUnread: true, bundle: spanish.bundle, locale: spanish.locale)
        #expect(menu[3][0].title == "Marcar como no leída")
        let b = spanish.bundle, l = spanish.locale
        #expect(Copy.terminalGroupPillNeedsYou(count: 1, bundle: b, locale: l) == "1 te necesita")
        #expect(Copy.terminalGroupPillNeedsYou(count: 3, bundle: b, locale: l) == "3 te necesitan")
        #expect(Copy.terminalGroupPillFailed(count: 1, bundle: b, locale: l) == "1 falló")
        #expect(Copy.terminalGroupPillFailed(count: 2, bundle: b, locale: l) == "2 fallaron")
        #expect(Copy.terminalGroupPillDone(count: 1, bundle: b, locale: l) == "1 lista")
        #expect(Copy.terminalGroupPillDone(count: 2, bundle: b, locale: l) == "2 listas")
        #expect(TerminalPills(needsYou: 1, failed: 2, done: 0).spoken(bundle: b, locale: l) == ["1 te necesita", "2 fallaron"])
        #expect(TerminalPills(needsYou: 1, failed: 2, done: 0).spoken(bundle: english.bundle, locale: english.locale) == ["1 needs you", "2 failed"])
    }
}
