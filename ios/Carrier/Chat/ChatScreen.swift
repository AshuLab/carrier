import CarrierCore
import CarrierUI
import SwiftUI

/// An open session: the frame of the chat. The title and where it runs in the bar, the conversation (`ChatFeed`, with the dock over its end) and, at the foot, the message box with the agent chip that opens the agent sheet.
/// The model is `CarrierCore`'s `ConversationModel`, the Mac's own: it draws what the app kept of the session at once (the cache) and catches up with the server, holds a message written while a turn is open and sends it when the turn ends, and
/// says when the session was deleted from another device. Opening and leaving the session marks it seen (`SessionsList.open` and `leave`, the Mac's rules).
/// A new session is this same screen before there is a session (`init(new:)`, `NewChat`): the empty chat (`EmptyChat`) over the same message box, its title a button that asks where again. Sending turns it into the session's chat where it is, and
/// leaving it keeps what is written on the server as a draft. A cancelled preparation gives the first message back to such a draft, in place.
struct ChatScreen: View {
    let servers: PhoneServers
    let list: SessionsList
    /// The session this screen was opened on; nil for one that started as a new session.
    private let opened: SessionKey?
    private var route: NewChatRoute.Place?
    /// The new session: set by the way in, and again by a cancelled preparation.
    @State private var chat: NewChat?
    @State private var held = HeldConversation()
    /// The list has had the session's row: from then on not having it is a deletion.
    @State private var listed = false
    /// The picker's sheet, over a new session's screen.
    @State private var picking = false
    @State private var choosingAgent = false
    /// Asks before a message of this screen's box names a host its server may not use.
    @State private var hostPermissions = HostPermissions()
    /// Sends and answers that the server did not take, for the toast.
    @State private var missed = 0
    /// The branch sheet, over a new session's screen.
    @State private var choosingBranch = false
    /// Fixture mode: the page of `--fixture-bg-page` opens once, not again each time the chat comes back and its task starts over.
    @State private var openedFixtureBackground = false
    @State private var paneHeight: CGFloat = 0
    /// The height of the whole screen of the chat, under what covers it included (`chatHeight`).
    @State private var screenHeight: CGFloat = 0
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    @Environment(\.shell) private var shell
    @Environment(\.chatHandover) private var chatHandover
    @Environment(\.wideLayout) private var wide
    @Environment(\.openStep) private var openStep
    @Environment(\.openBackground) private var openBackground
    @Environment(\.openSubagent) private var openSubagent

    init(key: SessionKey, servers: PhoneServers, list: SessionsList) {
        opened = key
        self.servers = servers
        self.list = list
    }

    init(new route: NewChatRoute, servers: PhoneServers, list: SessionsList) {
        opened = nil
        self.route = route.place
        _chat = State(initialValue: route.place.chat)
        self.servers = servers
        self.list = list
    }

    /// The session on screen; nil while it is a new session's draft.
    private var key: SessionKey? {
        if let chat { return chat.sent }
        return opened
    }

    private var conversation: ConversationModel? { open?.model }

    private var open: OpenConversation? {
        guard let key, let chatHandover else { return nil }
        return held.of(key, in: chatHandover) {
            let made = Self.makeModel(key: key, servers: servers)
            if chat?.sent == key { chat?.seed(made) }
            return made
        }
    }

    /// The server of the screen: the session's, or the draft's.
    private var host: String? { key?.host ?? chat?.hostId }
    private var connection: HostConnection? { host.flatMap { servers.connections.connection(for: $0) } }
    private var offline: Bool { connection?.downSince != nil }

    /// Nothing of the session is kept and its server does not answer: the feed says so in place of the capsule.
    private func cold(_ model: ConversationModel?) -> Bool {
        guard let model, model.loaded == false, model.firstMessage == nil, model.unreachable else { return false }
        return connection.map { ServerStanding(of: $0).needsPerson } != true
    }

    /// The screen shows what was kept and is reading what happened since.
    private func catchingUp(_ model: ConversationModel?) -> String? {
        guard let model, model.loaded, model.answered == false, model.gone == false else { return nil }
        return model.failure == nil || model.unreachable ? Copy.phoneChatCatchingUp() : nil
    }

