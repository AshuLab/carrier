import CarrierCore
import CarrierUI
import SwiftUI

/// An open session: the frame of the chat. The title and where it runs in the bar, the conversation (`ChatFeed`), the held message and the message box at the foot with the agent chip that opens the agent sheet.
/// The model is `CarrierCore`'s `ConversationModel`, the Mac's own: it draws what the app kept of the session at once (the cache) and catches up with the server, holds a message written while a turn is open and sends it when the turn ends, and
/// says when the session was deleted from another device. Opening and leaving the session marks it seen (`SessionsList.open` and `leave`, the Mac's rules). A cancelled preparation gives the first message back to a new session's draft, which opens over this screen.
struct ChatScreen: View {
    let key: SessionKey
    let servers: PhoneServers
    let list: SessionsList
    @State private var made: MadeOnce<ConversationModel>
    @State private var choosingAgent = false
    /// The height of the conversation's pane, for the card over the message box to leave the box room (`cardRoom`).
    @State private var paneHeight: CGFloat = 0
    /// The height of the whole screen of the chat, under what covers it included (`chatHeight`).
    @State private var screenHeight: CGFloat = 0
    @State private var cancelled: CancelledPlan?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openStep) private var openStep

    /// The plan a cancelled preparation gave back, for the draft that opens over this screen.
    struct CancelledPlan: Identifiable {
        let id = UUID()
        let plan: SessionPlan
    }

    init(key: SessionKey, servers: PhoneServers, list: SessionsList) {
        self.key = key
        self.servers = servers
        self.list = list
        // the first value is made at every pass of the parent and only the first kept: what is made here is the holder, not the model
        _made = State(initialValue: MadeOnce { Self.makeModel(key: key, servers: servers) })
    }

    private var model: ConversationModel { made.value }

    private static func makeModel(key: SessionKey, servers: PhoneServers) -> ConversationModel {
        // fixture mode keeps nothing: no preferences and, unless `CARRIER_SESSION_CACHE` names a folder, no cache
        ConversationModel(hosts: { servers.connections.client(for: $0) }, key: key, memory: servers.fixtureMode ? .none : .userDefaults, offers: .shared, cacheRoot: SessionCache.appRoot)
    }

    var body: some View {
        ChatFeed(model: model, host: key.host, script: servers.fixtureMode ? servers.script : nil, retry: { Task { await model.retryPreparation() } }, cancel: cancelPreparation)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { paneHeight = $0 }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                ChatFooter(model: model, list: list, connection: servers.connections.connection(for: key.host), choosingAgent: $choosingAgent, autofocus: servers.fixtureMode && servers.script.chatFocus, backToList: { dismiss() })
                    .environment(\.conversationHeight, paneHeight).environment(\.chatHeight, screenHeight)
            }
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { screenHeight = $0 }
            .overlay(alignment: .top) { CatchingUp(model: model) }
            .modifier(ChatHeader(key: key, list: list, model: model))
            .navigationBarTitleDisplayMode(.inline)
            .sheet(isPresented: $choosingAgent) { agentSheet.themed() }
            .sheet(item: $cancelled, onDismiss: { dismiss() }) { NewSessionFlow(servers: servers, restoring: (key.host, $0.plan)).themed() }
            .task {
                if servers.fixtureMode { FeedMeter.opening = CACurrentMediaTime() }
                list.open(key)
                if servers.fixtureMode, servers.script.chatAgentSheet { choosingAgent = true }
                if servers.fixtureMode, let draft = servers.script.chatDraft { model.draft = draft.replacingOccurrences(of: "\\n", with: "\n") }
                // the person's first message shows while the host prepares the session, until it records it
                if let first = servers.takeFirstMessage(of: key) { model.show(firstMessage: first) }
                if servers.fixtureMode, servers.script.chatHostDown { servers.stopFixtureHosts() }
                async let played: Void = playFixture()
                await model.run()
                await played
            }
            .onDisappear { list.leave(key) }
    }

    private var agentSheet: some View {
        let offers = servers.connections.connection(for: key.host)?.offers
        return AgentSheet(
            tabs: model.agentTabs(offers: offers), agent: model.pendingAgent ?? model.agent, options: model.shownOptions,
            emptyNote: model.pendingAgent.map { Copy.chatComposerTakingOver(agent: $0) } ?? (model.asleep ? Copy.chatComposerAsleep() : Copy.chatComposerReading()), locked: model.canSwitchNow == false,
            chooseAgent: { model.chooseAgent($0) }, choose: { option, value in Task { await model.setOption(option, value) } }
        )
    }

    /// Cancel of a preparation: the host deletes the session and the first message goes back to a draft of a new one, which opens over this screen; a fork has none, and the screen goes back to the list.
    private func cancelPreparation() {
        Task {
            let fork = model.preparingFork
            if let plan = await model.cancelPreparation() {
                cancelled = CancelledPlan(plan: plan)
            } else if fork, model.preparationRefusal == nil {
                dismiss()
            }
        }
    }

    /// Fixture mode's `--fixture-detail <big|long|failed|cut|diff|live>`: opens that step's whole text, as a tap on its "See all" does, once the session is read (`FixtureConversation.work`'s `detail`).
    private func openFixtureStep(_ name: String) async {
        while model.loaded == false, Task.isCancelled == false { try? await Task.sleep(for: .milliseconds(50)) }
        try? await Task.sleep(for: .milliseconds(600))
        guard Task.isCancelled == false else { return }
        for case .tools(let id, let group) in model.rows {
            guard let call = group.call(id: "d-\(name)") else { continue }
            StepMeter.opening = CACurrentMediaTime()
            openStep(StepRoute(model: model, row: id, call: call))
            return
        }
    }

    /// Fixture mode's `--fixture-say <words>`: writes the message and sends it as a person would, a moment after the session is read, with no tapping; `--fixture-answer <choice label>` answers the approval the same way.
    private func playFixture() async {
        guard servers.fixtureMode else { return }
        if let name = StepFixture.current?.detail { await openFixtureStep(name) }
        if let words = servers.script.chatSay {
            while model.loaded == false, Task.isCancelled == false { try? await Task.sleep(for: .milliseconds(50)) }
            try? await Task.sleep(for: .milliseconds(servers.script.chatSayDelay))
            guard Task.isCancelled == false else { return }
            model.draft = words
            await model.submit()
        }
        if let label = servers.script.chatAnswer {
            while model.loaded == false, Task.isCancelled == false { try? await Task.sleep(for: .milliseconds(50)) }
            try? await Task.sleep(for: .milliseconds(servers.script.chatAnswerDelay))
            guard Task.isCancelled == false, let card = pendingApprovals(model.rows).first, let choice = card.choices.first(where: { $0.label == label }) else { return }
            await model.answer(card.approvalId, choice: choice.id, answers: card.questions.isEmpty ? nil : Dictionary(uniqueKeysWithValues: card.questions.map { ($0.question, $0.options.first?.label ?? "") }))
        }
    }
}

