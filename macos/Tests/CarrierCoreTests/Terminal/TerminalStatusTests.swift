import Foundation
import Testing

@testable import CarrierCore

// What the tooltips read of what the shells said (`TerminalStatusModel.lastCommands`) and the menus of a terminal, a tab and a split.

struct TerminalStatusTests {
    @MainActor @Test func theModelKeepsTheLastCommandOfEachPaneAndForgetsTheGone() {
        let now = Date(timeIntervalSince1970: 1_000_000)
        let (a, b) = (UUID(), UUID())
        let model = TerminalStatusModel()
        model.commandFinished(pane: a, exitCode: 0, durationNanos: 1, command: "ls", at: now)
        model.commandFinished(pane: a, exitCode: 1, durationNanos: 2, command: "false", at: now)
        model.commandFinished(pane: b, exitCode: nil, durationNanos: 3, command: nil, at: now)
        #expect(model.lastCommands[a] == TerminalLastCommand(command: "false", exitCode: 1, durationNanos: 2, endedAt: now))
        #expect(model.lastCommands[b]?.exitCode == nil)
        model.forget(pane: b)
        #expect(model.lastCommands.keys.sorted { $0.uuidString < $1.uuidString } == [a])
        model.keep(panes: [])
        #expect(model.lastCommands.isEmpty)
    }

    @MainActor @Test func theModelKeepsTheLastBellAndNotificationOfEachPaneAndForgetsTheGone() {
        let now = Date(timeIntervalSince1970: 1_000_000)
        let (a, b) = (UUID(), UUID())
        let model = TerminalStatusModel()
        model.bell(pane: a, at: now)
        model.notice(pane: a, TerminalNotice(title: "t", body: "first", at: now))
        model.notice(pane: a, TerminalNotice(title: "t", body: "second", at: now))
        model.bell(pane: b, at: now)
        #expect(model.lastNotices[a]?.body == "second" && model.lastNotices[b] == nil)
        model.forget(pane: b)
        #expect(model.lastBells.keys.sorted { $0.uuidString < $1.uuidString } == [a])
        model.keep(panes: [])
        #expect(model.lastBells.isEmpty && model.lastNotices.isEmpty)
    }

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
        let menu = terminalMenu(terminal: UUID(), layout: layout, bundle: english.bundle, locale: english.locale)
        #expect(menu.map { $0.map(\.title) } == [["Open", "New Tab", "Duplicate"], ["Rename", "Pin"], ["Change Icon & Color…", "Move to Group"], ["Close"]])
    }
}
