import Foundation
import Testing

@testable import CarrierCore

// The two sentences of the sample conversation that Settings' Preview shows, and the work between them: the person's message and the agent's answer are copy keys,
// the tools it ran (their names, a path, a command, the output) are what a pretend host answers and stay as they are.

private func texts(_ language: (bundle: Bundle, locale: Locale)) -> (user: String, agent: String)? {
    let rows = sampleConversation(bundle: language.bundle, locale: language.locale)
    guard rows.count == 3, case .user(_, let user) = rows[0], case .agent(_, let agent, _) = rows[2] else { return nil }
    return (user, agent)
}

@Test func theToolsOfTheSampleConversationDoNotChangeWithTheLanguage() {
    func tools(_ language: (bundle: Bundle, locale: Locale)) -> [String] {
        guard case .tools(_, let group) = sampleConversation(bundle: language.bundle, locale: language.locale)[1] else { return [] }
        return group.calls.map { "\($0.tool) \($0.arg)" }
    }
    #expect(tools(english) == ["Read src/upload/retry.ts", "Bash pnpm test"])
    #expect(tools(spanish) == tools(english))
}
