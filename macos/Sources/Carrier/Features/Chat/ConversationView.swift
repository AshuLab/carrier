import CarrierCore
import CarrierUI
import os
import SwiftUI

/// An open session's conversation: the feed of the person's messages and the agent's, newest at the bottom. It polls the sessions service
/// while it is on screen: the task ends, and with it the polling, when the person selects something else.
struct ConversationView: View {
    /// The smoke check reports how the feed is laid out from these.
    static let layout = "lazy stack, the newest events first and older ones when scrolled up, pages of \(ConversationModel.page) events, polled every \(Int(conversationTurnWait * 1000)) ms during a turn, every 2 s idle in front, every 5 s idle behind another app, and about every 30 s while hidden"
    /// The conversation's model, made the first time the body asks for it (`MadeOnce`).
    @State private var made: MadeOnce<ConversationModel>
    private var model: ConversationModel { made.value }
    @Environment(SessionActions.self) private var actions
    /// The session's files: the names it holds are asked again when a turn ends.
    @Environment(\.fileExplorer) private var explorer
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The tool groups and calls the person flipped from how the tools show, by id; here and not in each row, which the lazy stack may recreate.
    @State private var flipped: Set<String> = []
    @State private var boxFocused = false
    /// The times the global shortcut asked the box to dictate.
    @State private var dictations = 0
    /// Whether rows are animated in: not the ones the first answer brings, which are the history.
    @State private var animatesRows = false
    /// Whether the feed has been taken to its end after it loaded: until then it is not drawn, so the way down is not seen.
    @State private var positioned = false
    /// Whether the feed is scrolled to its top (older events are read then), and whether older ones are being read.
    @State private var atTop = false
    @State private var readingOlder = false
    /// The height of the conversation's pane, for what sits over the message box to leave it room (`cardRoom`).
    @State private var paneHeight: CGFloat = 0
    @State private var dockRoom: CGFloat = 0
    /// The room a scroll bar that stays on screen takes from the feed: the box under it leaves the same, so both are centred in the same width.
    @State private var scrollerRoom = ScrollerRoom.now
    @AppStorage(Preference.chatToolOutput) private var toolOutput
    @AppStorage(Preference.chatMessageSpacing) private var messageSpacing
    @AppStorage(Preference.chatShowReasoning) private var showsReasoning
    @AppStorage(Preference.chatFollowOutput) private var followsOutput
    /// Where the feed is scrolled to and which rows are on screen: in an object of their own, so the feed is not drawn again at each scroll
    /// (it would be at each poll, which scrolls to the end). Only the timeline reads which rows are on screen.
    @State private var scroll = ScrollState()
    /// The "session open" interval of the signposts, from the first thing the view does to the end drawn; a class so that holding it draws nothing again.
    @State private var opening = OpeningSignpost()
    /// One tick per turn for the timeline at the edge; see `onChange` of the feed's row count.
    @State private var markers: [TurnMarker] = []
    /// The feed's column; medium is the one of the mockups (chat-ui-conv2.html).
    @AppStorage(Preference.appearanceMessageWidth) private var messageWidth

    /// Where the first message of the session the draft opened is handed over, so it shows while the session is prepared.
    private let draft: NewSessionModel?
    /// Told with the plan the host gave back when a preparation was cancelled, so the app can show the draft with it.
    private let cancelled: (SessionPlan) -> Void
    /// Told the key of the session a fork of this one made (on the same host).
    private let forked: (SessionKey) -> Void
    /// Opens a new session of this one's project with the words quoted in it (Reply's ⋯).
    private let newSession: (SessionKey, String) -> Void
    /// The last shortcut that asked something of the conversation (focus the box, the latest message, fold the tools, copy the answer).
    private let request: ConversationRequest?
    /// The subagent views open over the conversation, the window's (`WindowShell.subagents`): the last one is shown. The header says of it
    /// what `header` is told, which is the window's too.
    @Binding private var subagents: [String]
    @Binding private var header: SubagentHeader?
    @Binding private var subagentsList: SubagentsList
    /// The window's header says of the background processes what this is told (`WindowShell.processes`).
    @Binding private var processes: ProcessesCard?
    /// What the window's header says when this is a provider run (`WindowShell.run`).
    @Binding private var run: OpenRun?

