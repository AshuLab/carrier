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

@Test func onlyTheLastFiftyAreKept() {
    let kept = prompts()
    for number in 1...60 { kept.remember("message \(number)") }
    #expect(kept.recent.count == NewSessionPrompts.limit)
    #expect(kept.recent.first == "message 11" && kept.recent.last == "message 60")
}
