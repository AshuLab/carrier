import Foundation
import Testing
@testable import CarrierCore

@Test func theToolbarButtonsToggleTheirOwnColumnOnly() {
    let shell = WindowShell()
    shell.toggleSidebar()
    #expect(shell.sidebarShown == false && shell.inspectorShown)
    shell.toggleInspector()
    #expect(shell.sidebarShown == false && shell.inspectorShown == false)
    shell.toggleSidebar()
    shell.toggleInspector()
    #expect(shell.sidebarShown && shell.inspectorShown)
}

@Test func eachSelectionSetsOrKeepsTheOpenSection() {
    let shell = WindowShell()
    let terminalId = UUID()
    for (next, opens) in [
        (Selection.carrier, OpenSection.carrier), (.sessions, .sessions), (.epic(repo: "acme/web", issue: 7), .carrier), (.session(SessionKey(thisMac: "s1")), .sessions),
        (.newSession, .sessions),
        (.terminals, .terminal), (.terminal(id: terminalId), .terminal),
        (.archive, .archive),
    ] {
        shell.open = nil
        shell.selection = next
        #expect(shell.open == opens)
    }
    for (kept, next) in [(OpenSection.sessions as OpenSection?, Selection.usage), (.archive, .usage), (.terminal, .usage), (nil, .usage), (.carrier, .usage)] {
        shell.open = kept
        shell.selection = next
        #expect(shell.open == kept)
    }
}

@Test func sessionTerminalDrawerTogglesPerOwnerAndClearsOnReset() {
    let shell = WindowShell()
    let sessionOne = TerminalOwner.session(SessionKey(thisMac: "s1"))
    let sessionTwo = TerminalOwner.session(SessionKey(thisMac: "s2"))
    let epicOwner = TerminalOwner.epic(repo: "org/repo", issue: 42)
    #expect(shell.isTerminalDrawerOpen(for: sessionOne) == false)
    shell.toggleTerminalDrawer(for: sessionOne)
    #expect(shell.isTerminalDrawerOpen(for: sessionOne))
    #expect(shell.isTerminalDrawerOpen(for: sessionTwo) == false)
    #expect(shell.isTerminalDrawerOpen(for: epicOwner) == false)
    shell.toggleTerminalDrawer(for: epicOwner)
    #expect(shell.isTerminalDrawerOpen(for: epicOwner))
    shell.setTerminalDrawerOpen(false, for: sessionOne)
    #expect(shell.isTerminalDrawerOpen(for: sessionOne) == false)
    shell.setTerminalDrawerOpen(true, for: sessionTwo)
    shell.reset()
    #expect(shell.isTerminalDrawerOpen(for: sessionTwo) == false)
    #expect(shell.isTerminalDrawerOpen(for: epicOwner) == false)
}

@Test func aSessionChosenFromTheArchiveListKeepsArchiveOpen() {
    let shell = WindowShell(open: .archive)
    shell.chooseArchived(SessionKey(thisMac: "s1"))
    #expect(shell.selection == .session(SessionKey(thisMac: "s1")))
    #expect(shell.open == .archive)
}

private func freshTable() -> ShortcutTable {
    let suite = "shortcuts-\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suite)!
    defaults.removePersistentDomain(forName: suite)
    return ShortcutTable(defaults: defaults)
}

@Test func commandAndANumberOrFSelectOrSearch() {
    let table = freshTable()
    // ⌘1 is free since Home went away
    #expect(shortcutAction(key: "1", modifiers: .command, in: table) == nil)
    #expect(shortcutAction(key: "2", modifiers: .command, in: table) == .select(.sessions))
    #expect(shortcutAction(key: "3", modifiers: .command, in: table) == .select(.terminals))
    #expect(shortcutAction(key: "4", modifiers: .command, in: table) == .select(.carrier))
    #expect(shortcutAction(key: "n", modifiers: .command, in: table) == .select(.newSession))
    #expect(shortcutAction(key: "f", modifiers: .command, in: table) == .search)
    #expect(shortcutAction(key: "F", modifiers: .command, in: table) == .search)
}

