@testable import CarrierCore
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
        #expect(command.tabs() == [nil, .skill, .command])
        #expect(command.tabs(hosts: true) == [nil, .skill, .command])
        #expect(reference.tabs() == [nil, .agent, .session])
        #expect(reference.tabs(hosts: true) == [nil, .agent, .session, .host])
    }

    @Test func theHostsOfferedAreTheLinkedOnesThatTakeTheRequestsAndNotTheSessionsOwn() {
        let hosts = [
            HostChoice(id: ServerChoice.thisMacID, serverId: "0", name: "This Mac"),
            HostChoice(id: "studio", serverId: "1", name: "Studio"),
            HostChoice(id: "mini", serverId: "2", name: "Mac mini"),
            HostChoice(id: "asleep", serverId: "3", name: "Asleep", answers: false, takes: nil),
            HostChoice(id: "older", serverId: "4", name: "Older", takes: false),
            HostChoice(id: "reading", serverId: "5", name: "Reading", takes: nil),
            HostChoice(id: "nameless", serverId: nil, name: "Nameless"),
            HostChoice(id: "again", serverId: "1", name: "Studio again"),
        ]
        #expect(hostChoices(hosts, session: "studio", query: "").map(\.id) == ["mini", "asleep"])
        #expect(hostChoices(hosts, session: ServerChoice.thisMacID, query: "mini").map(\.id) == ["mini"])
        // the session's own host takes no allowed hosts, or is not there: it would refuse the reference
        #expect(hostChoices(hosts, session: "older", query: "").isEmpty)
        #expect(hostChoices(hosts, session: "gone", query: "").isEmpty)
    }

    @Test func aPickedHostGoesOnTheWireWithItsServerIdAndOneThatDoesNotAnswerIsNotTaken() throws {
        let serverId = "0b3c7a4e-5d6f-4a1b-8c9d-0e1f2a3b4c5d"
        let word = SuggestionWord.reference(referenceWord(in: "on @ma", cursor: 6)!)
        var picked: [MessageReference] = []
        let mini = Suggestion.host(HostChoice(id: "a", serverId: serverId, name: "Mac mini"))
        let taken = try #require(taking(mini, over: word, in: "on @ma", picked: &picked))
        #expect(taken.text == "on @Mac mini ")
        let wire = try JSONSerialization.jsonObject(with: Data(referencesJSON(sentReferences(in: taken.text, picked: picked)).utf8)) as? NSArray
        #expect(wire == [["kind": "host", "token": "@Mac mini", "serverId": serverId, "name": "Mac mini"]] as NSArray)

        let asleep = Suggestion.host(HostChoice(id: "b", serverId: "b", name: "Asleep", answers: false))
        #expect(asleep.selectable == false && mini.selectable)
        #expect(taking(asleep, over: word, in: "on @ma", picked: &picked) == nil)
        #expect(picked.count == 1)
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