    init(
        key: SessionKey, draft: NewSessionModel? = nil, request: ConversationRequest? = nil, subagents: Binding<[String]> = .constant([]),
        header: Binding<SubagentHeader?> = .constant(nil), subagentsList: Binding<SubagentsList> = .constant(.empty), processes: Binding<ProcessesCard?> = .constant(nil), run: Binding<OpenRun?> = .constant(nil), forked: @escaping (SessionKey) -> Void = { _ in }, newSession: @escaping (SessionKey, String) -> Void = { _, _ in }, cancelled: @escaping (SessionPlan) -> Void = { _ in }
    ) {
        self.draft = draft
        self.request = request
        _subagents = subagents
        _header = header
        _subagentsList = subagentsList
        _processes = processes
        _run = run
        self.cancelled = cancelled
        self.forked = forked
        self.newSession = newSession
        // a `State` takes its first value at every pass over the parent's body and keeps the first: what is made here is made again and thrown away, so only the holder is
        _made = State(initialValue: MadeOnce { Self.makeModel(key: key) })
    }

    private static func makeModel(key: SessionKey) -> ConversationModel {
        // the events count the models made: one while the conversation stays open
        Signposts.render.emitEvent("ConversationModel init")
        let model = ConversationModel(hosts: { HostConnections.shared.client(for: $0) }, key: key, memory: .userDefaults, offers: .shared, cacheRoot: SessionCache.appRoot)
        // the quota that ran out is the session's host's: that host's usage is asked again, This Mac's included
        let usage = HostConnections.shared.connection(for: key.host)?.usage
        model.onQuotaError = { if let usage { Task { await usage.load(refresh: true) } } }
        return model
    }

