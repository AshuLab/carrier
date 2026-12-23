import CarrierCore
import CarrierUI
import SwiftUI

/// What stands under the conversation: the approval the session waits for, the notices of how the session stands, the message held while a turn is open, and the message box with the agent chip. Nothing above it reads what is typed: the box is the only view the draft draws again.
/// A new session's screen has it before there is a session (`model` nil): the same box writes the draft, so sending leaves the box where it is.
struct ChatFooter: View {
    /// The session's conversation; nil while the screen is a new session's draft.
    let model: ConversationModel?
    /// Set on a screen that started as a new session.
    var chat: NewChat?
    /// The session was just made and the list does not hold it yet: not holding it is not a deletion.
    var awaited = false
    let list: SessionsList
    /// The server of the session: its accounts name the agents and mark them, and its list says which runs the session started wait for the person.
    let connection: HostConnection?
    @Binding var choosingAgent: Bool
    /// The box takes the keyboard.
    var autofocus = false
    let backToList: () -> Void

    private var offers: HostOffers? { connection?.offers }
    /// Another device deleted the session (a provider run is not judged by the list: `ConversationModel.deleted`).
    private var deleted: Bool { model.map { $0.gone || (awaited == false && $0.deleted(in: list)) } ?? false }
    /// The box is there for a draft and for a session that takes messages: one view for both.
    private var boxed: Bool {
        guard let model else { return chat?.draft != nil }
        return deleted == false && (model.loaded || chat != nil) && model.takesMessages && model.archived == false
    }

    var body: some View {
        VStack(spacing: Tokens.Space.s8) {
            above
            if boxed {
                ChatComposer(model: model, draft: model == nil ? chat?.draft : nil, sendDraft: { Task { await chat?.send() } }, offers: offers, choosingAgent: $choosingAgent, autofocus: autofocus, tall: chat != nil)
            }
        }
        .smoothly(value: model?.queued)
        .smoothly(value: deleted)
        .smoothly(value: model.flatMap { pendingApprovals($0.rows).first?.approvalId })
        // a new session that could not start, or could not move, is said too to someone who does not see the notice come in
        .onChange(of: chat?.draft?.refusal) { _, refusal in
            if let refusal { AccessibilityNotification.Announcement("\(title(of: refusal)). \(refusal.shown())").post() }
        }
    }

    private func title(of refusal: Refusal) -> String { refusal.has("app.draft.filesHeld") ? Copy.phoneNewSessionNotMoved() : Copy.phoneNewSessionFailed() }

    /// What is said over the box.
    @ViewBuilder private var above: some View {
        if let model {
            if deleted {
                AlertView(.neutral, icon: .trash, title: Copy.phoneChatDeletedTitle(), line: Copy.phoneChatDeletedLine(), action: (Copy.phoneChatBack(), backToList))
                    .padding(.horizontal, Tokens.Space.s12).padding(.bottom, Tokens.Space.s6)
            } else if model.loaded || chat != nil {
                ChatApproval(model: model)
                if model.takesMessages {
                    WaitingRuns(parent: model.key, connection: connection)
                    notices(model)
                    if let held = model.queued { QueuedMessageView(text: held, edit: { model.editQueued() }, remove: { model.cancelQueued() }).moving(.move(edge: .bottom).combined(with: .opacity)) }
                } else {
                    // a run takes nothing from the person but the answer to what it asks, which is the card above; what the host refused of that answer is said under it
                    refusalNotice(model).padding(.horizontal, Tokens.Space.s12)
                    RunReadOnlyNote(back: backToList)
                }
            }
        } else if let refusal = chat?.draft?.refusal {
            AlertView(.error, title: title(of: refusal), line: refusal.shown()).padding(.horizontal, Tokens.Space.s12)
        }
    }

    /// How the session stands, as the Mac says it above its box, and what the host refused of the last thing asked.
    @ViewBuilder private func notices(_ model: ConversationModel) -> some View {
        VStack(spacing: Tokens.Space.s8) {
            if model.archived {
                AlertView(icon: .archive, title: archivedSessionNotice().title, line: archivedSessionNotice().detail, action: (Copy.sessionResume(), { resume(model) })).detailLines(2)
            } else if model.folderGone {
                AlertView(icon: .trash, title: folderGoneNotice().title, line: folderGoneNotice().detail)
            } else if model.asleep {
                AlertView(icon: .sleep, title: closedSessionNotice().title, line: model.wakeOptions.isEmpty ? closedSessionNotice().detail : closedSessionNotice().chosen)
            }
            if let failure = model.failure { AlertView(.warning, title: Copy.chatProblemReadFailed(), line: failure) }
            if let refusal = model.optionRefusal { AlertView(.warning, title: Copy.chatProblemFailed(), line: refusal) }
            refusalNotice(model)
        }
        .padding(.horizontal, Tokens.Space.s12)
    }

    /// What the host refused of the last thing asked: a failed message with Try again, or the words of a refusal (a failed answer to an approval too).
    @ViewBuilder private func refusalNotice(_ model: ConversationModel) -> some View {
        if let refusal = model.refusal {
            let banner = refusalBanner(agent: offers?.shortName(of: model.agent) ?? model.agent, reason: refusal)
            AlertView(banner.warns ? .warning : .error, title: banner.title, line: banner.detail, action: model.refusedText == nil ? nil : (Copy.pieceTryAgain(), { Task { await model.retry() } })).hint(banner.hint)
        }
    }

