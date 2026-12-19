import Foundation
import Testing
@testable import CarrierCore

private func defaults() -> (UserDefaults, () -> Void) {
    let name = "carrier-session-key-\(UUID().uuidString)"
    let suite = UserDefaults(suiteName: name)!
    return (suite, { suite.removePersistentDomain(forName: name) })
}

private let casa = UUID().uuidString

// MARK: the key

@Test func theStoredFormRoundTripsAndABareIdIsThisMacs() {
    for key in [SessionKey(thisMac: "b4000000-0000-4000-8000-000000000003"), SessionKey(host: casa, id: "a_b-c")] {
        #expect(SessionKey(stored: key.stored) == key)
    }
    #expect(SessionKey(host: casa, id: "x").stored == "\(casa)/x" && SessionKey(thisMac: "x").stored == "this-mac/x")
    #expect(SessionKey(stored: "s1") == SessionKey(thisMac: "s1"))
    #expect(SessionKey(stored: "") == nil && SessionKey(stored: "/x") == nil && SessionKey(stored: "h/") == nil)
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