    var body: some View {
        conversation
            // the conversation stays mounted under the subagent view, so Back finds its feed and its place as they were, but it is not drawn: the
            // subagent view replaces it, and nothing of it shows through the window's translucent surfaces; nothing under it takes keys or taps
            .opacity(subagents.isEmpty ? 1 : 0)
            .disabled(subagents.isEmpty == false)
            .accessibilityHidden(subagents.isEmpty == false)
            .overlay {
                if subagents.isEmpty == false {
                    Group {
                        if let work = model.openSubagent {
                            SubagentView(work: work, backToChat: { subagents = [] })
                                .id(subagents.last)
                        } else {
                            LoadingRow()
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color.themeWindow)
                }
            }
            .environment(\.feedActions, FeedActions(model: model, opens: { forked(SessionKey(host: model.key.host, id: $0)) }, opensNew: { newSession(model.key, $0) }))
            .environment(\.workingFolder, model.folder)
            .environment(\.workingHost, model.key.host)
            .onChange(of: subagents, initial: true) { before, stack in
                model.show(subagent: stack.last)
                if stack.isEmpty == false {
                    boxFocused = false
                } else if before.isEmpty == false {
                    // back in the conversation the box is where the person goes on, as when the session opened (the box stays mounted under the subagent view, so its `onAppear` does not run again)
                    boxFocused = true
                }
            }
            .onChange(of: model.openSubagent?.header) { _, shown in header = shown }
            .onChange(of: model.subagents, initial: true) { _, list in subagentsList = list }
            .onChange(of: model.processesCard, initial: true) { _, card in processes = card }
            .onChange(of: openRun, initial: true) { _, open in run = open }
            // what the explorer attaches goes to this session's box
            .onAppear { explorer?.message = model }
            .onDisappear { if explorer?.message === model { explorer?.message = nil } }
            // the agent may have made the files its messages name by now
            .onChange(of: model.busy) { was, busy in if was, busy == false { explorer?.links.turnEnded() } }
    }

    /// Cancel of a preparation, in its group: the plan and the text go back to the draft; a fork has none, and the host deletes it.
    private func cancelPreparation() {
        Task {
            let fork = model.preparingFork
            if let plan = await model.cancelPreparation() {
                actions.changed(model.key)
                cancelled(plan)
            } else if fork, model.preparationRefusal == nil {
                await actions.deletedByHost(model.key)
            }
        }
    }

    /// This conversation as a provider run, for the header; nil for any other.
    private var openRun: OpenRun? { model.parentId.map { OpenRun(title: model.hostTitle, parent: SessionKey(host: model.key.host, id: $0)) } }

    private var conversation: some View {
        // derived once per evaluation: the feed the tools' mode and the reasoning setting leave, with the closing lines folded into their messages
        let evaluation = Signposts.render.beginInterval("conversation body", id: Signposts.render.makeSignpostID())
        let shown = foldingClosingLines(visibleFeed(model.rows, mode: toolOutput, showsReasoning: showsReasoning))
        let ids = shown.rows.map(\.id)
        Signposts.render.endInterval("conversation body", evaluation, "\(model.rows.count) rows")
        return ScrollView {
            LazyVStack(alignment: .leading, spacing: messageSpacing.gap) {
                if model.loaded {
                    // the groups of a preparation (docs/adr/app/0098): the one the host is on is open, running or failed, and the ones that ended are folded; each stands under the first message,
                    // at the top for a fork, or after the message that brought a worktree back for a restore
                    let places = model.groups.map { (group: $0, place: preparationGroupPlace(of: $0, in: shown.rows)) }
                    let groupView = { (group: PreparationGroup) in
                        PreparationGroupView(
                            group: group, failed: group.live && preparationFailed(group.steps, preparation: model.preparation), refusal: group.live ? model.preparationRefusal : nil,
                            retry: { Task { await model.retryPreparation() } }, cancel: cancelPreparation
                        )
                        .padding(.top, Tokens.Space.s4)
                        .transition(.opacity.combined(with: .scale(scale: 0.98, anchor: .top)))
                    }
                    ForEach(places.filter { $0.place == .top }, id: \.group.id) { groupView($0.group) }
                    let derived = Signposts.render.beginInterval("conversation rows", id: Signposts.render.makeSignpostID())
                    let open = openOutcome(model.rows)
                    let (feed, closing) = shown
                    // the last answer is the one `chat.footerShows` can keep the line under it in view; the rest follow the pointer
                    let pinnedAnswer: String? = {
                        guard let index = feed.lastIndex(where: { if case .agent(_, _, false) = $0 { true } else { false } }) else { return nil }
                        return feed[index...].contains(where: { if case .agent(_, _, true) = $0 { true } else { false } }) ? nil : feed[index].id
                    }()
                    // the run the agent is working in, whether an approval holds it and when the turn began
                    let working = FeedWorking(feed: feed, times: model.times, waiting: pendingApprovals(model.rows).isEmpty == false, busy: model.busy, preparing: model.preparing)
                    let agents = rowAgents(feed, now: model.agent)
                    let forks = model.offeredForks
                    let _ = Signposts.render.endInterval("conversation rows", derived, "\(feed.count) rows")
                    ForEach(feed) { row in
                        FeedRowView(
                            row: row, time: model.times[row.id], summary: closing[row.id], pinned: row.id == pinnedAnswer, flipped: $flipped, agent: agents[row.id] ?? model.agent, host: model.key.host, commands: model.shownCommands, offersWayOut: row.id == open && model.refusedText == nil && model.takesMessages,
                            work: WorkState(live: row.id == working.run, waiting: working.waiting, since: working.began), forkAt: forks[row.id],
                            // the message just sent has its tags before the host's event comes with them
                            mention: model.mentions[row.id] ?? (row.id == "outgoing" || row.id == "first-message" ? RowMention(references: model.sentTags) : nil)
                        )
                        .equatable()
                        .transition(Self.transition(of: row))
                        ForEach(places.filter { $0.place == .after(row.id) }, id: \.group.id) { groupView($0.group) }
                    }
                    // between Enter and the first thing the agent does: the card of its work already, so the first step takes its place unseen
                    if working.thinking {
                        ChatToolGroupView(id: FeedItem.thinkingId, group: ToolGroup(calls: []), live: true, waiting: working.waiting, since: working.began, flipped: $flipped)
                            // gone at once when the answer or the first step takes its place: left to fade with the rows' animation it stays under the answer's first line
                            .transition(.asymmetric(insertion: .identity, removal: .opacity.animation(.linear(duration: 0.01))))
                    }
                } else if model.failure == nil {
                    LoadingRow()
                }
                if let failure = model.failure { ProblemNotice(text: failure, failed: true) }
            }
            .scrollTargetLayout()
            .padding(.horizontal, Tokens.Space.s40).padding(.vertical, Tokens.Space.s16)
            .padding(.bottom, dockRoom)
            .frame(maxWidth: messageWidth.points, alignment: .leading)
            .frame(maxWidth: .infinity)
            // the Reply pill is drawn over the rows, not by the text it is for (a footer or a card after it would cover it)
            .modifier(RepliesOverRows())
            // the count and whether the agent is busy (the dots of Thinking come and go with it)
            .animation(animatesRows && reduceMotion == false ? .smooth(duration: 0.28) : nil, value: [shown.rows.count, model.busy ? 1 : 0])
            .opacity(model.loaded == false || positioned ? 1 : 0)
        }
        // the end of the conversation is what shows; it stays in view as it grows only when Follow new output is on (the model says when to scroll)
        .defaultScrollAnchor(followsOutput ? .bottom : nil)
        .defaultScrollAnchor(.top, for: .alignment)
        .defaultScrollAnchor(dockRoom > 0 ? .top : (followsOutput ? .bottom : nil), for: .sizeChanges)
        .modifier(ScrollsWith(scroll: scroll))
        .onScrollGeometryChange(for: Bool.self) { $0.visibleRect.maxY >= $0.contentSize.height - 24 - dockRoom } action: { _, atEnd in model.atEnd = atEnd }
        .onScrollGeometryChange(for: Bool.self) { $0.visibleRect.minY <= 80 } action: { _, top in
            atTop = top
            if top { readOlder(above: shown.rows.first?.id) }
        }
        // a feed shorter than the pane is at its top from the start: older events are read once it is in place
        .onChange(of: positioned) { _, placed in if placed { readOlder(above: shown.rows.first?.id) } }
        .onScrollTargetVisibilityChange(idType: String.self, threshold: 0.5) { ids in
            if scroll.visible != Set(ids) { scroll.visible = Set(ids) }
        }
        .overlay(alignment: .leading) {
            if markers.count >= timelineMinimumTurns {
                TimelineOverlay(markers: markers, scroll: scroll)
                // the header takes the top and the box the bottom: the middle of the window's body, not of the scroll view's frame
                .padding(.top, Tokens.Space.timelineTop)
                .transition(.opacity)
            }
        }
        .onChange(of: followsOutput, initial: true) { _, follows in model.followsOutput = follows }
        // markers are rebuilt when the feed gains or loses a row, not at each token of the answer in progress nor at each scroll
        .onChange(of: shown.rows.count, initial: true) { markers = turnMarkers(in: shown.rows) }
        // eased like the rows that come in, so the two do not move against each other; it reads `scrolls` in a modifier of its own, as the model counts one for each update of the message being written
        .modifier(ScrollsToEnd(model: model, scroll: scroll, ids: ids, positioned: positioned))
        .modifier(ScrollsToQuote(model: model, scroll: scroll, ids: ids))
        .onChange(of: request) { if let request { perform(request.action) } }
        .onChange(of: model.loaded) { _, loaded in
            guard loaded else { return }
            Signposts.render.emitEvent("session loaded")
            Task {
                // opening a session shows its end, not the way there: the rows are measured as they come, so the end moves while they do;
                // it is gone to again, out of sight, until they have settled, and the feed fades in there
                for delay in [0, 90, 220] {
                    try? await Task.sleep(for: .milliseconds(delay))
                    withTransaction(Transaction(animation: nil)) { scroll.position.scrollTo(edge: .bottom) }
                    Signposts.render.emitEvent("session open scrolled")
                }
                try? await Task.sleep(for: .milliseconds(60))
                withAnimation(reduceMotion ? nil : .easeOut(duration: 0.18)) { positioned = true }
                if let state = opening.state {
                    Signposts.render.endInterval("session open", state, "\(model.rows.count) rows")
                    opening.state = nil
                }
                try? await Task.sleep(for: .milliseconds(400))
                animatesRows = true
            }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { paneHeight = $0 }
        .overlay(alignment: .bottom) {
            ConversationDock(model: model)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { dockRoom = $0 }
                .padding(.trailing, scrollerRoom)
        }
        .safeAreaInset(edge: .bottom, spacing: Tokens.Space.none) {
            Group { if model.archived && model.parentId == nil { archivedBox } else { box.environment(\.conversationHeight, paneHeight) } }
                .padding(.trailing, scrollerRoom)
        }
        .onReceive(NotificationCenter.default.publisher(for: ScrollerRoom.changed)) { _ in scrollerRoom = ScrollerRoom.now }
        .scaledFont(13)
        .task {
            opening.state = Signposts.render.beginInterval("session open", id: Signposts.render.makeSignpostID())
            model.onForked = { id in
                actions.changed(model.key)
                forked(SessionKey(host: model.key.host, id: id))
            }
            if let first = draft?.takeFirstMessage(of: model.sessionId) { model.show(firstMessage: first) }
            await model.run()
        }
    }

    /// The person is at the top of the feed: the events before its first row are read (from the cache, then from the host) and put in front, and the view stays on the row it was on.
    /// A feed shorter than the pane stays at its top, so it reads on until the pane is full or there is nothing older.
    private func readOlder(above top: String?) {
        guard readsOlder(positioned: positioned, atTop: atTop, hasOlder: model.hasOlder, reading: readingOlder), var top else { return }
        readingOlder = true
        Task {
            while true {
                let before = model.rows.first?.id
                await model.loadOlder()
                withTransaction(Transaction(animation: nil)) { scroll.position.scrollTo(id: top, anchor: .top) }
                try? await Task.sleep(for: .milliseconds(100))
                guard atTop, model.hasOlder, let first = model.rows.first?.id, first != before else { break }
                top = first
            }
            readingOlder = false
        }
    }

    /// A row comes in from the bottom and fades out, except an agent's message and the run of the agent's work: it grows in place as it is written, and the message in
    /// progress is replaced by the finished one (another row id) with nothing to see, so it does not leave and come in again when the
    /// answer ends.
    private static func transition(of row: FeedRow) -> AnyTransition {
        // the card of the agent's work is there from the first moment (see the card drawn while the agent starts), so it comes in with nothing to see
        switch row {
        case .agent, .tools: return .identity
        // a cut comes in by itself (`CutEntrance`), so the row does not slide
        case .switched, .switching, .cleared, .compacted, .forked, .stopped, .error, .notice(_, .conversationLost, _): return .identity
        default: break
        }
        return .asymmetric(insertion: .move(edge: .bottom).combined(with: .opacity), removal: .opacity)
    }

    private func perform(_ action: ConversationAction) {
        switch action {
        case .focusBox: boxFocused = true
        case .dictate: dictations += 1
        case .stopAgent: if model.busy, model.takesMessages { Task { await model.stop() } }
        case .stopSubagent: Task { await model.stopOpenSubagent() }
        case .stopTask(let id): Task { await model.stopTask(id) }
        case .stopSubagents: Task { await model.stopSubagents() }
        case .stopProcesses: Task { await model.stopProcesses() }
        case .clearSubagents: model.clearFinishedSubagents()
        case .clearProcesses: model.clearEndedProcesses()
        case .jumpToLatest: scroll.position.scrollTo(edge: .bottom)
        case .toggleToolFolds:
            flipped = togglingToolGroups(in: visibleFeed(model.rows, mode: toolOutput, showsReasoning: showsReasoning), flipped: flipped)
        case .copyLastAnswer:
            // the message being written is the last answer, and its row holds no text
            guard let answer = model.streamed.text.isEmpty ? lastAnswer(in: model.rows) : model.streamed.text else { return }
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(answer, forType: .string)
        }
    }

    /// An archived session is read only: a notice with Resume, which takes it out of the archive (the next poll gives the box back).
    private var archivedBox: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s8) {
            // two lines at most: with no limit this detail made the whole window lay out taller than it is, the notice below its edge
            ArchivedSessionNotice(resume: { Task { if let refusal = await actions.restore(model.key) { tell(refusal) } } })
            // an archived session can still be forked, and has no box under which to say why it was not
            if let refusal = model.refusal { ProblemNotice(text: refusal.shown()) }
        }
        .environment(\.alertSurface, .glass)
        .padding(.horizontal, Tokens.Space.s40).padding(.vertical, Tokens.Space.s12)
        .frame(maxWidth: messageWidth.points).frame(maxWidth: .infinity)
    }

    /// The message box, the same as the draft's (chat-ui-conv.html, section 3): the box with the
    /// session's provider and the options the provider lists in one button, and what the host refused under it.
    private var box: some View { ConversationBox(model: model, boxFocused: $boxFocused, dictations: dictations, backToParent: { forked(SessionKey(host: model.key.host, id: $0)) }) }
}

/// Makes its value the first time it is asked for and keeps it: held in a `State`, it is made once while the view lives, and not at each pass of the parent.
@MainActor final class MadeOnce<Value> {
    private let make: () -> Value
    private var made: Value?

    init(_ make: @escaping () -> Value) { self.make = make }

    /// Whether it has been made.
    var isMade: Bool { made != nil }

    var value: Value {
        if let made { return made }
        let value = make()
        made = value
        return value
    }
}

/// The "session open" interval, from the view's task to the end drawn (`ConversationView.opening`).
private final class OpeningSignpost {
    var state: OSSignpostIntervalState?
}
