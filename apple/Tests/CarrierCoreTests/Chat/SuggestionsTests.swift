import CarrierCore
import Foundation
import Testing

private let found: [Suggestion] = [
    .command(ChatCommand(id: "1", name: "solve:land", description: "")),
    .command(ChatCommand(id: "2", name: "tdd", description: "")),
    .command(ChatCommand(id: "3", name: "clear", description: "", kind: .command)),
]

struct SuggestionsTests {
    @Test func tabsFollowTheSymbol() {
        let command = SuggestionWord.command(commandToken(in: "/", cursor: 1)!)
        let reference = SuggestionWord.reference(referenceWord(in: "@", cursor: 1)!)
        #expect(command.tabs == [nil, .skill, .command])
        #expect(reference.tabs == [nil, .agent, .session])
    }

    @Test func aTabKeepsItsKind() {
        #expect(suggestionRows(found, tab: nil, recent: [], query: "") == found)
        #expect(suggestionRows(found, tab: .command, recent: [], query: "") == [found[2]])
        #expect(suggestionRows(found, tab: .agent, recent: [], query: "").isEmpty)
    }

    @Test func theNamesTakenLastLeadUntilSomethingIsTyped() {
        let recent = ["command:clear", "command:gone", "command:tdd"]
        #expect(suggestionRows(found, tab: nil, recent: recent, query: "") == [found[2], found[1], found[0]])
        #expect(suggestionRows(found, tab: .skill, recent: recent, query: "") == [found[1], found[0]])
        #expect(suggestionRows(found, tab: nil, recent: recent, query: "l") == found)
    }

    @Test func theLineOfKeysSaysTheOnesThePersonSet() {
        let suite = "suggestions-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let keys = { suggestionKeys(hasRows: $0, defaults: defaults, bundle: Copy.bundle("en"), locale: Locale(identifier: "en")) }
        #expect(keys(true) == "⇥ ↵ take · ↑↓ move · ⇧⇥ next tab · esc close")
        #expect(keys(false) == "⇧⇥ next tab · esc close")
        let table = ShortcutTable(defaults: defaults)
        table.set(nil, for: .takeSuggestion)
        table.set(KeyCombo(key: "j", modifiers: .control), for: .nextSuggestionTab)
        #expect(keys(true) == "↵ take · ↑↓ move · ⌃J next tab · esc close")
        table.set(nil, for: .nextSuggestionTab)
        AppPreferences(defaults: defaults).sendKey = .commandReturn
        #expect(keys(true) == "⌘↵ take · ↑↓ move · esc close")
    }

    @Test func theTabKeyGoesAround() {
        #expect(nextTab(after: 0, of: 3) == 1)
        #expect(nextTab(after: 2, of: 3) == 0)
    }

    @Test func theTypedLettersAreFoundWhateverTheirCase() {
        #expect(matchRange(of: "LAN", in: "/solve:land").map { String("/solve:land"[$0]) } == "lan")
        #expect(matchRange(of: "", in: "/tdd") == nil)
        #expect(matchRange(of: "zz", in: "/tdd") == nil)
    }

    @Test func theLabelSplitsThePluginFromTheName() {
        #expect(found[0].prefix == "/solve:")
        #expect(found[0].name == "land")
    }

    @Test func recentNamesAreKeptNewestFirstOnceAndCapped() {
        let suite = "suggestions-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let recent = RecentSuggestions(defaults: defaults)
        for n in 0...RecentSuggestions.limit { recent.remember("\(n)") }
        recent.remember("3")
        #expect(RecentSuggestions(defaults: defaults).ids.first == "3")
        #expect(recent.ids.count == RecentSuggestions.limit)
        #expect(recent.ids.filter { $0 == "3" }.count == 1)
    }
}