@Test func theArchiveAndSessionShortcutsRunTheirActions() {
    let table = freshTable()
    #expect(shortcutAction(key: "5", modifiers: .command, in: table) == .select(.archive))
    #expect(shortcutAction(key: KeyCombo.downArrow, modifiers: [.command, .option], in: table) == .nextSession)
    #expect(shortcutAction(key: KeyCombo.upArrow, modifiers: [.command, .option], in: table) == .previousSession)
    #expect(shortcutAction(key: "]", modifiers: .command, in: table) == .forward)
    #expect(shortcutAction(key: "[", modifiers: .command, in: table) == .back)
    #expect(shortcutAction(key: "a", modifiers: [.command, .shift], in: table) == .archiveSession)
    #expect(shortcutAction(key: "A", modifiers: [.command, .shift], in: table) == .archiveSession)
    #expect(shortcutAction(key: "a", modifiers: .command, in: table) == nil)
}

// the sidebar by workspace: api (a1 newest, a2), then web (w1); the archived one is not listed
private let fakeSessions = [
    SessionRow(id: "a2", title: "a2", workspace: "api", agent: "claude", state: .idle, updatedAt: Date(timeIntervalSince1970: 10)),
    SessionRow(id: "w1", title: "w1", workspace: "web", agent: "claude", state: .idle, updatedAt: Date(timeIntervalSince1970: 30)),
    SessionRow(id: "a1", title: "a1", workspace: "api", agent: "claude", state: .idle, updatedAt: Date(timeIntervalSince1970: 20)),
    SessionRow(id: "old", title: "old", workspace: "api", agent: "claude", state: .idle, updatedAt: Date(timeIntervalSince1970: 40), archived: true),
]

@Test func nextAndPreviousSessionDoNothingWithoutSessions() {
    let shell = WindowShell()
    shell.selection = .carrier
    shell.perform(.nextSession)
    shell.perform(.previousSession)
    #expect(shell.selection == .carrier)
}

@Test func theSelectionShortcutsActAsAClickDoes() {
    let shell = WindowShell()
    shell.open = nil
    shell.perform(.select(.sessions))
    #expect(shell.selection == .sessions && shell.open == .sessions)
    shell.perform(.select(.carrier))
    #expect(shell.selection == .carrier && shell.open == .carrier)
    shell.perform(.select(.newSession))
    #expect(shell.selection == .newSession && shell.open == .sessions)
}

@Test func searchAsksTheOpenSectionAndNothingWhenBothAreFolded() {
    let shell = WindowShell()
    shell.open = nil
    shell.perform(.search)
    #expect(shell.searchRequest == nil)
    shell.open = .sessions
    shell.perform(.search)
    #expect(shell.searchRequest?.section == .sessions)
    let first = shell.searchRequest
    shell.perform(.search)
    #expect(shell.searchRequest != first && shell.searchRequest?.section == .sessions)
    shell.open = .carrier
    shell.perform(.search)
    #expect(shell.searchRequest?.section == .carrier)
    shell.reset()
    #expect(shell.searchRequest == nil)
}

@Test func jumpingFromTheSubagentsListInASubagentViewReplacesAtTheSameLevelAndNoOpsForTheOpenOne() {
    let shell = WindowShell()
    shell.selection = .session(SessionKey(thisMac: "a"))
    let historyBefore = shell.history
    let list = aSubagentsList
    shell.subagentsList = list
    shell.jumpToSubagent("c1")
    shell.subagentHeader = SubagentHeader(title: "First", type: "Explore", state: .running, startedAt: 0, durationMs: nil)
    // choosing the already-open subagent leaves the view as it is
    shell.jumpToSubagent("c1")
    #expect(shell.subagents == ["c1"])
    #expect(shell.subagentsList == list)
    #expect(shell.subagentHeader?.title == "First")
    // choosing another replaces the open one at the conversation's level, so Back leaves for the conversation
    shell.jumpToSubagent("c2")
    #expect(shell.subagents == ["c2"])
    #expect(shell.subagentsList == list)
    #expect(shell.history == historyBefore)
    shell.leaveSubagent()
    #expect(shell.subagents.isEmpty)
    #expect(shell.subagentsList == list)
    // the window's back shortcut still leaves a subagent view along with the session
    shell.jumpToSubagent("c1")
    shell.subagentHeader = SubagentHeader(title: "First", type: "Explore", state: .running, startedAt: 0, durationMs: nil)
    shell.perform(.back)
    #expect(shell.selection == .newSession && shell.subagents.isEmpty && shell.subagentHeader == nil && shell.subagentsList == .empty)
}

