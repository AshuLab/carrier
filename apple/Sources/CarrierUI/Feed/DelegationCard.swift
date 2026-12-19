import CarrierCore
import SwiftUI

/// What the agent handed over, one card for each `session_create` and each `provider_run_start`, drawn with the pieces of the tool group: `.workCard()` and its 30 pt line. The line says the kind ("New session" or
/// "Run on"), the agent when it is not the chat's own (its provider and model in a `Badge`), the first line of the task, a link to where it runs and the chevron; it never changes afterwards, so it has no state mark and
/// no timer. Opened it shows the task, what it runs on, where it works and its permissions; what came back is another row (`HandBackRow`).
public struct DelegationCard: View {
    let reach: SessionReach
    /// The host of the session that handed it over: the agent and the session are that host's.
    let host: String
    let rowId: String
    @Environment(\.feedActions) private var actions
    @State private var local = FeedRowState()

    public init(reach: SessionReach, host: String, rowId: String) {
        self.reach = reach
        self.host = host
        self.rowId = rowId
    }

    private var open: Bool { actions.model?.state(ofRow: rowId).choice ?? local.choice ?? false }

    /// The account of the chat's own agent, as its host names it.
    private var own: String? {
        ReferenceCatalog.of(host).sessions.first { $0.id == actions.sessionId }.map { ProviderIdentityStore.shared.offers(host: host)?.account(of: $0.agent) ?? $0.agent }
    }

    private var badge: (account: String, words: String)? { reach.badge(own: own) { ProviderIdentityStore.shared.harness(of: $0, host: host) } }

    public var body: some View {
        let badge = badge
        var card = FoldCard(
            label: [reach.kindWords(), reach.firstLine, badge?.words, reach.problem == nil ? reach.whereWords() : nil].compactMap { $0 }.joined(separator: ", "),
            open: open, toggle: toggle,
            status: .mark(reach.action == .created ? .messages : .cpu, .quiet), summary: reach.firstLine,
            title: reach.kindWords()
        ) { detail }
        if let badge {
            card = card.foldAccessory {
                Badge {
                    HStack(spacing: Tokens.Space.s4) {
                        AccountMark(account: badge.account, host: host, size: 11)
                        Text(badge.words).lineLimit(1)
                    }
                }
                .fixedSize()
            }
        }
        // a refused call says so under the line, folded or not
        if let problem = reach.problem, problem.isEmpty == false {
            card = card.foldFooter {
                Text(problem).scaledFont(12).foregroundStyle(.red).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                    .padding(.leading, Tokens.Space.s28)
            }
        }
        if let id = reach.action == .created ? reach.sessionId : reach.childId {
            card = card.foldAction {
                IconButton(icon: .arrowUpRight, name: reach.action == .created ? Copy.chatCreatedSessionOpensHint() : Copy.chatProviderRunOpensHint(), size: .mini) { actions.open(id) }
            }
        }
        return card
    }

    private func toggle() { flipCard { (actions.model?.state(ofRow: rowId) ?? local).choice = !open } }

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
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.leading, Tokens.Space.s28)
    }

    @ViewBuilder private func section(_ title: String, _ words: String) -> some View {
        if words.isEmpty == false {
            Text(title).sectionLabel().padding(.top, Tokens.Space.s4)
            Text(words).scaledFont(12).foregroundStyle(.secondary).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
        }
    }
}
