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
    #if os(iOS)
    @Environment(\.opensCard) private var opensCard
    #endif

    /// Where the card opens apart from the feed (the phone's sheet): it stays folded and a tap asks for that.
    private var apart: (() -> Void)? {
        #if os(iOS)
        opensCard.map { opens in { opens(rowId) } }
        #else
        nil
        #endif
    }

    public init(reach: SessionReach, host: String, rowId: String) {
        self.reach = reach
        self.host = host
        self.rowId = rowId
    }

    private var open: Bool { apart == nil && (actions.model?.state(ofRow: rowId).choice ?? local.choice ?? false) }

    /// The account of the chat's own agent, as its host names it.
    private var own: String? {
        ReferenceCatalog.of(host).sessions.first { $0.id == actions.sessionId }.map { ProviderIdentityStore.shared.offers(host: host)?.account(of: $0.agent) ?? $0.agent }
    }

    private var badge: (account: String, words: String)? {
        let at = place?.id ?? host
        return reach.badge(own: own) { ProviderIdentityStore.shared.harness(of: $0, host: at) }
    }

    /// The other host the session is on, when it is.
    private var place: HostPlace? { ReferenceCatalog.of(host).place(serverId: reach.serverId, name: reach.hostName) }

    public var body: some View {
        let badge = badge
        let place = place
        var card = FoldCard(
            label: [reach.kindWords(), reach.firstLine, place.map { Copy.chatReferenceOnHost(host: $0.name) }, badge?.words, reach.problem == nil ? reach.whereWords() : nil].compactMap { $0 }.joined(separator: ", "),
            open: open, toggle: apart ?? toggle,
            status: .mark(reach.action == .created ? .messages : .cpu, .quiet), summary: reach.firstLine,
            title: reach.kindWords()
        ) { DelegationDetail(reach: reach, host: host).padding(.leading, Tokens.Space.s28) }
        if badge != nil || place != nil {
            card = card.foldAccessory {
                HStack(spacing: Tokens.Space.s6) {
                    if let place { HostTag(place).fixedSize() }
                    if let badge {
                        Badge {
                            HStack(spacing: Tokens.Space.s4) {
                                AccountMark(account: badge.account, host: place?.id ?? host, size: 11)
                                Text(badge.words).lineLimit(1)
                            }
                        }
                        .fixedSize()
                    }
                }
            }
        }
        // a refused call says so under the line, folded or not
        if let problem = reach.problem, problem.isEmpty == false {
            card = card.foldFooter {
                Text(problem).foldFont(12).foregroundStyle(.red).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                    .padding(.leading, Tokens.Space.s28)
            }
        }
        if let id = reach.action == .created ? reach.sessionId : reach.childId, HostPlace.opens(place) {
            card = card.foldAction {
                IconButton(icon: .arrowUpRight, name: reach.action == .created ? Copy.chatCreatedSessionOpensHint() : Copy.chatProviderRunOpensHint(), size: .mini) { actions.open(id, on: place?.id) }
            }
        }
        return card
    }

    private func toggle() { flipCard { (actions.model?.state(ofRow: rowId) ?? local).choice = !open } }
}

/// What a delegation opens to: the task, what it runs on, where it works and its permissions.
public struct DelegationDetail: View {
    let reach: SessionReach
    let host: String
    @Environment(\.feedActions) private var actions

    public init(reach: SessionReach, host: String) {
        self.reach = reach
        self.host = host
    }

    /// The account of the chat's own agent, as its host names it.
    private var own: String? {
        ReferenceCatalog.of(host).sessions.first { $0.id == actions.sessionId }.map { ProviderIdentityStore.shared.offers(host: host)?.account(of: $0.agent) ?? $0.agent }
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s4) {
            if let task = reach.detail, task.isEmpty == false {
                Text(Copy.chatDelegationTask()).sectionLabel()
                Text(task).foldFont(12).foregroundStyle(.secondary).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
            }
            section(Copy.chatHandOverRunsOn(), reach.runsOn(own: own))
            // a refused call never ran: where it would work and its permissions would say what did not happen
            if reach.problem == nil {
                section(Copy.chatHandOverWhere(), reach.whereWords())
                section(Copy.chatHandOverPermissions(), reach.permissionWords(on: ReferenceCatalog.of(host).place(serverId: reach.serverId, name: reach.hostName)))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private func section(_ title: String, _ words: String) -> some View {
        if words.isEmpty == false {
            Text(title).sectionLabel().padding(.top, Tokens.Space.s4)
            Text(words).foldFont(12).foregroundStyle(.secondary).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
        }
    }
}
