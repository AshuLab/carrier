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
    /// What the turn that ended on this message says of itself (the model, how long, the tokens), shown on hover.
    let summary: TurnSummary?
    /// Whether the footer stays in view without the pointer: the last answer of the conversation.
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
    @AppStorage(Preference.chatMessageTimes) private var messageTimes
    /// What the row keeps for itself (hover, the copy tick) is the conversation's model's, so it is there when the lazy stack makes the row again; a row with no model (the Settings preview) keeps it here.
    @State private var kept = FeedRowState()
    private var state: FeedRowState { actions.model?.state(ofRow: row.id) ?? kept }
    private var hovering: Bool { state.hovering }
    private var copied: Bool { state.copied }
    private var overCopy: Bool { state.overCopy }
    private var overFork: Bool { state.overFork }
    private var overReply: Bool { state.overReply }

    init(row: FeedRow, time: Int?, summary: TurnSummary?, pinned: Bool, flipped: Binding<Set<String>>, agent: String, host: String, commands: [ChatCommand], offersWayOut: Bool, work: WorkState, forkAt: Int? = nil, mention: RowMention? = nil) {
        (self.row, self.time, self.summary, self.pinned, self.agent, self.host, self.commands, self.offersWayOut, self.work, self.forkAt, self.mention) = (row, time, summary, pinned, agent, host, commands, offersWayOut, work, forkAt, mention)
        _flipped = flipped
        flippedHere = flippedKeys(of: row.id, in: flipped.wrappedValue)
    }

    // everything the body draws from; `actions`, `messageTimes` and the other states and defaults of the row invalidate it by themselves
    static func == (a: Self, b: Self) -> Bool {
        a.row == b.row && a.time == b.time && a.summary == b.summary && a.pinned == b.pinned && a.flippedHere == b.flippedHere && a.agent == b.agent && a.host == b.host
            && a.commands == b.commands && a.offersWayOut == b.offersWayOut && a.work == b.work && a.forkAt == b.forkAt && a.mention == b.mention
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
                    QuoteInset(text: quote, jump: { actions.jump(to: quote, from: row.id) }).padding(.horizontal, Tokens.Space.s14).padding(.vertical, Tokens.Space.s8).frame(maxWidth: 440, alignment: .leading)
                        .glassSurface(.regular.tint(theme.accent.opacity(0.1)), flat: theme.accent.opacity(0.16), in: RoundedRectangle(cornerRadius: Tokens.Radius.panel))
                }
                if let from = mention?.from {
                    Button { actions.open(from.sessionId) } label: {
                        Label(Copy.chatReferenceSentFrom(title: ReferenceCatalog.of(host).title(of: from.sessionId) ?? from.title), icon: .message).labelStyle(.titleAndIcon).scaledFont(12).lineLimit(1)
                    }
                    .buttonStyle(.plain).foregroundStyle(.secondary).help(Copy.chatReferenceOpen())
                }
                if attached.paths.isEmpty == false { SentAttachments(paths: attached.paths, host: host).padding(.bottom, Tokens.Space.s3) }
                // what was typed and the texts pasted into it, in the order they were written
                ForEach(Array(parts.enumerated()), id: \.offset) { index, part in
                    switch part {
                    case .typed(let words):
                        VStack(alignment: .leading, spacing: Tokens.Space.s6) {
                            if index == 0, let quote = split.quote { QuoteInset(text: quote, jump: { actions.jump(to: quote, from: row.id) }) }
                            SentMessageText(text: words, commands: commands, host: host, references: mention?.references ?? [], openSession: { actions.open($0) })
                        }
                            .padding(.horizontal, Tokens.Space.s14).padding(.vertical, Tokens.Space.s8)
                            .glassSurface(.regular.tint(theme.accent.opacity(0.1)), flat: theme.accent.opacity(0.16), in: RoundedRectangle(cornerRadius: Tokens.Radius.panel))
                    case .pasted(let pasted):
                        PastedTextCard(text: pasted).frame(maxWidth: 440)
                    case .code(let language, let code):
                        CodeBlockView(language: language, code: code).frame(maxWidth: 560)
                    }
                }
                footer(text, summary: nil, asks: false)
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
                footer(text, summary: summary, asks: true, forkAt: forkAt)
            }
            .onHover { state.hovering = $0 }
            .onDisappear { state.hovering = false }
        case .turnEnd(_, let summary):
            Text(summary.text()).scaledFont(12).foregroundStyle(.secondary).textSelection(.enabled)
        case .tools(let id, let group):
            // a subagent keeps the line live while it runs, after the turn that launched it ended too
            ChatToolGroupView(id: id, group: group, live: work.live || group.runningSubagents > 0, waiting: work.waiting, since: work.since, flipped: $flipped)
        case .approval:
            EmptyView() // drawn over the message box, never in the feed (`visibleFeed`)
        case .decided(_, let text, let allow):
            ApprovalDecidedView(text: text, allow: allow)
        case .line(_, let text):
            HStack(spacing: Tokens.Space.s8) {
                Text(text).codeFont(12).foregroundStyle(.secondary).lineLimit(2).textSelection(.enabled)
                if let session = mention?.session {
                    Button(Copy.chatReferenceOpen()) { actions.open(session) }.buttonStyle(.carrier(.link))
                }
            }
        case .handedOver(_, let reach):
            DelegationCard(reach: reach, host: host, rowId: row.id)
        case .handedBack(_, let back):
            HandBackRow(back: back, rowId: row.id, arrives: arrives)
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