@Test func backAndForwardWalkTheSelectionsVisitedAndAddNothingThemselves() {
    let shell = WindowShell()
    shell.selection = .sessions
    shell.selection = .session(SessionKey(thisMac: "s1"))
    #expect(shell.history.canGoBack && !shell.history.canGoForward)
    shell.goBack()
    #expect(shell.selection == .sessions && shell.history.canGoForward)
    shell.goBack()
    shell.goBack()
    #expect(shell.selection == .newSession && !shell.history.canGoBack)
    shell.goForward()
    shell.goForward()
    shell.goForward()
    #expect(shell.selection == .session(SessionKey(thisMac: "s1")) && !shell.history.canGoForward)
    // choosing from the middle drops what was ahead
    shell.goBack()
    shell.selection = .archive
    #expect(shell.history.places == [.newSession, .sessions, .archive] && !shell.history.canGoForward)
    shell.reset()
    #expect(!shell.history.canGoBack)
}

@Test func aClosedTerminalLeavesTheHistory() {
    let shell = WindowShell()
    let first = UUID(), second = UUID()
    shell.selection = .terminal(id: first)
    shell.selection = .terminal(id: second)
    // the window moves to the one left, then the terminal is forgotten
    shell.selection = .terminal(id: first)
    shell.terminalRemoved(second)
    #expect(shell.history.places == [.newSession, .terminal(id: first)])
    shell.goBack()
    #expect(shell.selection == .newSession)
}

@Test func commandPAsksForThePaletteAndEachAskIsAChangeTheViewCanSee() {
    let table = freshTable()
    #expect(shortcutAction(key: "p", modifiers: .command, in: table) == .palette)
    #expect(shortcutAction(key: "P", modifiers: .command, in: table) == .palette)
    #expect(shortcutAction(key: "p", modifiers: [.command, .shift], in: table) == nil)
    let shell = WindowShell()
    #expect(shell.paletteRequest == nil && shell.paletteOpen == false)
    shell.perform(.palette)
    #expect(shell.paletteRequest == PaletteRequest(count: 1))
    shell.perform(.palette)
    #expect(shell.paletteRequest == PaletteRequest(count: 2))
    shell.paletteOpen = true
    shell.reset()
    #expect(shell.paletteRequest == nil && shell.paletteOpen == false)
}

@Test func shiftCommandOAsksForTheQuickOpenOnlyOverASessionAndLeavesCommandPAlone() {
    let table = freshTable()
    #expect(shortcutAction(key: "o", modifiers: [.command, .shift], in: table) == .quickOpen)
    #expect(shortcutAction(key: "O", modifiers: [.command, .shift], in: table) == .quickOpen)
    #expect(shortcutAction(key: "o", modifiers: .command, in: table) == nil)
    #expect(shortcutAction(key: "p", modifiers: .command, in: table) == .palette)
    let shell = WindowShell()
    // a draft, and every page that is not a session, have no files to open
    for place: Selection in [.newSession, .sessions, .terminals, .carrier, .archive, .usage] {
        shell.selection = place
        shell.perform(.quickOpen)
    }
    #expect(shell.quickOpenRequest == nil && shell.paletteRequest == nil)
    shell.selection = .session(SessionKey(host: ServerChoice.thisMacID, id: "s"))
    shell.perform(.quickOpen)
    #expect(shell.quickOpenRequest == PaletteRequest(count: 1) && shell.paletteRequest == nil)
    shell.perform(.quickOpen)
    #expect(shell.quickOpenRequest == PaletteRequest(count: 2))
    shell.reset()
    #expect(shell.quickOpenRequest == nil)
}

// A session is its host and its id: two hosts with the same id are two sessions.

private func hostedRow(_ id: String, host: String, ago: TimeInterval = 0) -> SessionRow {
    SessionRow(id: id, host: host, title: id, workspace: "w", agent: "a", state: .idle, updatedAt: Date(timeIntervalSince1970: 1000 - ago))
}