/// The bar: the session's title and under it where it runs (the server, the project and the branch of a worktree). The list's row names them at once; a session the list does not hold (deleted, or a child) says what the host said.
private struct ChatHeader: ViewModifier {
    let key: SessionKey
    let list: SessionsList
    let model: ConversationModel

    func body(content: Content) -> some View {
        let row = list.rows.first { $0.key == key }
        let place = [list.hosts.count > 1 ? list.hosts.first { $0.id == key.host }?.name : nil, row?.workspace, row?.branch].compactMap { $0 }.joined(separator: " · ")
        content
            .navigationTitle(row?.title ?? model.hostTitle ?? "")
            .navigationSubtitle(place)
    }
}

/// The glass pill that says the screen shows what was kept and is reading what happened since.
private struct CatchingUp: View {
    let model: ConversationModel

    var body: some View {
        if model.loaded, model.answered == false, model.failure == nil, model.gone == false {
            HStack(spacing: Tokens.Space.s8) {
                ProgressView().controlSize(.small)
                Text(Copy.phoneChatCatchingUp()).scaledFont(13, weight: .medium)
            }
            .padding(.horizontal, Tokens.Space.s12).padding(.vertical, Tokens.Space.s6)
            .glassSurface(.regular, flat: Color(.secondarySystemBackground), in: Capsule())
            .padding(.top, Tokens.Space.s8)
            .transition(.opacity)
            .accessibilityElement(children: .combine)
        }
    }
}