extension FeedRowView {
    /// Under a message: the copy button, Fork on the answer that offers it, its time and, for an agent message, what the turn that ended on it says of itself (the model as a
    /// chip, how long, the tokens). The row is the same height with or without them, so showing them moves nothing; they fade in and out.
    fileprivate func footer(_ text: String, summary: TurnSummary?, asks: Bool, forkAt: Int? = nil) -> some View {
        // the copy button is AppKit's: the pointer over it can end the row's hover, so over the button it keeps the footer up itself, and the button
        // stays hit-testable (it is only ever reached from inside the row, where the footer is already up)
        let shown = hovering || overCopy || overFork || overReply || pinned || copied
        return HStack(spacing: Tokens.Space.s14) {
            copyControl(text, asks: asks).opacity(shown ? 1 : 0)
            if actions.model != nil { replyControl(text).opacity(shown ? 1 : 0) }
            if let forkAt { forkControl(forkAt).opacity(shown ? 1 : 0) }
            stamp(shown: shown)
            if let summary { summaryView(summary).opacity(shown ? 1 : 0) }
        }
        .frame(height: 24)
        .animation(.easeInOut(duration: 0.18), value: shown)
    }

    private func summaryView(_ summary: TurnSummary) -> some View {
        let numbers = [summary.duration, summary.contextText(), summary.outText()]
            .compactMap { $0 }.joined(separator: " · ")
        return HStack(spacing: Tokens.Space.s10) {
            if let model = summary.shortModel {
                // an account that was given an icon, a color or a label says so here; one with none shows the model alone, as it always did
                let identity = ProviderIdentityStore.shared.identity(of: agent, host: host)
                Badge {
                    HStack(spacing: Tokens.Space.s5) {
                        if identity != .none {
                            AccountMark(account: agent, host: host, size: 11)
                            if let label = identity.label {
                                Text(label).fontWeight(.semibold)
                                Text("·")
                            }
                        }
                        Text(model)
                    }
                }
                .help([identity.label == nil ? nil : agent, summary.model ?? model].compactMap { $0 }.joined(separator: " · "))
            }
            if numbers.isEmpty == false {
                Text(numbers).scaledFont(12).foregroundStyle(Color.secondary.opacity(0.8)).help(summary.breakdown())
            }
        }
    }

    /// Copies the message as it was written (its Markdown) and says so with a green tick for a moment. An agent message also offers its plain text, with the
    /// Markdown marks taken out, from the menu next to the button.
    @ViewBuilder private func copyControl(_ text: String, asks: Bool) -> some View {
        let label = footerIcon(copied ? .check : .copy, tint: copied ? .green : .secondary)
        Group {
            if asks {
                Menu {
                    Button(Copy.chatCopyAsMarkdown()) { copy(text) }
                    Button(Copy.chatCopyAsPlainText()) { copy(plainText(text)) }
                } label: { label } primaryAction: { copy(text) }
                    .menuStyle(.button).menuIndicator(.hidden)
            } else {
                Button { copy(text) } label: { label }
            }
        }
        .buttonStyle(.carrier(.bare)).fixedSize()
        .onHover { state.overCopy = $0 }
        .help(Copy.chatCopyMessage()).accessibilityLabel(Copy.chatCopyMessage())
    }

    /// Reply on the whole message: its start is the quote (a selection quotes just what is selected).
    private func replyControl(_ text: String) -> some View {
        Button { actions.reply(quoteExcerpt(ofMessage: plainForQuote(splitQuote(text).rest))) } label: { footerIcon(.reply, tint: .secondary) }
            .buttonStyle(.carrier(.bare)).fixedSize()
            .onHover { state.overReply = $0 }
            .help(Copy.chatReplyToMessage()).accessibilityLabel(Copy.chatReplyToMessage())
    }

    private func forkControl(_ eventId: Int) -> some View {
        Button { actions.fork(at: eventId) } label: { footerIcon(.gitBranch, tint: .secondary) }
            .buttonStyle(.carrier(.bare)).fixedSize()
            .onHover { state.overFork = $0 }
            .help(Copy.chatForkFromHere()).accessibilityLabel(Copy.chatForkFromHere())
    }