    private static func makeModel(key: SessionKey, servers: PhoneServers) -> ConversationModel {
        // fixture mode keeps nothing: no preferences and, unless `CARRIER_SESSION_CACHE` names a folder, no cache
        let model = ConversationModel(hosts: { servers.connections.client(for: $0) }, key: key, memory: servers.fixtureMode ? .none : .userDefaults, offers: .shared, cacheRoot: SessionCache.appRoot)
        model.hydrateDraft(AllSessions.shared.row(for: key)?.draft)
        return model
    }

    var body: some View {
        let model = conversation
        ZStack { content(model) }
            // the first message rises from the box as the empty chat gives way to the conversation
            .smoothly(0.35, value: key)
            .environment(\.conversationHeight, paneHeight).environment(\.chatHeight, screenHeight)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { paneHeight = $0 }
            // under the foot's inset, so the toast stands over the box and not on it
            .offlineToast(missed + list.missed)
            .safeAreaInset(edge: .bottom, spacing: 0) { foot(model) }
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { screenHeight = $0 }
            .connectionCapsuleAbove(servers, only: host, otherwise: catchingUp(model), hidden: model == nil || cold(model))
            .onChange(of: model?.refusal) {
                // the server did not take it: the words stay in the box, and no banner blames the agent
                guard let model, model.refusal?.isConnection == true else { return }
                model.giveBackUnsent()
                missed += 1
            }
            .onChange(of: model?.optionRefusal) { if model?.dropUnreachedOption() == true { missed += 1 } }
            .onChange(of: chat?.draft?.refusal) { _, refusal in
                guard refusal?.isConnection == true else { return }
                chat?.draft?.clearRefusal()
                missed += 1
            }
            .modifier(ChatHeader(key: key, chat: chat, servers: servers, list: list, model: model, repick: { picking = true }))
            .themedWindowBackground()
            .navigationBarTitleDisplayMode(.inline)
            .sheet(isPresented: $choosingAgent) { agentSheet.themed() }
            .sheet(isPresented: $choosingBranch) { branchSheet.themed() }
            // closed with no project for the draft to be on, there is nothing to show
            .sheet(isPresented: $picking, onDismiss: { if let chat, chat.draft == nil { dismiss() } }) { picker }
            .task(id: chat.map(ObjectIdentifier.init)) { await prepare() }
            .task(id: key) { await follow() }
            .onChange(of: key.flatMap { list.row(for: $0) } != nil, initial: true) { _, has in if has { listed = true } }
            .onDisappear { leave() }
            .onChange(of: phase) { _, now in if now == .background { saveForBackground() } }
            .hostPermissionAlerts(hostPermissions)
    }

