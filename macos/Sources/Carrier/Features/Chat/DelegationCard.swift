import CarrierCore
import CarrierUI
import SwiftUI

/// What the agent handed over, one card for each `session_create` and each `provider_run_start`, drawn with the pieces of the tool group: `.workCard()` and its 30 pt line. The line says the kind ("New session" or
/// "Run on"), the agent when it is not the chat's own (its provider and model in a `Badge`), the first line of the task, a link to where it runs and the chevron; it never changes afterwards, so it has no state mark and
/// no timer. Opened it shows the task, what it runs on, where it works and its permissions, and a provider run's answer, which is still where the person reads it.
struct DelegationCard: View {
    let reach: SessionReach
    /// The host of the session that handed it over: the agent and the session are that host's.
    let host: String
    let rowId: String
    @Environment(\.feedActions) private var actions
    @State private var local = FeedRowState()

    private var open: Bool { actions.model?.state(ofRow: rowId).choice ?? local.choice ?? false }

    /// The account of the chat's own agent, as its host names it.
    private var own: String? {
        ReferenceCatalog.of(host).sessions.first { $0.id == actions.sessionId }.map { ProviderIdentityStore.shared.offers(host: host)?.account(of: $0.agent) ?? $0.agent }
    }

    private var badge: (account: String, words: String)? { reach.badge(own: own) { ProviderIdentityStore.shared.harness(of: $0, host: host) } }

    var body: some View {
        let badge = badge
        VStack(alignment: .leading, spacing: Tokens.Space.none) {
            line(badge)
            if let problem = reach.problem, problem.isEmpty == false {
                Text(problem).scaledFont(12).foregroundStyle(.red).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                    .padding(.leading, Tokens.Space.s28).padding(.bottom, Tokens.Space.s8)
            }
            if open { detail }
        }
        .padding(.horizontal, Tokens.Space.s10)
        .workCard()
    }

    private func toggle() { flipCard { (actions.model?.state(ofRow: rowId) ?? local).choice = !open } }

    // MARK: the line

    private func line(_ badge: (account: String, words: String)?) -> some View {
        HStack(spacing: Tokens.Space.s10) {
            Button(action: toggle) {
                HStack(spacing: Tokens.Space.s10) {
                    Glyph(reach.action == .created ? .messages : .cpu, size: 12).foregroundStyle(.secondary).frame(width: 16, height: 16)
                    Text(reach.kindWords()).scaledFont(12.5, weight: .semibold).fixedSize()
                    if let badge {
                        Badge {
                            HStack(spacing: Tokens.Space.s4) {
                                AccountMark(account: badge.account, host: host, size: 11)
                                Text(badge.words).lineLimit(1)
                            }
                        }
                        .fixedSize()
                    }
                    Text(reach.firstLine).scaledFont(12.5).foregroundStyle(.secondary).lineLimit(1).truncationMode(.tail)
                    Spacer(minLength: Tokens.Space.s8)
                    CardChevron(open: open, width: 16)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel([reach.kindWords(), reach.firstLine, badge?.words, reach.whereWords()].compactMap { $0 }.joined(separator: ", "))
            .accessibilityValue(open ? Copy.chatReachOpened() : Copy.chatReachFolded())
            .accessibilityHint(open ? Copy.chatToolHintHide() : Copy.chatToolHintShow())
            if let id = reach.action == .created ? reach.sessionId : reach.childId {
                IconButton(icon: .arrowUpRight, name: reach.action == .created ? Copy.chatCreatedSessionOpensHint() : Copy.chatProviderRunOpensHint(), size: .mini) { actions.open(id) }
            }
        }
        .scaledFont(12, weight: .medium)
        .frame(height: 30)
    }

    // MARK: what is under it

    private var detail: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s4) {
            if let task = reach.detail, task.isEmpty == false {
                Text(Copy.chatDelegationTask()).sectionLabel()
                Text(task).scaledFont(12).foregroundStyle(.secondary).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
            }
            section(Copy.chatHandOverRunsOn(), reach.runsOn(own: own))
            // a refused call never ran: where it would work and its permissions would say what did not happen
            if reach.problem == nil {
                section(Copy.chatHandOverWhere(), reach.whereWords())
                section(Copy.chatHandOverPermissions(), reach.permissionWords())
            }
            // the last polled state of the run, until the card follows the host's session list live (story 11)
            if reach.asks.isEmpty == false {
                Text(Copy.chatDelegationAsks()).sectionLabel().padding(.top, Tokens.Space.s4)
                ForEach(Array(reach.asks.enumerated()), id: \.offset) { _, ask in
                    Text(ask).codeFont(11.5).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                }
            }
            if let answer = reach.answer {
                Text(Copy.chatDelegationAnswer()).sectionLabel().padding(.top, Tokens.Space.s4)
                MarkdownView(text: answer, ended: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.leading, Tokens.Space.s28).padding(.bottom, Tokens.Space.s10)
    }

    @ViewBuilder private func section(_ title: String, _ words: String) -> some View {
        if words.isEmpty == false {
            Text(title).sectionLabel().padding(.top, Tokens.Space.s4)
            Text(words).scaledFont(12).foregroundStyle(.secondary).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
        }
    }
}
