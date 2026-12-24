import CarrierCore
import CarrierUI
import SwiftUI

extension MessageBox {
    var word: SuggestionWord? {
        walk.walking ? nil : suggestionWord(in: text, cursor: cursor, commands: commands, picked: picked?.wrappedValue)
    }

    var openWord: SuggestionWord? { word == closedWord ? nil : word }

    var suggestions: [Suggestion] {
        guard let openWord else { return [] }
        return CarrierCore.suggestions(for: openWord, tab: tab, commands: commands, catalog: catalog, sessionId: sessionId, folder: folder)
    }

    @ViewBuilder var suggestionList: some View {
        if let openWord {
            let found = suggestions
            let byId = Dictionary(found.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            SuggestionList(
                tabs: openWord.tabs.map { $0?.tab() ?? Copy.chatSuggestionsAll() }, tab: tab, rows: found.map(\.row), marked: highlighted, query: openWord.query,
                empty: openWord.tabs.contains(.skill) ? Copy.chatSuggestionsNoCommand() : Copy.chatSuggestionsNoReference(),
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
        cursor = taken.cursor
        focus.wrappedValue = true
    }
}
