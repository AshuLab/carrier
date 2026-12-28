import CarrierCore
import CarrierUI
import SwiftUI

extension MessageBox {
    var word: SuggestionWord? {
        walk.walking ? nil : suggestionWord(in: text, cursor: cursor, commands: commands, picked: picked?.wrappedValue)
    }

    var openWord: SuggestionWord? { word == closedWord ? nil : word }

    /// Whether the session's host offers hosts to name: the `@` list then has their group and its tab.
    var offersHosts: Bool { picked != nil && catalog.hosts(matching: "").isEmpty == false }

    var suggestions: [Suggestion] {
        guard let openWord else { return [] }
        return CarrierCore.suggestions(for: openWord, tab: tab, commands: commands, catalog: catalog, sessionId: sessionId, folder: folder, hosts: offersHosts)
    }

    /// The rows the keys move over and take: all but a host that does not answer.
    var selectable: [Suggestion] { suggestions.filter(\.selectable) }

    @ViewBuilder var suggestionList: some View {
        if let openWord {
            let found = suggestions
            let byId = Dictionary(found.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            let takeable = found.filter(\.selectable)
            let marked = takeable.isEmpty ? nil : takeable[min(highlighted, takeable.count - 1)].id
            SuggestionList(
                tabs: openWord.tabTitles(hosts: offersHosts), tab: tab, rows: found.map(\.row), marked: found.firstIndex { $0.id == marked } ?? -1, query: openWord.query,
                empty: openWord.emptyText(hosts: offersHosts),
                selectTab: showTab, take: { id in if let suggestion = byId[id] { take(suggestion) } }
            ) { id in
                if let suggestion = byId[id] { SuggestionMark(suggestion, host: host) }
            }
        }
    }

    func showTab(_ next: Int) {
        tab = next
        highlighted = 0
    }

    func take(_ suggestion: Suggestion) {
        RecentSuggestions.standard.remember(suggestion.id)
        var tags = picked?.wrappedValue ?? []
        guard let word, let taken = taking(suggestion, over: word, in: text, picked: &tags) else { return }
        picked?.wrappedValue = tags
        text = taken.text
        if case .agent(let agent) = suggestion { Task { await catalog.loadOffer(agent.name) } }
        cursor = taken.cursor
        focus.wrappedValue = true
    }
}
