import CarrierCore
import CarrierUI
import SwiftUI

extension MessageBox {
    var word: SuggestionWord? {
        guard walk.walking == false else { return nil }
        if commands.isEmpty == false, let token = commandToken(in: text, cursor: cursor) { return .command(token) }
        return typedReference.map(SuggestionWord.reference)
    }

    var openWord: SuggestionWord? { word == closedWord ? nil : word }

    var suggestions: [Suggestion] {
        guard let openWord else { return [] }
        let found: [Suggestion] = switch openWord {
        case .command(let token): commandMatches(commands, query: token.query).map(Suggestion.command)
        case .reference(let word):
            agentChoices(catalog.agents, query: word.query).map(Suggestion.agent)
                + sessionChoices(catalog.sessions, current: sessionId, folder: folder, query: word.query).map(Suggestion.session)
        }
        return suggestionRows(found, tab: openWord.tabs[tab], recent: RecentSuggestions.standard.ids, query: openWord.query)
    }

    @ViewBuilder var suggestionList: some View {
        if let openWord {
            let found = suggestions
            let byId = Dictionary(found.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            SuggestionList(
                tabs: openWord.tabs.map { $0?.tab() ?? Copy.chatSuggestionsAll() }, tab: tab, rows: found.map(row), marked: highlighted, query: openWord.query,
                empty: openWord.tabs.contains(.skill) ? Copy.chatSuggestionsNoCommand() : Copy.chatSuggestionsNoReference(),
                selectTab: showTab, take: { id in if let suggestion = byId[id] { take(suggestion) } }
            ) { id in
                if let suggestion = byId[id] { mark(suggestion) }
            }
        }
    }

    func showTab(_ next: Int) {
        tab = next
        highlighted = 0
    }

    private func row(_ suggestion: Suggestion) -> SuggestionRow {
        var hint: String?
        let detail: String
        var mono = false
        switch suggestion {
        case .command(let command): (hint, detail, mono) = (command.argumentHint, command.summary, true)
        case .agent(let agent): detail = agent.harness.capitalized
        case .session(let session):
            let ago = agoText(session.lastActiveAt, now: Int(Date().timeIntervalSince1970 * 1000))
            detail = ([stateWords(session.state)].compactMap { $0 } + [session.repository, session.shortId, ago]).joined(separator: " · ")
        }
        return SuggestionRow(id: suggestion.id, prefix: suggestion.prefix, name: suggestion.name, hint: hint, detail: detail, mono: mono)
    }

    private func stateWords(_ state: SessionRecord.State) -> String? {
        switch state {
        case .working: Copy.chatReachWorking()
        case .waitingApproval: Copy.chatReachWaiting()
        case .preparing: Copy.chatReachPreparing()
        case .idle: nil
        }
    }

    @ViewBuilder private func mark(_ suggestion: Suggestion) -> some View {
        switch suggestion {
        case .command(let command):
            Avatar(size: .sm, fill: .soft(command.kind.color, opacity: 0.14)) { _ in Glyph(command.kind.symbol, size: 12).foregroundStyle(command.kind.color) }
        case .agent(let agent):
            Avatar(size: .sm) { AccountMark(account: agent.name, host: host, size: $0) }
        case .session(let session):
            Avatar(size: .sm, fill: .tone(.accent), badge: session.state == .idle ? nil : .dot(session.state == .waitingApproval ? Color.orange : Color.green)) { _ in
                Glyph(.message, size: 12)
            }
        }
    }

    func take(_ suggestion: Suggestion) {
        RecentSuggestions.standard.remember(suggestion.id)
        switch suggestion {
        case .command(let command): take(command)
        case .agent(let agent): take(agent: agent)
        case .session(let session): take(session: session)
        }
    }

    private func take(_ command: ChatCommand) {
        guard case .command(let token) = word else { return }
        let taken = inserting(command, over: token, in: text)
        text = taken.text
        cursor = taken.cursor
        focus.wrappedValue = true
    }
}

extension SuggestionKind {
    func tab(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        switch self {
        case .skill: ChatCommand.Kind.skill.plural(bundle: bundle, locale: locale)
        case .command: ChatCommand.Kind.command.plural(bundle: bundle, locale: locale)
        case .agent: Copy.chatSuggestionsAgents(bundle: bundle, locale: locale)
        case .session: Copy.chatSuggestionsSessions(bundle: bundle, locale: locale)
        }
    }
}
