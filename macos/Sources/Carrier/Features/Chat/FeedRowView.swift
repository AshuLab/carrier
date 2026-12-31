import CarrierCore
import CarrierUI
import SwiftUI

/// A row of the feed. It is `Equatable`, used with `.equatable()`: SwiftUI leaves a row that is `==` to the one it has alone, and that is nearly
/// every row at each poll while the agent writes. A new input of the row has to be added to `==` below, or a change of it is not drawn.
struct FeedRowView: View, Equatable {
    @Environment(\.pieceTheme) private var theme
    let row: FeedRow
    /// When the row's event happened, in ms; nil for a row that is not a stored message, a notice or a cut.
    let time: Int?
    /// What the turn that ended on this message says of itself (the model, how long, the tokens), shown by the line under the answer.
    let summary: TurnSummary?
    /// Whether this is the last answer of the conversation, the one `chat.footerShows` can keep the line of in view without the pointer.
    let pinned: Bool
    /// What the person flipped, to write: the row is drawn from `flippedHere` (its own keys), which is what is compared.
    @Binding var flipped: Set<String>
    let flippedHere: Set<String>
    let agent: String
    /// The host that owns the session the row is drawn for: the account `agent` runs on is that host's (docs/adr/server/0079).
    let host: String
    /// What the session lists, to show the commands a message names as pills.
    let commands: [ChatCommand]
    /// Whether this is the stopped or failed turn the person can still act on: Continue and Try again show only there.
    let offersWayOut: Bool
    /// What a run of the agent's work needs to know to draw itself: whether it is the one working now.
    let work: WorkState
    /// The `turn_end` this answer can be forked at, nil when it offers no Fork.
    let forkAt: Int?
    /// What the row names beside its words: the tags of a message, who sent it, the session a notice is about.
    let mention: RowMention?
    @Environment(\.feedActions) private var actions
    /// What the row keeps for itself (hover, the copy tick) is the conversation's model's, so it is there when the list makes the row again; a row with no model (the Settings preview) keeps it here.
    @State private var kept = FeedRowState()
    private var state: FeedRowState { actions.model?.state(ofRow: row.id) ?? kept }

    init(row: FeedRow, time: Int?, summary: TurnSummary?, pinned: Bool, flipped: Binding<Set<String>>, agent: String, host: String, commands: [ChatCommand], offersWayOut: Bool, work: WorkState, forkAt: Int? = nil, mention: RowMention? = nil) {
        (self.row, self.time, self.summary, self.pinned, self.agent, self.host, self.commands, self.offersWayOut, self.work, self.forkAt, self.mention) = (row, time, summary, pinned, agent, host, commands, offersWayOut, work, forkAt, mention)
        _flipped = flipped
        flippedHere = flippedKeys(of: row.id, in: flipped.wrappedValue)
    }

    // everything the body draws from; `actions` and the other states and defaults of the row invalidate it by themselves
    static func == (a: Self, b: Self) -> Bool {
        a.row == b.row && a.time == b.time && a.summary == b.summary && a.pinned == b.pinned && a.flippedHere == b.flippedHere && a.agent == b.agent && a.host == b.host
            && a.commands == b.commands && a.offersWayOut == b.offersWayOut && a.work == b.work && a.forkAt == b.forkAt && a.mention == b.mention
    }

    /// Who sent the message: a link to that session, or words alone when this device does not link its host.
    @ViewBuilder private func sender(_ from: ChatEvent.SentFrom) -> some View {
        let place = ReferenceCatalog.of(host).place(serverId: from.serverId, name: nil)
        let title = ReferenceCatalog.of(place?.id ?? host).title(of: from.sessionId)
        let label = Label {
            Text(HostPlace.sentFrom(place, title: title, fallback: from.title))
        } icon: {
            if let place, place.id != nil { HostGlyph(icon: place.icon, size: 12) } else { Glyph(.message, size: 12) }
        }
        .labelStyle(.titleAndIcon).scaledFont(12).lineLimit(1)
        if HostPlace.opens(place) {
            Button { actions.open(from.sessionId, on: place?.id) } label: { label }
                .buttonStyle(.plain).foregroundStyle(.secondary).help(Copy.chatReferenceOpen())
        } else {
            label.foregroundStyle(.secondary)
        }
    }