    private func resume(_ model: ConversationModel) {
        if let row = list.row(for: model.key) { list.restore(row) }
    }
}

/// The message box with its attach and agent buttons, writing to the session's conversation or, before there is one, to the new session's draft. A message written while a turn is open is held (`ConversationModel.submit`), and the send button is Stop
/// while the turn is open and the box is empty.
private struct ChatComposer: View {
    let model: ConversationModel?
    let draft: NewSessionModel?
    let sendDraft: () -> Void
    let offers: HostOffers?
    @Binding var choosingAgent: Bool
    let autofocus: Bool
    let tall: Bool
    @AppStorage(Preference.chatWhileWorking) private var whileWorking

    private var text: Binding<String> {
        if let model { return Binding(get: { model.draft }, set: { model.draft = $0 }) }
        return Binding(get: { draft?.text ?? "" }, set: { draft?.text = $0 })
    }
    private var files: [AttachedFile] { model?.files ?? draft?.files ?? [] }
    private var uploads: AttachmentUploads? { model?.uploads ?? draft?.uploads }
    private var canSend: Bool { model.map { $0.loaded && $0.canSendDraft } ?? draft?.canSendBox ?? false }

    var body: some View {
        ChatMessageBox(
            text: text, placeholder: Copy.phoneMessagePlaceholder(), canSend: canSend, running: model.map { $0.busy && $0.preparation != .failed } ?? false,
            sending: draft?.sending ?? false, autofocus: autofocus, tall: tall,
            // the files of a first message on its way are what goes: none is added or taken out meanwhile (what is typed goes to the session's box)
            tray: files.isEmpty ? nil : AttachmentTray(files: files, remove: { if draft?.sending != true { discard($0) } }, retry: { uploads?.retry($0) }),
            send: { if let model { Task { await model.submitDraft(whileWorking: whileWorking) } } else { sendDraft() } }, stop: { Task { await model?.stop() } },
            plus: {
                if let uploads {
                    AttachButton(attach: { data in Task { await uploads.attachPhoto(data) } }, attachFile: { uploads.attach([$0]) }, attachChosen: { await uploads.attachChosen($0) })
                        .disabled(draft?.sending == true)
                }
            },
            agent: { twoRows in AgentChip(model: model, draft: draft, offers: offers, twoRows: twoRows) { choosingAgent = true } }
        )
    }

    /// Takes the picture out of the box, and its file (made for it in a folder of its own) with it.
    private func discard(_ file: AttachedFile) {
        uploads?.remove(file)
        // shortcut: the folder of a picture that was sent stays in the temporary folder until the system clears it
        if let source = file.source, source.hasPrefix(FileManager.default.temporaryDirectory.path) { try? FileManager.default.removeItem(atPath: (source as NSString).deletingLastPathComponent) }
    }
}

/// The agent button: the model, the reasoning and the access the next message goes out with. Its own view, so the words are worked out when the options change and not at each key.
private struct AgentChip: View {
    let model: ConversationModel?
    let draft: NewSessionModel?
    let offers: HostOffers?
    let twoRows: Bool
    let open: () -> Void

    var body: some View {
        let tab = if let model {
            model.agentTabs(offers: offers).first { $0.name == (model.pendingAgent ?? model.agent) }
        } else {
            agentTabs(draft?.agents ?? [], offers: offers).first { $0.name == draft?.agent }
        }
        let words = model?.agentChip() ?? draft?.agentChip ?? []
        AgentButton(icon: tab?.icon, words: words, label: Copy.phoneAgentButton(agent: ([tab?.title].compactMap { $0 } + words).joined(separator: ", ")), twoRows: twoRows, action: open)
    }
}

/// The message held while a turn is open: what it says, that it goes out when the turn ends, and the ways to change it (take it back into the box to edit it, or remove it).
struct QueuedMessageView: View {
    let text: String
    let edit: () -> Void
    let remove: () -> Void

    var body: some View {
        HStack(spacing: Tokens.Space.s10) {
            Glyph(.clock, size: 15).foregroundStyle(Color.accentColor).accessibilityHidden(true)
            Button(action: edit) {
                VStack(alignment: .leading, spacing: Tokens.Space.s1) {
                    Text(Copy.phoneChatQueued()).scaledFont(12).foregroundStyle(.secondary)
                    Text(messagePreview(text)).scaledFont(15).lineLimit(2).multilineTextAlignment(.leading)
                }
                .frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
            }
            .buttonStyle(.plain).accessibilityHint(Copy.phoneChatQueuedEdit())
            Button(action: edit) { Glyph(.pencil, size: 15).foregroundStyle(.secondary).frame(width: 44, height: 44).contentShape(Rectangle()) }
                .buttonStyle(.plain).accessibilityLabel(Copy.phoneChatQueuedEdit())
            Button(action: remove) { Glyph(.close, size: 14).foregroundStyle(.secondary).frame(width: 44, height: 44).contentShape(Rectangle()) }
                .buttonStyle(.plain).accessibilityLabel(Copy.phoneChatQueuedRemove())
        }
        .padding(.leading, Tokens.Space.s14).padding(.trailing, Tokens.Space.s4).padding(.vertical, Tokens.Space.s4)
        .background(RoundedRectangle(cornerRadius: Tokens.Radius.card, style: .continuous).fill(Color.themeRaised))
        .padding(.horizontal, Tokens.Space.s12)
        .accessibilityElement(children: .contain)
    }
}
