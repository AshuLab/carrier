import CarrierCore
import CarrierUI
import SwiftUI

struct ChatFooter: View {
    @Bindable var model: ConversationModel
    let list: SessionsList
    /// The server of the session: its accounts name the agents and mark them, and its list says which runs the session started wait for the person.
    let connection: HostConnection?
    @Binding var choosingAgent: Bool
    /// Fixture mode's `--fixture-focus`: the box takes the keyboard.
    var autofocus = false
    let backToList: () -> Void

    private var offers: HostOffers? { connection?.offers }
    /// Another device deleted the session (a provider run is not judged by the list: `ConversationModel.deleted`).
    private var deleted: Bool { model.deleted(in: list) }

    var body: some View {
        VStack(spacing: Tokens.Space.s8) {
            if deleted {
                AlertView(.neutral, icon: .trash, title: Copy.phoneChatDeletedTitle(), line: Copy.phoneChatDeletedLine(), action: (Copy.phoneChatBack(), backToList))
                    .padding(.horizontal, Tokens.Space.s12).padding(.bottom, Tokens.Space.s6)
            } else if model.loaded {
                ChatApproval(model: model)
                if model.takesMessages {
                    WaitingRuns(parent: model.key, connection: connection)
                    if model.archived { archivedNotice } else { ChatComposer(model: model, offers: offers, choosingAgent: $choosingAgent, autofocus: autofocus) }
                } else {
                    RunReadOnlyNote(back: backToList)
                }
            }
        }
        .smoothly(value: deleted)
        .smoothly(value: pendingApprovals(model.rows).first?.approvalId)
    }

    private var archivedNotice: some View {
        AlertView(icon: .archive, title: archivedSessionNotice().title, line: archivedSessionNotice().detail, action: (Copy.sessionResume(), resume))
            .detailLines(2)
            .padding(.horizontal, Tokens.Space.s12)
    }

    private func resume() {
        if let row = list.row(for: model.key) { list.restore(row) }
    }
}

/// The message box of an open session with its agent button. A message written while a turn is open is held (`ConversationModel.submit`), and the send button is Stop while the turn is open and the box is empty.
private struct ChatComposer: View {
    @Bindable var model: ConversationModel
    let offers: HostOffers?
    @Binding var choosingAgent: Bool
    let autofocus: Bool
    @AppStorage(Preference.chatWhileWorking) private var whileWorking

    var body: some View {
        ChatMessageBox(
            text: $model.draft, placeholder: Copy.phoneMessagePlaceholder(), canSend: model.canSendDraft, running: model.busy && model.preparation != .failed, autofocus: autofocus,
            tray: model.files.isEmpty ? nil : AttachmentTray(files: model.files, remove: { discard($0) }, retry: { model.uploads.retry($0) }),
            send: { Task { await model.submitDraft(whileWorking: whileWorking) } }, stop: { Task { await model.stop() } },
            plus: { AttachButton(attach: { data in Task { await model.uploads.attachPhoto(data) } }, attachFile: { model.uploads.attach([$0]) }, attachChosen: { await model.uploads.attachChosen($0) }) },
            agent: { twoRows in AgentChip(model: model, offers: offers, twoRows: twoRows) { choosingAgent = true } }
        )
        .onKeyPress(.upArrow) { model.takeBackQueued() ? .handled : .ignored }
    }

    /// Takes the picture out of the box, and its file (made for it in a folder of its own) with it.
    private func discard(_ file: AttachedFile) {
        model.uploads.remove(file)
        // shortcut: the folder of a picture that was sent stays in the temporary folder until the system clears it
        if let source = file.source, source.hasPrefix(FileManager.default.temporaryDirectory.path) { try? FileManager.default.removeItem(atPath: (source as NSString).deletingLastPathComponent) }
    }
}

/// The agent button: the model, the reasoning and the access the next message goes out with. Its own view, so the words are worked out when the options change and not at each key.
private struct AgentChip: View {
    let model: ConversationModel
    let offers: HostOffers?
    let twoRows: Bool
    let open: () -> Void

    var body: some View {
        let tab = model.agentTabs(offers: offers).first { $0.name == (model.pendingAgent ?? model.agent) }
        let words = model.agentChip()
        Button(action: open) {
            ComposerChip(words, prominent: true, collapsed: twoRows == false) {
                if let icon = tab?.icon { ProviderMark(name: icon, size: twoRows ? 14 : 17) } else { Text("…") }
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Copy.phoneAgentButton(agent: ([tab?.title].compactMap { $0 } + words).joined(separator: ", ")))
    }
}