    /// Every row is one view, whatever it is: the kind is picked inside it, so the stack counts one view for each row of the feed.
    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.none) { content }
            .environment(\.feedRowId, row.id)
    }

    @ViewBuilder private var content: some View {
        switch row {
        case .user(_, let text):
            // the files that came with it are chips over the bubble, and the bubble is what the person wrote
            let split = splitQuote(text)
            let attached = splitAttachments(split.rest)
            let parts = messageParts(attached.text)
            // the quote is inside the first bubble of words; a message that starts with a pasted text or a block of code has it as a bubble of its own
            let quoteInBubble = parts.first.map { if case .typed = $0 { true } else { false } } ?? false
            VStack(alignment: .trailing, spacing: Tokens.Space.s8) {
                if let quote = split.quote, quoteInBubble == false {
                    Quote(sent: quote, jump: { actions.jump(to: quote, from: row.id) }).padding(.horizontal, Tokens.Space.s14).padding(.vertical, Tokens.Space.s8).frame(maxWidth: 440, alignment: .leading)
                        .glassSurface(.regular.tint(theme.accent.opacity(0.1)), flat: theme.accent.opacity(0.16), in: RoundedRectangle(cornerRadius: Tokens.Radius.panel))
                }
                if let from = mention?.from { sender(from) }
                if attached.paths.isEmpty == false { SentAttachments(paths: attached.paths, host: host).padding(.bottom, Tokens.Space.s3) }
                // what was typed and the texts pasted into it, in the order they were written
                ForEach(Array(parts.enumerated()), id: \.offset) { index, part in
                    switch part {
                    case .typed(let words):
                        VStack(alignment: .leading, spacing: Tokens.Space.s6) {
                            if index == 0, let quote = split.quote { Quote(sent: quote, jump: { actions.jump(to: quote, from: row.id) }) }
                            SentMessageText(text: words, commands: commands, host: host, references: mention?.references ?? [], openSession: { actions.open($0) })
                        }
                            .padding(.horizontal, Tokens.Space.s14).padding(.vertical, Tokens.Space.s8)
                            .glassSurface(.regular.tint(theme.accent.opacity(0.1)), flat: theme.accent.opacity(0.16), in: RoundedRectangle(cornerRadius: Tokens.Radius.panel))
                    case .pasted(let pasted):
                        PastedTextCard(text: pasted)
                    case .code(let language, let code):
                        CodeBlockView(language: language, code: code).frame(maxWidth: 560)
                    }
                }
                MessageRowFooter(state: state, text: text, answer: false, summary: nil, time: time, pinned: false, forkAt: nil, canReply: actions.canReply, agent: agent, host: host)
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
            .padding(.leading, Tokens.Space.bubbleMargin)
            .onHover { state.hovering = $0 }
            .onDisappear { state.hovering = false }
        case .agent(_, _, true):
            // the text of the message being written is not in the row: `StreamingMessage` reads it, so an update does not evaluate this body
            StreamingMessage(streamed: actions.model?.streamed ?? StreamedMessage())
        case .agent(_, let text, false):
            VStack(alignment: .leading, spacing: Tokens.Space.s10) {
                MarkdownView(text: text, ended: true)
                MessageRowFooter(state: state, text: text, answer: true, summary: summary, time: time, pinned: pinned, forkAt: forkAt, canReply: actions.canReply, agent: agent, host: host)
            }
            .onHover { state.hovering = $0 }
            .onDisappear { state.hovering = false }
        case .turnEnd(_, let summary):
            TurnEndLine(summary: summary, agent: agent, host: host)
        case .tools(let id, let group):
            // a subagent keeps the line live while it runs, after the turn that launched it ended too
            ChatToolGroupView(id: id, group: group, live: work.live || group.runningSubagents > 0, waiting: work.waiting, since: work.since, flipped: $flipped)
        case .approval:
            EmptyView() // drawn over the message box, never in the feed (`visibleFeed`)
        case .decided(_, let text, let allow):
            ApprovalDecidedView(text: text, allow: allow)
        case .line(_, let text):
            HStack(spacing: Tokens.Space.s8) {
                Text(text).scaledFont(12).foregroundStyle(.secondary).lineLimit(2).textSelection(.enabled)
                if let session = mention?.session {
                    let place = ReferenceCatalog.of(host).place(serverId: mention?.serverId, name: mention?.host)
                    if HostPlace.opens(place) { Button(Copy.chatReferenceOpen()) { actions.open(session, on: place?.id) }.buttonStyle(.carrier(.link)) }
                }
            }
        case .handedOver(_, let reach):
            DelegationCard(reach: reach, host: host, rowId: row.id)
        case .handedBack(_, let back):
            HandBackRow(back: back, host: host, rowId: row.id, arrives: arrives) { AnyView(MarkdownView(text: $0, ended: true)) }
        case .page(_, let page):
            PageCard(page: page, rowId: row.id)
        case .forked(_, let from, let turn, let filesRewound):
            ContextCutDivider(glyph: .gitBranch, title: Copy.chatForkedTitle(), notes: [from, Copy.chatForkedTurn(turn: turn)],
                              detail: filesRewound ? nil : Copy.chatForkedWithoutFiles(), tint: filesRewound ? nil : .orange, arrives: arrives)
        case .notice(_, .conversationLost, let text):
            ContextCutDivider(glyph: .warning, title: SessionNotice.conversationLost.title(), detail: text, tint: .orange, arrives: arrives)
        case .notice(_, let notice, let text):
            AlertView(.warning, title: notice.title(), line: text)
        case .switched(_, let switched), .switching(_, let switched):
            // one branch for both: the divider that was working is the same view when the host has recorded it, so its spinner turns into the arrow in place
            AgentSwitchDivider(switched: switched, host: host, working: { if case .switching = row { true } else { false } }())
        case .cleared(_, let freed):
            ContextCutDivider(glyph: .brush, title: Copy.chatClearedTitle(), notes: [clearedFreedText(freed)].compactMap { $0 }, detail: clearedDetail(agent: ProviderIdentityStore.shared.shortName(of: agent, host: host)), arrives: arrives)
        case .compacted(_, let cut):
            ContextCutDivider(glyph: cut.error == nil ? .arrowsMinimize : .warning, title: cut.title(), notes: [cut.sizes(), cut.saved].compactMap { $0 },
                              detail: cut.detail(agent: ProviderIdentityStore.shared.shortName(of: agent, host: host)), tint: cut.error == nil ? nil : .red, arrives: arrives)
        case .error(_, let text):
            ContextCutDivider(glyph: .warning, title: failedTurnBanner(agent: ProviderIdentityStore.shared.shortName(of: agent, host: host), error: text).title, tint: .red,
                              action: offersWayOut ? CutAction(glyph: .refresh, title: Copy.pieceTryAgain(), run: actions.retry) : nil, error: text, errorBlock: { AnyView(CodeBlockView(language: Copy.chatCodeOutput(), code: $0)) }, arrives: arrives, rowState: state)
        case .stopped:
            ContextCutDivider(glyph: .stopFilled, title: Copy.chatStoppedTurn(), tint: .orange,
                              action: offersWayOut ? CutAction(glyph: .playFilled, title: Copy.chatContinue(), run: actions.continueTurn) : nil, arrives: arrives)
        }
    }

    /// Whether the row's event is of this moment, so its cut comes in; the history, and a row scrolled back to, is simply there.
    private var arrives: Bool { time.map { (0..<3).contains(Date().timeIntervalSince(Date(ms: $0))) } ?? false }
}

