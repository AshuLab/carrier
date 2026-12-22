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
    /// Fixture mode: the page of `--fixture-bg-page` opens once, not again each time the chat comes back and its task starts over.
    @State private var openedFixtureBackground = false
    /// The height of the conversation's pane, for the card over the message box to leave the box room (`cardRoom`).
    @State private var paneHeight: CGFloat = 0
    /// The height of the whole screen of the chat, under what covers it included (`chatHeight`).
    @State private var screenHeight: CGFloat = 0
    @State private var cancelled: CancelledPlan?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openStep) private var openStep
    @Environment(\.openBackground) private var openBackground
    @Environment(\.openSubagent) private var openSubagent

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
        let model = ConversationModel(hosts: { servers.connections.client(for: $0) }, key: key, memory: servers.fixtureMode ? .none : .userDefaults, offers: .shared, cacheRoot: SessionCache.appRoot)
        model.hydrateDraft(AllSessions.shared.row(for: key)?.draft)
        return model
    }

    var body: some View {
        ChatFeed(model: model, host: key.host, script: servers.fixtureMode ? servers.script : nil, retry: { Task { await model.retryPreparation() } }, cancel: cancelPreparation)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { paneHeight = $0 }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                ChatFooter(model: model, list: list, connection: servers.connections.connection(for: key.host), choosingAgent: $choosingAgent, autofocus: servers.fixtureMode && servers.script.chatFocus, backToList: { dismiss() })
                    .environment(\.conversationHeight, paneHeight).environment(\.chatHeight, screenHeight)
                    // the rows that pass under the foot fade out into the window, so the box and the notices stay readable (the bar has its own soft edge)
                    .background(alignment: .bottom) {
                        LinearGradient(colors: [Color.themeWindow.opacity(0), Color.themeWindow.opacity(0.92)], startPoint: .top, endPoint: .bottom)
                            .padding(.top, -Tokens.Space.s16).ignoresSafeArea(.container, edges: .bottom).allowsHitTesting(false)
                    }
            }
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { screenHeight = $0 }
            .overlay(alignment: .top) { CatchingUp(model: model) }
            .modifier(ChatHeader(key: key, servers: servers, list: list, model: model))
            .themedWindowBackground()
            .navigationBarTitleDisplayMode(.inline)
            .sheet(isPresented: $choosingAgent) { agentSheet.themed() }
            .sheet(item: $cancelled, onDismiss: { dismiss() }) { NewSessionFlow(servers: servers, restoring: (key.host, $0.plan)).themed() }
            .task {
                if servers.fixtureMode { FeedMeter.opening = CACurrentMediaTime() }
                list.open(key)
                if servers.fixtureMode, servers.script.chatAgentSheet { choosingAgent = true }
                if servers.fixtureMode, servers.script.chatAttach { model.files = fixtureAttachments(failed: servers.script.chatAttachFailed) }
                if servers.fixtureMode, let draft = servers.script.chatDraft { model.draft = draft.replacingOccurrences(of: "\\n", with: "\n") }
                // the person's first message shows while the host prepares the session, until it records it
                if let first = servers.takeFirstMessage(of: key) { model.show(firstMessage: first) }
                if servers.fixtureMode, servers.script.chatHostDown { servers.stopFixtureHosts() }
                async let played: Void = playFixture()
                await model.run()
                await played
            }
            .onDisappear {
                model.flushDraft()
                list.leave(key)
            }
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

    /// Fixture mode's `--fixture-bg-page <subagents|runs|created|processes>` and `--fixture-bg-subagent <title>`: the page, and the subagent's view over it, as the taps on the capsule and on the row would open them.
    private func openFixtureBackground() async {
        guard openedFixtureBackground == false, let page = servers.script.bgPage.flatMap(BackgroundKind.init(rawValue:)) ?? (servers.script.bgSubagent == nil ? nil : .subagents) else { return }
        openedFixtureBackground = true
        while model.loaded == false, Task.isCancelled == false { try? await Task.sleep(for: .milliseconds(50)) }
        try? await Task.sleep(for: .milliseconds(600))
        guard Task.isCancelled == false else { return }
        openBackground(BackgroundRoute(model: model, kind: page, levels: 1))
        guard let title = servers.script.bgSubagent, let subagent = model.subagents.subagents.first(where: { $0.name == title }) else { return }
        try? await Task.sleep(for: .milliseconds(600))
        openSubagent(SubagentRoute(model: model, call: subagent.id, levels: 2))
    }

    /// Fixture mode's `--fixture-say <words>`: writes the message and sends it as a person would, a moment after the session is read, with no tapping; `--fixture-answer <choice label>` answers the approval the same way.
    private func playFixture() async {
        guard servers.fixtureMode else { return }
        if let name = StepFixture.current?.detail { await openFixtureStep(name) }
        await openFixtureBackground()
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
            .glassSurface(.regular, flat: Color.themeRaised, in: Capsule())
            .padding(.top, Tokens.Space.s8)
            .transition(.opacity)
            .accessibilityElement(children: .combine)
        }
    }
}
