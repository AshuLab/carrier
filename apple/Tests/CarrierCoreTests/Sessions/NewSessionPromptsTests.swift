import Foundation
import Testing
@testable import CarrierCore

private func prompts() -> NewSessionPrompts {
    let name = "NewSessionPromptsTests-\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: name)!
    defaults.removePersistentDomain(forName: name)
    return NewSessionPrompts(defaults: defaults)
}

@Test func theFirstMessagesAreKeptNewestLastAndOnceEach() {
    let kept = prompts()
    kept.remember("one")
    kept.remember("  two\n")
    kept.remember("one")
    kept.remember("   ")
    #expect(kept.recent == ["two", "one"])
}

@Test func onlyWhatWasTypedIsKeptNotThePastedTextsNorTheFilePaths() {
    let kept = prompts()
    let withPaste = messageWithPastes("explain this log", pastes: ["line 1\nline 2\nsecret"])
    kept.remember(withPaste + "\n\nAttached files:\n- /tmp/sessions/pending/abc/shot.png")
    #expect(kept.recent == ["explain this log"])
    kept.remember(messageWithPastes("", pastes: ["only a pasted text"]))
    kept.remember("\n\nAttached files:\n- /tmp/sessions/pending/abc/shot.png")
    #expect(kept.recent == ["explain this log"])
}