@Test func twoHostsWithTheSameSessionIdAreSelectedRemovedAndWalkedAsTwoSessions() {
    let mine = SessionKey(thisMac: "s"), theirs = SessionKey(host: "casa", id: "s")
    let shell = WindowShell()
    shell.selection = .session(mine)
    #expect(shell.selection != .session(theirs))
    // the next session after This Mac's `s` is the other host's `s`, and back
    let rows = [hostedRow("s", host: ServerChoice.thisMacID), hostedRow("s", host: "casa", ago: 10)]
    shell.perform(.nextSession, sessions: rows)
    #expect(shell.selection == .session(theirs))
    shell.perform(.previousSession, sessions: rows)
    #expect(shell.selection == .session(mine))
    // archiving asks for the one that is open, by its key
    shell.perform(.archiveSession, sessions: rows)
    #expect(shell.archiveRequest?.session == mine)
    // one session going leaves the other where it was, in the selection and in the places walked
    shell.selection = .session(theirs)
    shell.sessionRemoved(mine)
    #expect(shell.selection == .session(theirs))
    #expect(shell.history.places.contains(.session(mine)) == false && shell.history.places.contains(.session(theirs)))
    shell.sessionRemoved(theirs)
    #expect(shell.selection == .newSession)
}

/// A list with one running subagent, to tell it from `.empty`.
private let aSubagentsList = SubagentsList(subagents: [Subagent(task: ChatEvent(id: 1, at: 0, kind: "task", callId: "c1", taskId: "t1", state: "started"))])

@Test func theScratchShortcutAsksTheAppToStartAScratchSessionAndTheWindowDoesNothingElse() {
    let shell = WindowShell()
    shell.selection = .carrier
    // nothing to ask: the shortcut does nothing
    shell.perform(.newScratch)
    var asked = 0
    shell.scratchRequested = { asked += 1 }
    shell.perform(.newScratch)
    #expect(asked == 1 && shell.selection == .carrier)
}

@Test func usageIsAToggleThatGoesBackToWhereTheWindowWas() {
    let shell = WindowShell()
    let key = SessionKey(thisMac: "s1")
    shell.selection = .session(key)
    shell.toggleUsage()
    #expect(shell.selection == .usage && shell.placeBeforeUsage == .session(key))
    shell.toggleUsage()
    #expect(shell.selection == .session(key) && shell.placeBeforeUsage == nil)
    // going somewhere else while on Usage forgets the place: the next click opens Usage again, and remembers the new place
    shell.toggleUsage()
    shell.selection = .archive
    #expect(shell.placeBeforeUsage == nil)
    shell.toggleUsage()
    #expect(shell.selection == .usage && shell.placeBeforeUsage == .archive)
    shell.toggleUsage()
    #expect(shell.selection == .archive)
}

@Test func goingBackFromUsageKeepsTheDraftOfANewSessionAndSkipsASessionThatIsGone() {
    let shell = WindowShell()
    var opened = 0
    shell.newSessionOpening = { _ in opened += 1 }
    shell.toggleUsage()
    shell.toggleUsage()
    // back to the new session is not opening it: the draft is not restarted
    #expect(shell.selection == .newSession && opened == 0)
    let key = SessionKey(thisMac: "s1")
    shell.selection = .session(key)
    shell.toggleUsage()
    shell.sessionRemoved(key)
    shell.toggleUsage()
    #expect(shell.selection == .newSession)
    // opened on Usage with nowhere to go back to (the shortcut, a menu), a click leaves it for a new session
    shell.selection = .usage
    shell.toggleUsage()
    #expect(shell.selection == .newSession)
}

@Test func anAgentsSessionIsAPlaceOfItsOwnOnItsEpicsPage() {
    let shell = WindowShell(open: nil)
    let epic = Selection.epic(repo: "acme/web", issue: 7)
    shell.selection = epic
    shell.selection = .agent(repo: "acme/web", issue: 7, session: "s")
    #expect(shell.selection.page == epic && shell.open == .carrier)
    shell.goBack()
    #expect(shell.selection == epic && shell.history.canGoForward)
    #expect(Selection.carrier.page == .carrier)
}

@Test func backFromAnAgentsSessionGoesToItsTimelineWhateverWasBefore() {
    let timeline = Selection.epic(repo: "acme/web", issue: 1), agent = Selection.agent(repo: "acme/web", issue: 1, session: "a")
    let shell = WindowShell()
    shell.selection = timeline
    shell.selection = agent
    shell.leaveAgent()
    #expect(shell.selection == timeline && shell.history.canGoForward)
    shell.goForward()
    shell.selection = .usage
    shell.toggleUsage()
    #expect(shell.selection == agent && shell.history.previous == .usage)
    shell.leaveAgent()
    #expect(shell.selection == timeline)
}
