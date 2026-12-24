import Testing

@testable import CarrierCore

@Suite struct SuggestionWordTests {
    private let commands = [ChatCommand(id: "c", name: "compact", description: "")]

    @Test func theSymbolOpensTheListOnlyWhereTheBoxTakesIt() {
        #expect(suggestionWord(in: "/com", cursor: 4, commands: commands, picked: nil)?.query == "com")
        #expect(suggestionWord(in: "/com", cursor: 4, commands: [], picked: nil) == nil)
        #expect(suggestionWord(in: "ask @re", cursor: 7, commands: [], picked: [])?.query == "re")
        #expect(suggestionWord(in: "ask @re", cursor: 7, commands: [], picked: nil) == nil)
        #expect(suggestionWord(in: "@codex", cursor: 6, commands: [], picked: [.agent("codex", token: "@codex")]) == nil)
    }

    @Test func takingAnAgentWritesItsTagAndKeepsIt() throws {
        var picked: [MessageReference] = []
        let word = try #require(suggestionWord(in: "ask @co", cursor: 7, commands: [], picked: picked))
        let taken = taking(.agent(ChatAgent(name: "codex", harness: "codex", found: true)), over: word, in: "ask @co", picked: &picked)
        #expect(taken?.text == "ask @codex " && taken?.cursor == 11)
        #expect(picked == [.agent("codex", token: "@codex")])
    }
}