/// The line under a message, drawn by `MessageFooter` from what this view reads: the row's hover, its copy tick and the settings. They are read here and not in
/// the row, so the pointer going over a message evaluates this line and not the row (nor the Markdown of its answer).
struct MessageRowFooter: View {
    let state: FeedRowState
    let text: String
    /// An answer (it offers the plain text of its Markdown, and the turn's line, at the left) and not the person's own message (Copy and Reply, at the right).
    let answer: Bool
    let summary: TurnSummary?
    let time: Int?
    let pinned: Bool
    let forkAt: Int?
    /// Whether Reply is offered: the conversation can take a quote (the sample of Settings offers it too).
    let canReply: Bool
    let agent: String
    let host: String
    @Environment(\.feedActions) private var feed
    @AppStorage(Preference.chatFooterTime) private var showsTime
    @AppStorage(Preference.chatFooterShows) private var shows
    @AppStorage(Preference.chatFooterNumbers) private var numbers
    @AppStorage(Preference.chatFooterDuration) private var duration

    var body: some View {
        // the copy button is AppKit's: the pointer over it can end the row's hover, so each control tells the state it is over it and keeps the line up itself
        let over = state.hovering || state.overCopy || state.overFork || state.overReply
        MessageFooter(
            parts: messageFooterParts(shows: shows, showsTime: showsTime, pointerOver: over, pinned: pinned, copied: state.copied),
            copied: state.copied, facts: summary.map { $0.footer ?? MessageFooterFacts($0) }, numbers: numbers, showsDuration: duration,
            agent: agent, host: host, actions: actions, trailing: answer == false, controlHover: { control, inside in
                switch control {
                case .copy: state.overCopy = inside
                case .reply: state.overReply = inside
                case .fork: state.overFork = inside
                }
            }
        ) {
            if let time { MessageTimeLabel(ms: time) }
        }
    }

