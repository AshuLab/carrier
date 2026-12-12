import Foundation
import Testing
@testable import CarrierCore

private func defaults() -> (UserDefaults, () -> Void) {
    let name = "carrier-session-key-\(UUID().uuidString)"
    let suite = UserDefaults(suiteName: name)!
    return (suite, { suite.removePersistentDomain(forName: name) })
}

private let casa = UUID().uuidString
private func row(_ id: String, host: String = ServerChoice.thisMacID, state: SessionState = .idle, at seconds: Double = 100) -> SessionRow {
    SessionRow(id: id, host: host, title: id, workspace: "w", agent: "a", state: state, updatedAt: Date(timeIntervalSince1970: seconds))
}

// MARK: the key

@Test func aKeyIsTheHostAndTheIdAndTheSameIdOnTwoHostsIsTwoKeys() {
    let mine = SessionKey(thisMac: "s1"), theirs = SessionKey(host: casa, id: "s1")
    #expect(mine.host == "this-mac" && mine.id == "s1" && mine != theirs && Set([mine, theirs]).count == 2)
    #expect(row("s1").key == mine && row("s1", host: casa).key == theirs)
}

@Test func theStoredFormRoundTripsAndABareIdIsThisMacs() {
    for key in [SessionKey(thisMac: "b4000000-0000-4000-8000-000000000003"), SessionKey(host: casa, id: "a_b-c")] {
        #expect(SessionKey(stored: key.stored) == key)
    }
    #expect(SessionKey(host: casa, id: "x").stored == "\(casa)/x" && SessionKey(thisMac: "x").stored == "this-mac/x")
    #expect(SessionKey(stored: "s1") == SessionKey(thisMac: "s1") && SessionKey.isLegacy("s1") && SessionKey.isLegacy("this-mac/s1") == false)
    #expect(SessionKey(stored: "") == nil && SessionKey(stored: "/x") == nil && SessionKey(stored: "h/") == nil)
}

@Test func aKeyIsCodableAndOrdered() throws {
    let key = SessionKey(host: casa, id: "s")
    #expect(try JSONDecoder().decode(SessionKey.self, from: JSONEncoder().encode(key)) == key)
    #expect([SessionKey(host: "b", id: "a"), SessionKey(host: "a", id: "z"), SessionKey(host: "a", id: "b")].sorted() == [SessionKey(host: "a", id: "b"), SessionKey(host: "a", id: "z"), SessionKey(host: "b", id: "a")])
}

// MARK: what is seen

@Test func twoHostsWithTheSameIdKeepTheirOwnSeenMarks() {
    var seen = SessionSeen()
    var rows = [row("s"), row("s", host: casa)]
    _ = seen.apply(to: &rows, viewing: nil)
    // the remote one answers; This Mac's does not move
    rows = [row("s", at: 100), row("s", host: casa, at: 200)]
    _ = seen.apply(to: &rows, viewing: nil)
    #expect(rows.map(\.unread) == [false, true])
    // looking at This Mac's `s` sees only that one
    _ = seen.apply(to: &rows, viewing: SessionKey(thisMac: "s"))
    #expect(rows.map(\.unread) == [false, true])
    seen.markSeen(SessionKey(host: casa, id: "s"), in: rows)
    _ = seen.apply(to: &rows, viewing: nil)
    #expect(rows.map(\.unread) == [false, false])
}

@Test func whatWasSeenOfASessionIsForgottenOnlyForTheHostsWhoseListWasReadInFull() {
    var seen = SessionSeen()
    var rows = [row("a"), row("b", host: casa)]
    _ = seen.apply(to: &rows, viewing: nil)
    // each host lists nothing now: a host that did not answer (not in `pruning`) loses no mark
    var none: [SessionRow] = []
    #expect(seen.apply(to: &none, viewing: nil, pruning: []) == false)
    // the session comes back, later: both were remembered, so neither is a new one that counts as seen
    rows = [row("a", state: .idle, at: 300), row("b", host: casa, at: 300)]
    _ = seen.apply(to: &rows, viewing: nil)
    #expect(rows.map(\.unread) == [true, true])
    // This Mac's list was read in full and lacks `a`: its mark goes, the other host's stays
    var rest = [row("b", host: casa, at: 300)]
    #expect(seen.apply(to: &rest, viewing: nil, pruning: [ServerChoice.thisMacID]))
    var again = [row("a", at: 300), row("b", host: casa, at: 300)]
    _ = seen.apply(to: &again, viewing: nil)
    #expect(again.map(\.unread) == [false, true], "`a` is a new session again, `b` was never forgotten")
}

@Test func marksStoredBeforeSessionsHadAHostAreThisMacsAndAreWrittenInTheNewForm() {
    let (suite, cleanup) = defaults()
    defer { cleanup() }
    suite.set(["old": 100.0, "this-mac/new": 200.0, "\(casa)/r": 300.0], forKey: Preference.sessionsSeen.name)
    var read = SessionSeen.stored(in: suite)
    var rows = [row("old", at: 150), row("new", at: 250), row("r", host: casa, at: 350)]
    _ = read.apply(to: &rows, viewing: nil)
    #expect(rows.map(\.unread) == [true, true, true], "each had been seen before its last activity, under its own key")
    SessionKey.upgradeStoredKeys(in: suite)
    let stored = suite.dictionary(forKey: Preference.sessionsSeen.name) as? [String: Double]
    #expect(stored == ["this-mac/old": 100, "this-mac/new": 200, "\(casa)/r": 300])
    #expect(SessionSeen.stored(in: suite) == SessionSeen.stored(in: suite))
}

