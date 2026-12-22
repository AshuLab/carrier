#if !CARRIER_RELEASE
import CarrierCore
import CarrierUI
import SwiftUI

/// The line under a message: which parts are drawn at rest and under the pointer, what the numbers say, and the line under your own message and the one a turn leaves.
struct ComponentMessageFooterVariants: View {
    private let summary = TurnSummary(model: "claude-sonnet-5-5", duration: "26s", input: 18_400, cacheRead: 1_912_300, cacheWrite: 61_200, output: 2_104, contextTokens: 234_712)
    private let all: MessageFooterParts = [.buttons, .time, .details]

    var body: some View {
        ComponentSection("1 · parts — .buttons | .time | .details: the line is in view whole or not at all, and starts at the edge") {
            ComponentSample("parts: [] — not in view: nothing is drawn, nothing is left of it") { footer([]) }
            ComponentSample("parts: .buttons, .time, .details — in view") { footer(all) }
            ComponentSample("parts: .buttons, .details — in view, Message time off") { footer([.buttons, .details]) }
            ComponentSample("parts: .line — what a turn leaves with no answer (details only)") { footer(.line, actions: false) }
        }
        ComponentSection("2 · numbers — .context | .read | .none, and showsDuration") {
            ForEach(FooterNumbers.allCases, id: \.self) { numbers in
                ComponentSample("numbers: .\(numbers.rawValue)") { footer(.line, numbers: numbers, actions: false) }
            }
            ComponentSample("numbers: .context, showsDuration: false") { footer(.line, duration: false, actions: false) }
        }
        ComponentSection("3 · actions — what is offered is drawn") {
            ComponentSample("copy, copyPlain, reply, fork") { footer(all) }
            ComponentSample("copy alone: the line under your own message") { footer([.buttons, .time], facts: false, actions: MessageFooterActions(copy: {})) }
            ComponentSample("copied: true") { footer(all, copied: true) }
            ComponentSample("trailing: true — under the person's own message, at the right: the time comes in at the left of the buttons") {
                footer([.buttons, .time], facts: false, actions: MessageFooterActions(copy: {}, reply: {}), trailing: true)
            }
        }
        ComponentSection("4 · nothing to say") {
            ComponentSample("facts: nil, .line — the line of a turn with no numbers draws nothing") { footer(.line, facts: false, actions: false) }
        }
    }

    private func footer(
        _ parts: MessageFooterParts, numbers: FooterNumbers = .context, duration: Bool = true, copied: Bool = false, facts: Bool = true, actions: Bool = true
    ) -> some View {
        footer(parts, numbers: numbers, duration: duration, copied: copied, facts: facts, actions: actions ? MessageFooterActions(copy: {}, copyPlain: {}, reply: {}, fork: {}) : nil)
    }

    private func footer(
        _ parts: MessageFooterParts, numbers: FooterNumbers = .context, duration: Bool = true, copied: Bool = false, facts: Bool, actions: MessageFooterActions?, trailing: Bool = false
    ) -> some View {
        MessageFooter(
            parts: parts, copied: copied, facts: facts ? MessageFooterFacts(summary) : nil, numbers: numbers, showsDuration: duration,
            agent: "claude", host: "local", actions: actions, trailing: trailing
        ) {
            Text("14:32").scaledFont(12).foregroundStyle(.tertiary)
        }
        .padding(.horizontal, Tokens.Space.s10)
    }
}
#endif
