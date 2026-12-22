import CarrierCore
import CarrierUI
import SwiftUI

/// The box of an open session, in a view of its own: what is typed in it is `model.draft`, and a view that reads it is drawn again at every
/// key, which for the whole conversation (its feed folded, filtered and laid out) made typing slow.
struct ConversationBox: View {
    @Bindable var model: ConversationModel
    @Binding var boxFocused: Bool
    /// The times the global shortcut asked this box to dictate.
    var dictations: Int
    /// Opens the session that started this one, for a provider run (`model.parentId`).
    var backToParent: (String) -> Void = { _ in }
    @AppStorage(Preference.chatWhileWorking) private var whileWorking
    @AppStorage(Preference.appearanceMessageWidth) private var messageWidth
    @AppStorage(Preference.chatShowsContextUsage) private var showsContextUsage

    /// The ring of the session's account, on the usage its own host answered (the account is the one its host runs the agent on); a host the app no longer holds has none.
    private var contextMeter: AnyView? {
        guard let connection = HostConnections.shared.connection(for: model.key.host) else { return nil }
        return AnyView(ContextUsageButton(
            context: contextUse(model.rows), account: connection.offers?.account(of: model.agent) ?? model.agent, store: connection.usage,
            hostName: connection.isLocal ? nil : connection.name, busy: model.busy))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s8) {
            let approvals = pendingApprovals(model.rows)
            if let card = approvals.first {
                Group {
                    if card.questions.isEmpty {
                        ApprovalCardView(card: card, behind: approvals.count - 1, answer: { approval, choice in Task { await model.answer(approval, choice: choice) } }) { arg in
                            CodeBlockView(language: card.tool, code: arg)
                        }
                    } else {
                        QuestionCardView(card: card, behind: approvals.count - 1, draft: $model[answerDraft: card.approvalId]) { approval, choice, answers in Task { await model.answer(approval, choice: choice, answers: answers) } }
                            .id(card.approvalId)
                    }
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
            // whether it is a provider run is known from the first reply: until then neither the message box nor the note is drawn (the feed waits for it too)
            if model.loaded {
                if let parent = model.parentId {
                    // a provider run takes nothing from the person but the answer to what it asks, which is the card above; a refusal of that answer is said here
                    refusals
                    ReadOnlyNote(words: Copy.chatRunReadOnly(), backToChat: { backToParent(parent) }, backTitle: Copy.chatSubagentBackToChat())
                } else {
                    composer
                }
            }
        }
        .environment(\.alertSurface, .glass)
        .animation(.smooth(duration: 0.25), value: model.queued)
        .animation(.smooth(duration: 0.25), value: model.quote)
        // a reply puts the caret in the box, ready to write what goes with the quote
        .onChange(of: model.quote) { _, quote in if quote != nil { boxFocused = true } }
        .animation(.smooth(duration: 0.25), value: model.asleep)
        .animation(.smooth(duration: 0.25), value: pendingApprovals(model.rows).first?.approvalId)
        // the window asks the box for its smallest size with no width at all, and a notice that wraps would answer with a word a line:
        // taller than the window (a closed session's notice made it ask for 450 points more than it had)
        .frame(minWidth: 320)
        .padding(.horizontal, Tokens.Space.s40).padding(.vertical, Tokens.Space.s12)
        .frame(maxWidth: messageWidth.points).frame(maxWidth: .infinity)
        .promptPane()
        // the box takes focus once it is known to be one the person types in
        .onChange(of: model.loaded, initial: true) { _, loaded in if loaded { boxFocused = model.takesMessages } }
    }

    /// What is under the approval card for a session the person talks to: the notices, the queued message and the message box.
    @ViewBuilder private var composer: some View {
        if model.folderGone { FolderGoneNotice().transition(.opacity) }
        else if model.asleep { ClosedSessionNotice(chosen: model.wakeOptions.isEmpty == false).transition(.opacity) }
        if let queued = model.queued {
            QueuedMessageCard(
                text: queued, interrupts: whileWorking == .interrupt,
                edit: { model.editQueued() }, sendNow: { Task { await model.sendQueuedNow() } }, cancel: { model.cancelQueued() }
            )
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
        MessageBox(
            text: $model.draft, attachments: $model.files, placeholder: model.quote == nil ? Copy.chatComposerPlaceholder() : Copy.chatReplyPlaceholder(), minLines: 2,
            canSend: model.draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false, busy: model.busy,
            focus: $boxFocused, commands: model.shownCommands, picked: $model.picked, quote: $model.quote, chips: model.lineChips, sessionId: model.sessionId, folder: model.baseFolder, dictationOwner: "session:\(model.key.stored)", dictateRequest: dictations,
            history: { model.sentMessages }, loadOlderHistory: { await model.loadOlderMessages() }, hasOlderHistory: { model.hasOlder },
            // a file goes up to the session's host, whichever it is; a folder is only a path of this Mac
            uploads: model.uploads, host: model.key.host,
            folderRefusal: folderAttachRefusal(host: model.key.host, hostName: HostConnections.shared.connection(for: model.key.host)?.name ?? model.key.host),
            meter: showsContextUsage ? contextMeter : nil,
            send: { Task { await model.submit(whileWorking: whileWorking) } }, stop: { Task { await model.stop() } }
        ) {
            ComposerMenuButton(
                host: model.key.host,
                // the agents the host can switch the session to; with none listed (an older host) the panel shows the session's own
                providers: model.switchTargets.isEmpty
                    ? (model.agent.isEmpty ? [] : [ProviderTab(name: model.agent, icon: ProviderIdentityStore.shared.harness(of: model.agent, host: model.key.host))])
                    : model.switchTargets.map { ProviderTab(name: $0.name, icon: $0.harness, available: $0.available, note: $0.note()) },
                agent: model.pendingAgent ?? model.agent, locked: model.canSwitchNow == false,
                options: model.shownOptions,
                // a closed session lists what it offered when it last ran, and what is chosen waits for the message that wakes it; one the app
                // never saw running lists nothing, and the panel says so
                emptyNote: model.pendingAgent.map { Copy.chatComposerTakingOver(agent: $0) } ?? (model.asleep ? Copy.chatComposerAsleep() : Copy.chatComposerReading()),
                busy: model.busy, chooseAgent: { name in model.chooseAgent(name) }, choose: { option, value in Task { await model.setOption(option, value) } }
            )
        }
        if let refusal = model.optionRefusal { ProblemNotice(text: refusal) }
        refusals
    }

    /// What the host refused of the last thing asked: the failed message with its Try again, or the refusal in words (a failed answer to an approval too).
    @ViewBuilder private var refusals: some View {
        if let refusal = model.refusal {
            if model.refusedText == nil {
                ProblemNotice(text: refusal.shown())
            } else {
                FailureBannerView(banner: refusalBanner(agent: ProviderIdentityStore.shared.shortName(of: model.agent, host: model.key.host), reason: refusal), agent: model.agent, host: model.key.host, copyDetails: false, retry: { Task { await model.retry() } })
            }
        }
    }
}