// MARK: what is pinned and snoozed

@Test func pinsAndSnoozesStoredBeforeSessionsHadAHostAreRewrittenAsThisMacsAndTheRestIsLeftAlone() {
    let (suite, cleanup) = defaults()
    defer { cleanup() }
    suite.set("a,\(casa)/b", forKey: Preference.sidebarPinned.name)
    suite.set("x=100,\(casa)/y=200", forKey: Preference.sidebarSnoozed.name)
    let store = SidebarStore(defaults: suite)
    #expect(store.pinned == [SessionKey(thisMac: "a"), SessionKey(host: casa, id: "b")])
    #expect(store.snoozed == [SessionKey(thisMac: "x"): Date(timeIntervalSince1970: 100), SessionKey(host: casa, id: "y"): Date(timeIntervalSince1970: 200)])
    SessionKey.upgradeStoredKeys(in: suite)
    #expect(suite.string(forKey: Preference.sidebarPinned.name) == "\(casa)/b,this-mac/a" || suite.string(forKey: Preference.sidebarPinned.name) == "this-mac/a,\(casa)/b")
    #expect(suite.string(forKey: Preference.sidebarSnoozed.name)?.contains("this-mac/x=100") == true && suite.string(forKey: Preference.sidebarSnoozed.name)?.contains("\(casa)/y=200") == true)
    // nothing legacy, nothing written: an untouched default stays untouched
    let (fresh, freshCleanup) = defaults()
    defer { freshCleanup() }
    SessionKey.upgradeStoredKeys(in: fresh)
    #expect(fresh.object(forKey: Preference.sidebarPinned.name) == nil && fresh.object(forKey: Preference.sessionsSeen.name) == nil)
}

// MARK: terminals

@Test func aTerminalOwnerWrittenBeforeSessionsHadAHostIsThisMacsAndTheNewFormKeepsTheHost() throws {
    let old = #"{"kind":"session","sessionId":"s1"}"#
    #expect(try JSONDecoder().decode(TerminalOwner.self, from: Data(old.utf8)) == .session(SessionKey(thisMac: "s1")))
    let theirs = TerminalOwner.session(SessionKey(host: casa, id: "s1"))
    let written = try JSONEncoder().encode(theirs)
    #expect(try JSONDecoder().decode(TerminalOwner.self, from: written) == theirs)
    #expect(theirs != .session(SessionKey(thisMac: "s1")))
    let text = String(decoding: written, as: UTF8.self)
    #expect(text.contains("\"host\":\"\(casa)\"") && text.contains("\"sessionId\":\"s1\""))
    // and the one that was This Mac's is written with its host from now on
    #expect(String(decoding: try JSONEncoder().encode(TerminalOwner.session(SessionKey(thisMac: "s1"))), as: UTF8.self).contains("\"host\":\"this-mac\""))
}

@Test func theTerminalsOfASessionAreRestoredOnlyWhenItsHostListedItInFull() {
    let mine = TerminalOwner.session(SessionKey(thisMac: "s")), theirs = TerminalOwner.session(SessionKey(host: casa, id: "s"))
    var registry = TerminalRegistry()
    for owner in [mine, theirs] { _ = registry.openTab(owner: owner, spec: TerminalLaunchSpec(workingDirectory: "/tmp")) }
    let persisted = registry.exportPersistedWorkspace()
    // This Mac lists no `s`, and nothing is known of the other host: only This Mac's go
    let restored = TerminalRegistry(restoring: persisted, known: KnownSessions(ids: ["other"]), fallbackDirectory: "/tmp", directoryExists: { _ in true })
    #expect(restored.tabs(for: mine).isEmpty && restored.tabs(for: theirs).count == 1)
    // both hosts listed, each with its own `s`: both stay
    let both = TerminalRegistry(restoring: persisted, known: KnownSessions([ServerChoice.thisMacID: ["s"], casa: ["s"]]), fallbackDirectory: "/tmp", directoryExists: { _ in true })
    #expect(both.tabs(for: mine).count == 1 && both.tabs(for: theirs).count == 1)
    #expect(KnownSessions().isGone(SessionKey(thisMac: "s")) == false)
}

// MARK: what a conversation remembers

@Test func whatASessionRememberedBeforeSessionsHadAHostIsThisMacsAndMovesToItsKeyOnTheFirstRead() {
    let (suite, cleanup) = defaults()
    defer { cleanup() }
    let memory = OptionsMemory.stored(in: suite)
    suite.set("claude", forKey: "chat.agent.s1")
    suite.set("codex", forKey: "chat.agent.s2")
    let mine = SessionKey(thisMac: "s1"), theirs = SessionKey(host: casa, id: "s1")
    // the other host's `s1` is not This Mac's: the old entry is not read for it
    #expect(memory.loadAgent(theirs) == "")
    #expect(memory.loadAgent(mine) == "claude")
    #expect(suite.string(forKey: "chat.agent.s1") == nil && suite.string(forKey: "chat.agent.this-mac/s1") == "claude", "rewritten in the new form")
    #expect(memory.loadAgent(mine) == "claude" && memory.loadAgent(SessionKey(thisMac: "s2")) == "codex")
    memory.saveAgent(theirs, "gemini")
    #expect(memory.loadAgent(theirs) == "gemini" && memory.loadAgent(mine) == "claude")
    // forgetting one host's session leaves the other's
    memory.forget(mine)
    #expect(memory.loadAgent(mine) == "" && memory.loadAgent(theirs) == "gemini")
    memory.saveDraft(mine, "")
}