    @ViewBuilder private func content(_ model: ConversationModel?) -> some View {
        if let model, let open {
            let dock = ChatDock(model: model, list: list, awaited: awaited, offers: connection?.offers, offline: offline)
            ChatFeed(model: model, opened: open.opened, place: open.place, dock: dock, connection: connection, host: model.key.host, script: servers.fixtureMode ? servers.script : nil, retry: { Task { await model.retryPreparation() } }, cancel: { cancelPreparation(model) })
                // a new session's: from just over the box, not from under the keyboard
                .moving(.offset(y: max(0, paneHeight - Tokens.Space.s40 * 2)).combined(with: .opacity))
        } else if let chat, let draft = chat.draft {
            EmptyChat(chat: chat, model: draft, colors: servers.hostColors, openBranch: { choosingBranch = true })
                // room of its own: the project's name would be under it
                .connectionCapsuleAbove(servers, only: host)
                .moving(.opacity)
        } else {
            ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    /// The session was just made here and the list has not had it yet.
    private var awaited: Bool { chat != nil && listed == false }

    private func foot(_ model: ConversationModel?) -> some View {
        ChatFooter(model: model, chat: chat, awaited: awaited, list: list, connection: connection, choosingAgent: $choosingAgent,
            autofocus: (chat != nil && key == nil) || (servers.fixtureMode && servers.script.chatFocus), backToList: { dismiss() })
            .chatColumn()
            // the rows that pass under the foot fade out into the window, so the box and the notices stay readable (the bar has its own soft edge)
            .background(alignment: .bottom) {
                LinearGradient(colors: [Color.themeWindow.opacity(0), Color.themeWindow.opacity(0.92)], startPoint: .top, endPoint: .bottom)
                    .padding(.top, -Tokens.Space.s16).ignoresSafeArea(.container, edges: .bottom).allowsHitTesting(false)
            }
    }

    @ViewBuilder private var picker: some View {
        if let chat {
            NewSessionFlow(servers: servers, picker: chat.picker, colors: servers.hostColors, current: chat.project?.id) { choice in
                chat.choose(choice)
                picking = false
            }
            .themed()
        }
    }

    @ViewBuilder private var branchSheet: some View {
        if let chat, let draft = chat.draft {
            BranchSheet(model: draft, place: [chat.name(), draft.draftHost.name].filter { $0.isEmpty == false }.joined(separator: " · "))
                .themed()
        }
    }

    /// Follows the way into a new session: a project that no server lists (or that did not answer in time) is picked by the person.
    private func prepare() async {
        guard let chat, chat.sent == nil else { return }
        await chat.prepare()
        if chat.needsProject { picking = true }
        // fixture mode's `--fixture-new agent`, once the box has the keyboard, as a tap on its button would find it
        if servers.fixtureMode, servers.script.newSession == "agent" {
            try? await Task.sleep(for: .seconds(1))
            choosingAgent = true
        }
        // and `branch`, once the script has had the draft's folder read
        if servers.fixtureMode, servers.script.newSession == "branch" {
            try? await Task.sleep(for: .seconds(1))
            choosingBranch = true
        }
    }

    /// Reads the session on screen for as long as it is.
    private func follow() async {
        guard let model = conversation else { return }
        if servers.fixtureMode { FeedMeter.opening = CACurrentMediaTime() }
        list.open(model.key)
        open?.screen = held
        if servers.fixtureMode, servers.script.chatAgentSheet { choosingAgent = true }
        if servers.fixtureMode, servers.script.chatAttach { model.files = fixtureAttachments(failed: servers.script.chatAttachFailed) }
        if servers.fixtureMode, let draft = servers.script.chatDraft { model.draft = draft.replacingOccurrences(of: "\\n", with: "\n") }
        if servers.fixtureMode, servers.script.chatHostDown { servers.stopFixtureHosts() }
        async let played: Void = playFixture(model)
        await model.run()
        await played
    }

    private func leave() {
        if let open {
            open.model.flushDraft()
            // the screen of the other layout may be showing it already
            if open.screen == nil || open.screen === held {
                list.leave(open.model.key)
                open.screen = nil
            }
            chatHandover?.leave(open, wide: wide)
        } else {
            chat?.leave()
        }
    }

    /// The app goes to the background: what is unsent is saved now, with the time the system gives for it. A screen that was left already saved as it went.
    private func saveForBackground() {
        if let model = conversation { return model.flushDraft() }
        guard let chat else { return }
        let time = BackgroundTime()
        Task {
            await chat.leave().value
            time.end()
        }
    }

    @ViewBuilder private var agentSheet: some View {
        let offers = (key?.host ?? chat?.draft?.hostId).flatMap { servers.connections.connection(for: $0)?.offers }
        if let model = conversation {
            AgentSheet(
                tabs: model.agentTabs(offers: offers), agent: model.pendingAgent ?? model.agent, options: model.shownOptions,
                empty: agentEmptyState(model), locked: model.canSwitchNow == false,
                chooseAgent: { model.chooseAgent($0) }, choose: { option, value in Task { await model.setOption(option, value) } }
            )
        } else if let draft = chat?.draft {
            AgentSheet(
                tabs: agentTabs(draft.agents, offers: offers), agent: draft.agent ?? "", options: draft.shownOptions,
                empty: draftEmptyState(draft),
                chooseAgent: { name in
                    draft.agent = name
                    Task { await draft.loadOptions() }
                },
                choose: { option, value in draft.choose(option: option, value: value) }
            )
        }
    }

    /// Why the sheet lists no models for an open session: asleep, still asking, refused (with a way to ask again) or an agent that listed none.
    private func agentEmptyState(_ model: ConversationModel) -> EmptyStateView {
        if let agent = model.pendingAgent, model.pendingOfferLoading == false {
            if let refusal = model.pendingOfferRefusal {
                // a turn that started since takes no other pick, so there is nothing to try
                return refusedState(agent: agent, refusal: refusal, retry: model.canSwitchNow ? { model.chooseAgent(agent) } : nil)
            }
            return EmptyStateView(icon: .cpu, title: Copy.chatComposerNoModelsTitle(), line: Copy.chatComposerTakingOver(agent: agent), size: .medium)
        }
        if model.pendingAgent == nil, model.asleep {
            return EmptyStateView(icon: .sleep, title: Copy.chatComposerAsleepTitle(), line: Copy.chatComposerAsleep(), size: .medium)
        }
        if model.pendingAgent == nil, model.listsNothing {
            return EmptyStateView(icon: .cpu, title: Copy.chatComposerNoModelsTitle(), line: Copy.chatComposerNoneListed(agent: model.agent), size: .medium)
        }
        return EmptyStateView(loading: Copy.chatComposerLoadingTitle(), line: Copy.chatComposerReading(), size: .medium)
    }

    private func draftEmptyState(_ draft: NewSessionModel) -> EmptyStateView {
        if draft.loadingOptions { return EmptyStateView(loading: Copy.chatComposerLoadingTitle(), line: Copy.newSessionReadingOptions(), size: .medium) }
        if let agent = draft.agent, let refusal = draft.optionsRefusal {
            return refusedState(agent: agent, refusal: refusal, retry: { Task { await draft.loadOptions() } })
        }
        return EmptyStateView(icon: .cpu, title: Copy.chatComposerNoModelsTitle(), line: Copy.newSessionEmptyOptions(), size: .medium)
    }

    private func refusedState(agent: String, refusal: String, retry: (() -> Void)?) -> EmptyStateView {
        EmptyStateView(
            icon: .cloudWarning, title: Copy.chatComposerFailedTitle(agent: agent), line: refusal,
            action: retry.map { (Copy.pieceTryAgain(), $0) }, size: .medium, tint: .orange
        )
    }

    /// Cancel of a preparation: the host deletes the session and the first message goes back to a new session's draft, on this screen; a fork has none, and the screen goes back to the list.
    private func cancelPreparation(_ model: ConversationModel) {
        Task {
            let fork = model.preparingFork
            if let plan = await model.cancelPreparation() {
                list.leave(model.key)
                listed = false
                let back = shell.newChat(.plan(host: model.key.host, plan))
                chat = back
                if let back { route?.chat = back }
                // here too: the screen may be gone by now, and the message is nowhere else until this saves it
                await back?.prepare()
            } else if fork, model.preparationRefusal == nil {
                dismiss()
            }
        }
    }

    /// Fixture mode's `--fixture-detail <big|long|failed|cut|diff|live>`: opens that step's whole text, as a tap on its "See all" does, once the session is read (`FixtureConversation.work`'s `detail`).
    private func openFixtureStep(_ name: String, of model: ConversationModel) async {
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
    private func openFixtureBackground(of model: ConversationModel) async {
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
    private func playFixture(_ model: ConversationModel) async {
        guard servers.fixtureMode else { return }
        if let name = StepFixture.current?.detail { await openFixtureStep(name, of: model) }
        await openFixtureBackground(of: model)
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

/// The time the system gives an app that went to the background to end what it was doing.
@MainActor private final class BackgroundTime {
    private var task = UIBackgroundTaskIdentifier.invalid

    init() { task = UIApplication.shared.beginBackgroundTask { [weak self] in self?.end() } }

    func end() {
        guard task != .invalid else { return }
        UIApplication.shared.endBackgroundTask(task)
        task = .invalid
    }
}
