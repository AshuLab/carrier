import CarrierCore
import CarrierUI
import SwiftUI

/// One row of the feed's list: what it draws, compared to know which rows changed.
struct FeedEntry: Identifiable, Equatable {
    enum Content: Equatable {
        case older(reading: Bool, failed: Bool)
        case row(FeedRowContent)
        case preparation(PreparationGroup, failed: Bool, refusal: String?)
        case problem(String)
    }

    let id: String
    let content: Content

    /// Whether the row is one the person reads, to be kept under their eye while others change.
    var isRead: Bool {
        switch content {
        case .row, .preparation: isThinking == false
        case .older, .problem: false
        }
    }

    /// The card of the agent's work before its first step.
    var isThinking: Bool { id == FeedItem.thinkingId }
    /// A run of the agent's work.
    var isWork: Bool { if case .tools? = said { true } else { false } }
    /// What the row says, without how its work stands.
    var said: FeedRow? { if case .row(let content) = content { content.row } else { nil } }
    /// The person's message.
    var isMessage: Bool { if case .row(let content) = content, case .user = content.row { true } else { false } }
    /// The answer being written, which grows by itself.
    var isWritten: Bool { if case .row(let content) = content, case .agent(_, _, true) = content.row { true } else { false } }

    /// An answer and the agent's work grow where they are and take each other's place, so they come in with nothing to see; a cut has an entrance of its own.
    var fadesIn: Bool {
        guard case .row(let content) = content else { return true }
        switch content.row {
        case .user(let id, _): return id == "outgoing"
        case .line, .decided, .handedOver, .handedBack, .page, .turnEnd: return true
        case .tools: return isThinking
        default: return false
        }
    }
}

/// What a row of the conversation is drawn from.
struct FeedRowContent: Equatable {
    let row: FeedRow
    let time: Int?
    let summary: TurnSummary?
    let pinned: Bool
    let agent: String
    let host: String
    let commands: [ChatCommand]
    let offersWayOut: Bool
    let work: WorkState
    let forkAt: Int?
    let mention: RowMention?
}

extension ConversationModel {
    /// The list's rows for what the settings leave of the feed (`shown`), in order.
    func feedEntries(_ shown: (rows: [FeedRow], lines: [String: TurnSummary])) -> [FeedEntry] {
        let (feed, closing) = shown
        let open = openOutcome(rows)
        let working = FeedWorking(feed: feed, began: turnStart, waiting: pendingApprovals(rows).isEmpty == false, busy: busy, preparing: preparing)
        let agents = rowAgents(feed, now: agent)
        let commands = shownCommands
        let pinned = pinnedAnswer(in: feed)
        let places = groups.map { (entry: entry(of: $0), place: preparationGroupPlace(of: $0, in: feed)) }
        var entries: [FeedEntry] = hasOlder ? [FeedEntry(id: "older", content: .older(reading: readingOlder, failed: olderFailed))] : []
        entries += places.filter { $0.place == .top }.map(\.entry)
        for row in feed {
            entries.append(FeedEntry(id: row.id, content: .row(FeedRowContent(
                row: row, time: times[row.id], summary: closing[row.id], pinned: row.id == pinned, agent: agents[row.id] ?? agent, host: key.host, commands: commands,
                offersWayOut: row.id == open && refusedText == nil && takesMessages && archived == false,
                work: WorkState(live: row.id == working.run, waiting: working.waiting, since: working.began), forkAt: forkPoints[row.id], mention: mention(of: row.id)
            ))))
            entries += places.filter { $0.place == .after(row.id) }.map(\.entry)
        }
        // a row like the run's own, so the run that takes its place goes on with the same card (`FeedListView.runAfterThinking`)
        if working.thinking {
            entries.append(FeedEntry(id: FeedItem.thinkingId, content: .row(FeedRowContent(
                row: .tools(id: FeedItem.thinkingId, ToolGroup(calls: [])), time: nil, summary: nil, pinned: false, agent: agent, host: key.host, commands: commands,
                offersWayOut: false, work: WorkState(live: true, waiting: working.waiting, since: working.began), forkAt: nil, mention: nil
            ))))
        }
        if let failure { entries.append(FeedEntry(id: "problem", content: .problem(failure))) }
        return entries
    }

    private func entry(of group: PreparationGroup) -> FeedEntry {
        FeedEntry(id: "preparation-\(group.id)", content: .preparation(group, failed: group.live && preparationFailed(group.steps, preparation: preparation), refusal: group.live ? preparationRefusal : nil))
    }

    private func pinnedAnswer(in feed: [FeedRow]) -> String? {
        guard let index = feed.lastIndex(where: { if case .agent(_, _, false) = $0 { true } else { false } }) else { return nil }
        return feed[index...].contains { if case .agent(_, _, true) = $0 { true } else { false } } ? nil : feed[index].id
    }
}

/// The view of a row of the list. It reads what the person flipped here, so unfolding a row draws rows and not the conversation.
struct FeedEntryView: View {
    let entry: FeedEntry
    let model: ConversationModel
    let cancelPreparation: () -> Void

    var body: some View {
        @Bindable var model = model
        switch entry.content {
        case .older(let reading, let failed):
            OlderRowsRow(reading: reading, failed: failed) { Task { await model.retryOlder() } }
        case .row(let row):
            FeedRowView(
                row: row.row, time: row.time, summary: row.summary, pinned: row.pinned, flipped: $model.flipped, agent: row.agent, host: row.host, commands: row.commands,
                offersWayOut: row.offersWayOut, work: row.work, forkAt: row.forkAt, mention: row.mention
            )
            .equatable()
        case .preparation(let group, let failed, let refusal):
            PreparationGroupView(group: group, failed: failed, refusal: refusal, retry: { Task { await model.retryPreparation() } }, cancel: cancelPreparation)
                .padding(.top, Tokens.Space.s4)
        case .problem(let text):
            ProblemNotice(text: text, failed: true)
        }
    }
}

/// The top of a feed that goes on: what is older is read before the person gets here, and when it could not be they ask again.
struct OlderRowsRow: View {
    let reading: Bool
    let failed: Bool
    let retry: () -> Void

    var body: some View {
        HStack(spacing: Tokens.Space.s8) {
            if failed {
                Text(Copy.chatOlderFailed()).scaledFont(12).foregroundStyle(.secondary)
                Button(Copy.pieceTryAgain(), action: retry).buttonStyle(.carrier(.link))
            } else {
                ProgressView().controlSize(.small).opacity(reading ? 1 : 0)
                Text(Copy.chatOlderReading()).scaledFont(12).foregroundStyle(.secondary).opacity(reading ? 1 : 0)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 28)
        .accessibilityElement(children: .combine)
        .accessibilityHidden(reading == false && failed == false)
    }
}
