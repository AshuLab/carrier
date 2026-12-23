import CarrierCore
import CarrierUI
import SwiftUI

/// What stands under the conversation: the runs that wait for the person, the notice of an archived session or of a provider run, and the message box with the agent chip. What floats over the end of the feed is `ChatDock`'s. Nothing here reads what is
/// typed but the box. A new session's screen has it before there is a session (`model` nil): the same box writes the draft, so sending leaves the box where it is.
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
    /// Another device deleted the session.
    private var deleted: Bool { model?.deleted(in: list, awaited: awaited) ?? false }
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
        .smoothly(value: deleted)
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
                if model.takesMessages {
                    WaitingRuns(parent: model.key, connection: connection)
                    if model.archived { archivedNotice(model) }
                } else {
                    RunReadOnlyNote(back: backToList)
                }
            }
        } else if let refusal = chat?.draft?.refusal {
            AlertView(.error, title: title(of: refusal), line: refusal.shown()).padding(.horizontal, Tokens.Space.s12)
        }
    }

    private func archivedNotice(_ model: ConversationModel) -> some View {
        AlertView(icon: .archive, title: archivedSessionNotice().title, line: archivedSessionNotice().detail, action: (Copy.sessionResume(), { resume(model) }))
            .detailLines(2)
            .padding(.horizontal, Tokens.Space.s12)
    }

    private func resume(_ model: ConversationModel) {
        if let row = list.row(for: model.key) { list.restore(row) }
    }
}

/// The message box with its attach and agent buttons, writing to the session's conversation or, before there is one, to the new session's draft.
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
        PhoneMessageBox(
            text: text, placeholder: Copy.phoneMessagePlaceholder(), canSend: canSend, turn: model?.sendTurn(whileWorking: whileWorking) ?? SendTurn(),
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
        .smoothly(value: files.map(\.id))
        .onKeyPress(.upArrow) { model?.takeBackQueued() == true ? .handled : .ignored }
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
        Button(action: open) {
            ComposerChip(words, prominent: true, collapsed: twoRows == false) {
                if let icon = tab?.icon { ProviderMark(name: icon, size: twoRows ? 14 : 17) } else { Text("…") }
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Copy.phoneAgentButton(agent: ([tab?.title].compactMap { $0 } + words).joined(separator: ", ")))
    }
}