    private var actions: MessageFooterActions {
        MessageFooterActions(
            copy: { copy(text) }, copyPlain: answer ? { copy(plainText(of: text)) } : nil,
            // Reply on the whole message: its start is the quote (a selection quotes just what is selected)
            reply: canReply == false ? nil : { feed.reply(quoteExcerpt(ofMessage: plainForQuote(splitQuote(text).rest))) },
            fork: forkAt.map { id in { feed.fork(at: id) } }, canFork: feed.model?.canFork ?? true
        )
    }

    /// Copies the message as it was written (its Markdown) and says so with a green tick for a moment.
    private func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        let state = state
        state.copied = true
        Task {
            try? await Task.sleep(for: .seconds(1.5))
            state.copied = false
        }
    }
}

/// What a turn leaves when it has no answer to hang its line from: the same line, its details alone.
private struct TurnEndLine: View {
    let summary: TurnSummary
    let agent: String
    let host: String
    @AppStorage(Preference.chatFooterNumbers) private var numbers
    @AppStorage(Preference.chatFooterDuration) private var duration

    var body: some View {
        MessageFooter(parts: .line, facts: summary.footer ?? MessageFooterFacts(summary), numbers: numbers, showsDuration: duration, agent: agent, host: host)
    }
}

/// The message being written. It reads its own text, so a streamed update evaluates this view and neither its row nor the conversation.
private struct StreamingMessage: View {
    let streamed: StreamedMessage

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s10) {
            MarkdownView(text: streamed.text, ended: false)
            // the cursor takes the footer's height, so the answer does not grow when it ends and the footer takes its place
            Text("▍").foregroundStyle(.secondary).frame(height: 24, alignment: .leading)
        }
    }
}

/// The time a message was written, in the General format; a relative one reads "2m ago", since it sits beside how long the turn took. `MessageFooter` builds it only
/// when the time is in view, so a message at rest has no clock ticking under it.
struct MessageTimeLabel: View {
    let ms: Int
    private let timeChanges = TimeFormatChanges()

    var body: some View {
        // a relative time ages while the row stays on screen
        TimelineView(.everyMinute) { context in
            Text(timeTextWithAgo(Date(ms: ms), now: context.date, format: timeChanges.format)).scaledFont(12).monospacedDigit().foregroundStyle(.secondary)
        }
    }
}

/// The folder the open session works from on its host: where a click on a file inside it is shown in Finder, on This Mac.
private struct WorkingFolderKey: EnvironmentKey { static let defaultValue: String? = nil }

/// The file explorer of the open session, which says which names of the conversation are files and opens one; with none, no name is a link.
private struct FileExplorerKey: EnvironmentKey { static let defaultValue: FileExplorerModel? = nil }

extension EnvironmentValues {
    var fileExplorer: FileExplorerModel? {
        get { self[FileExplorerKey.self] }
        set { self[FileExplorerKey.self] = newValue }
    }

    var workingFolder: String? {
        get { self[WorkingFolderKey.self] }
        set { self[WorkingFolderKey.self] = newValue }
    }
}