    /// The face of a button of the footer; `.bare` gives it the fill under the pointer.
    private func footerIcon(_ icon: AppIcon, tint: Color) -> some View {
        Glyph(icon, size: 14).foregroundStyle(tint)
            .frame(width: 26, height: 22)
            .contentShape(RoundedRectangle(cornerRadius: Tokens.Radius.small))
    }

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

    /// The text with the inline marks (bold, links, code ticks) read and dropped; the line breaks and the code blocks stay as they are.
    private func plainText(_ markdown: String) -> String {
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        return (try? AttributedString(markdown: markdown, options: options)).map { String($0.characters) } ?? markdown
    }

    @ViewBuilder fileprivate func stamp(shown: Bool) -> some View {
        if let time { MessageTimeLabel(ms: time, mode: messageTimes, hovering: shown) }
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

/// The time a message was written, in the General format; a relative one reads "2m ago", since it sits beside how long the turn took. On hover it keeps its place and only fades in, so the rows do not jump.
struct MessageTimeLabel: View {
    let ms: Int
    let mode: MessageTimes
    let hovering: Bool
    private let timeChanges = TimeFormatChanges()

    var body: some View {
        if mode != .never {
            // a relative time ages while the row stays on screen
            TimelineView(.everyMinute) { context in
                Text(timeTextWithAgo(Date(ms: ms), now: context.date, format: timeChanges.format)).scaledFont(12).monospacedDigit().foregroundStyle(.secondary)
                    .opacity(mode.shows(hovering: hovering) ? 1 : 0)
            }
        }
    }
}

/// What a run of the agent's work draws itself from: whether it is the one working now, whether an approval holds it, when the turn began.
struct WorkState: Equatable {
    let live: Bool
    let waiting: Bool
    let since: Int?
}

/// What a row asks of the conversation (Continue, Try again, Fork), handed down the environment. It is the same value at every pass: it holds the
/// model and two are equal when they hold the same one, where a closure made at each pass would differ every time and invalidate every row that
/// reads it. Where a row is only shown (the Settings preview) there is no model and the actions do nothing.
struct FeedActions: Equatable {
    let model: ConversationModel?
    /// Opens another session of the list.
    var opens: (String) -> Void = { _ in }
    /// Opens a new session of this one's project with the words quoted in it (Reply's ⋯).
    var opensNew: (String) -> Void = { _ in }

    @MainActor var sessionId: String? { model?.sessionId }
    func open(_ id: String) { opens(id) }
    func continueTurn() { if let model { Task { await model.continueTurn() } } }
    func retry() { if let model { Task { await model.retry() } } }
    /// The words become the quote the next message replies to, and with an agent they are handed to it.
    @MainActor func reply(_ words: String, asking agent: ChatAgent? = nil) { model?.reply(to: words, asking: agent) }
    /// A click on the quote of a reply: goes to the words it quotes and lights them up.
    @MainActor func jump(to quote: String, from rowId: String) { model?.jumpToQuote(quote, from: rowId) }
    @MainActor func agentsToAsk() -> [ChatAgent] { model?.agentsToAsk ?? [] }
    @MainActor func newSession(quoting words: String) { opensNew(cutQuote(words)) }
    func fork(at eventId: Int) { if let model { Task { await model.fork(at: eventId) } } }

    static func == (a: Self, b: Self) -> Bool { a.model === b.model }
}

/// The id of the row being drawn, so a text inside it knows which row's state to read.
private struct FeedRowIdKey: EnvironmentKey { static let defaultValue: String? = nil }

private struct FeedActionsKey: EnvironmentKey { static let defaultValue = FeedActions(model: nil) }

/// The folder the open session works from on its host: where a click on a file inside it is shown in Finder, on This Mac.
private struct WorkingFolderKey: EnvironmentKey { static let defaultValue: String? = nil }

/// The host the open session lives on: a file outside the session's folder is a link only on This Mac, where Finder can show it.
private struct WorkingHostKey: EnvironmentKey { static let defaultValue = ServerChoice.thisMacID }

/// The file explorer of the open session, which says which names of the conversation are files and opens one; with none, no name is a link.
private struct FileExplorerKey: EnvironmentKey { static let defaultValue: FileExplorerModel? = nil }

extension EnvironmentValues {
    var workingHost: String {
        get { self[WorkingHostKey.self] }
        set { self[WorkingHostKey.self] = newValue }
    }

    var fileExplorer: FileExplorerModel? {
        get { self[FileExplorerKey.self] }
        set { self[FileExplorerKey.self] = newValue }
    }

    var workingFolder: String? {
        get { self[WorkingFolderKey.self] }
        set { self[WorkingFolderKey.self] = newValue }
    }

    var feedRowId: String? {
        get { self[FeedRowIdKey.self] }
        set { self[FeedRowIdKey.self] = newValue }
    }

    var feedActions: FeedActions {
        get { self[FeedActionsKey.self] }
        set { self[FeedActionsKey.self] = newValue }
    }
}
