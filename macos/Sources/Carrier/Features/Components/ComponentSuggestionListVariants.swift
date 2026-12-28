#if !CARRIER_RELEASE
import CarrierCore
import CarrierUI
import SwiftUI

struct ComponentSuggestionListVariants: View {
    private let commands = ["code-review", "tdd", "diagnose", "clear", "compact", "pushback", "recap", "research", "prototype"]
        .map { SuggestionRow(id: $0, prefix: "/", name: $0, detail: sample(.longDetail), mono: true) }

    var body: some View {
        ComponentSection("1 · commands — ⇥ takes the row and ⇧⇥ changes the tab; more than about seven rows scroll") {
            ComponentSample("query: \"\"") { Demo(tabs: tabs(.skill, .command), rows: commands) }
            ComponentSample("query: \"re\" — the typed letters are highlighted") { Demo(tabs: tabs(.skill, .command), rows: commands.filter { $0.id.contains("re") }, query: "re") }
        }
        ComponentSection("2 · references") {
            ComponentSample("agents and sessions, a hint and a long name") {
                Demo(tabs: tabs(.agent, .session), rows: [
                    SuggestionRow(id: "claude", prefix: "@", name: "claude", detail: "Claude"),
                    SuggestionRow(id: "session", name: sample(.longDetail), detail: sample(.value)),
                    SuggestionRow(id: "hint", prefix: "/", name: sample(.value), hint: "<file>", detail: sample(.longDetail), mono: true),
                ])
            }
            ComponentSample("a host that does not answer is dimmed and cannot be taken") {
                Demo(tabs: tabs(.agent, .session, .host), rows: [
                    SuggestionRow(id: "host", name: sample(.value), detail: Copy.chatSuggestionsHost()),
                    SuggestionRow(id: "asleep", name: sample(.value), detail: Copy.serversReachUnreachable(), disabled: true),
                ])
            }
        }
        ComponentSection("3 · nothing matches — the keys stay in view") {
            ComponentSample("rows: []") { Demo(tabs: tabs(.skill, .command), rows: [], query: "zzz") }
        }
    }

    private func tabs(_ kinds: SuggestionKind...) -> [String] { [Copy.chatSuggestionsAll()] + kinds.map { $0.tab() } }

    private struct Demo: View {
        let tabs: [String]
        let rows: [SuggestionRow]
        var query = ""
        @State private var tab = 0
        @State private var marked = 0

        var body: some View {
            SuggestionList(
                tabs: tabs, tab: tab, rows: rows, marked: marked, query: query, empty: Copy.chatSuggestionsNoCommand(),
                selectTab: { tab = $0 }, take: { id in marked = rows.firstIndex { $0.id == id } ?? 0 }
            ) { _ in
                Avatar(size: .sm) { Glyph(.command, size: $0) }
            }
            .padding(Tokens.Space.s10)
        }
    }
}
#endif
