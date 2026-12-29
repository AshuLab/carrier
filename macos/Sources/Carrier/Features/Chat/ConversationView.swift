import CarrierCore
import CarrierUI
import os
import SwiftUI

/// An open session's conversation: the feed of the person's messages and the agent's, newest at the bottom. It polls the sessions service
/// while it is on screen: the task ends, and with it the polling, when the person selects something else.
struct ConversationView: View {
    /// The smoke check reports how the feed is laid out from these.
    static let layout = "own list of hosted rows, the newest events first and older ones before the top is reached, pages of \(ConversationModel.page) events, polled every \(Int(conversationTurnWait * 1000)) ms during a turn, every 2 s idle in front, every 5 s idle behind another app, and about every 30 s while hidden"
    /// The conversation's model, found or made the first time the body asks for it (`MadeOnce`, `OpenConversations`).
    @State private var made: MadeOnce<ConversationModel>
    private var model: ConversationModel { made.value }
    @Environment(SessionActions.self) private var actions
    /// The session's files: the names it holds are asked again when a turn ends.
    @Environment(\.fileExplorer) private var explorer
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var boxFocused = false
    /// The times the global shortcut asked the box to dictate.
    @State private var dictations = 0
    /// The height of the conversation's pane, for what sits over the message box to leave it room (`cardRoom`).
    @State private var paneHeight: CGFloat = 0
    /// The height of what floats over the end of the feed, which leaves it that much room.
    @State private var dockRoom: CGFloat = 0
    @State private var attachNotice: String?
    /// The room a scroll bar that stays on screen takes from the feed: the box under it leaves the same, so both are centred in the same width.
    @State private var scrollerRoom = ScrollerRoom.now
    @AppStorage(Preference.chatToolOutput) private var toolOutput
    @AppStorage(Preference.chatMessageSpacing) private var messageSpacing
    @AppStorage(Preference.chatShowReasoning) private var showsReasoning
    @AppStorage(Preference.chatFollowOutput) private var followsOutput
    @State private var position = FeedPosition()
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
    /// A voice call: it is spoken, so its box shows only when Settings, Calls says so, and never in a past one.
    private let isCall: Bool
    @AppStorage(Preference.callMessageBox) private var callHasBox
    private var hidesBox: Bool { isCall && (model.archived || callHasBox == false) }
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
        header: Binding<SubagentHeader?> = .constant(nil), subagentsList: Binding<SubagentsList> = .constant(.empty), processes: Binding<ProcessesCard?> = .constant(nil), run: Binding<OpenRun?> = .constant(nil), isCall: Bool = false, forked: @escaping (SessionKey) -> Void = { _ in }, newSession: @escaping (SessionKey, String) -> Void = { _, _ in }, cancelled: @escaping (SessionPlan) -> Void = { _ in }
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
        self.isCall = isCall
        self.newSession = newSession
        // a `State` takes its first value at every pass over the parent's body and keeps the first: what is made here is made again and thrown away, so only the holder is
        _made = State(initialValue: MadeOnce { Self.makeModel(key: key) })
    }

    static func makeModel(key: SessionKey) -> ConversationModel {
        let model = OpenConversations.shared.model(for: key) {
            // the events count the models made: one while the conversation stays open
            Signposts.render.emitEvent("ConversationModel init")
            return ConversationModel(hosts: { HostConnections.shared.client(for: $0) }, key: key, memory: .userDefaults, offers: .shared, cacheRoot: SessionCache.appRoot)
        }
        model.hydrateDraft(AllSessions.shared.row(for: key)?.draft)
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
            .environment(\.feedActions, FeedActions(model: model, hasBox: hidesBox == false, opens: { forked(SessionKey(host: $1 ?? model.key.host, id: $0)) }, opensNew: { newSession(model.key, $0) }))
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
            .onDisappear {
                model.flushDraft()
                if explorer?.message === model { explorer?.message = nil }
            }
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
        opening.begin()
        let evaluation = Signposts.render.beginInterval("conversation body", id: Signposts.render.makeSignpostID())
        let shown = foldingClosingLines(visibleFeed(model.rows, mode: toolOutput, showsReasoning: showsReasoning))
        let entries = model.feedEntries(shown)
        Signposts.render.endInterval("conversation body", evaluation, "\(model.rows.count) rows")
        return ZStack(alignment: .top) {
            if model.loaded {
                FeedList(
                    entries: entries, model: model, position: position, width: messageWidth.points, gap: messageSpacing.gap, room: dockRoom, followsOutput: followsOutput,
                    placed: { opening.end(rows: entries.count) }, cancelPreparation: cancelPreparation
                )
            } else if let failure = model.failure {
                ProblemNotice(text: failure, failed: true).padding(.horizontal, Tokens.Space.s40).padding(.vertical, Tokens.Space.s16).frame(maxWidth: messageWidth.points)
            } else {
                SlowLoadingRow()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .overlay(alignment: .bottom) { FeedEndButton(feed: shown.rows, position: position).padding(.bottom, dockRoom) }
        .overlay(alignment: .leading) {
            if markers.count >= timelineMinimumTurns {
                TimelineOverlay(markers: markers, position: position)
                // the header takes the top and the box the bottom: the middle of the window's body, not of the scroll view's frame
                .padding(.top, Tokens.Space.timelineTop)
                .transition(.opacity)
            }
        }
        // markers are rebuilt when the feed gains or loses a row, not at each token of the answer in progress nor at each scroll
        .onChange(of: shown.rows.count, initial: true) { markers = turnMarkers(in: shown.rows) }
        // the message is seen going, wherever the person was reading
        .onChange(of: model.submits) { position.sent() }
        .onChange(of: model.jumps) { if let row = model.jumpRow { position.go(to: .middle(row)) } }
        .onChange(of: request) { if let request { perform(request.action) } }
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { paneHeight = $0 }
        .overlay(alignment: .bottom) {
            ConversationDock(model: model, attachNotice: $attachNotice, hasBox: hidesBox == false)
                .environment(\.conversationHeight, paneHeight)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { dockRoom = $0 }
                .padding(.trailing, scrollerRoom)
        }
        .safeAreaInset(edge: .bottom, spacing: Tokens.Space.none) {
            Group {
                if hidesBox {
                    // no room taken either; what it asks for is in the dock
                } else if model.archived && model.parentId == nil { archivedBox } else { box }
            }
                .padding(.trailing, scrollerRoom)
        }
        .onReceive(NotificationCenter.default.publisher(for: ScrollerRoom.changed)) { _ in scrollerRoom = ScrollerRoom.now }
        .scaledFont(13)
        .task {
            model.onForked = { id in
                actions.changed(model.key)
                forked(SessionKey(host: model.key.host, id: id))
            }
            if let first = draft?.takeFirstMessage(of: model.sessionId) { model.show(firstMessage: first) }
            await model.run()
        }
    }

    private func perform(_ action: ConversationAction) {
        switch action {
        case .focusBox: boxFocused = true
        case .dictate: dictations += 1
        case .stopAgent: if model.showsStop { Task { await model.stop() } }
        case .stopSubagent: Task { await model.stopOpenSubagent() }
        case .stopTask(let id): Task { await model.stopTask(id) }
        case .stopSubagents: Task { await model.stopSubagents() }
        case .stopProcesses: Task { await model.stopProcesses() }
        case .clearSubagents: model.clearFinishedSubagents()
        case .clearProcesses: model.clearEndedProcesses()
        case .jumpToLatest: position.go(to: .end)
        case .toggleToolFolds:
            model.flipped = togglingToolGroups(in: visibleFeed(model.rows, mode: toolOutput, showsReasoning: showsReasoning), flipped: model.flipped)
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

    private var box: some View { ConversationBox(model: model, boxFocused: $boxFocused, dictations: dictations, attachNotice: $attachNotice, backToParent: { forked(SessionKey(host: model.key.host, id: $0)) }) }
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

/// The "session open" interval, from the first body of the view to its feed in place (`ConversationView.opening`).
private final class OpeningSignpost {
    private var state: OSSignpostIntervalState?
    private var began = false

    func begin() {
        guard began == false else { return }
        began = true
        state = Signposts.render.beginInterval("session open", id: Signposts.render.makeSignpostID())
    }

    func end(rows: Int) {
        guard let state else { return }
        Signposts.render.endInterval("session open", state, "\(rows) rows")
        self.state = nil
    }
}
