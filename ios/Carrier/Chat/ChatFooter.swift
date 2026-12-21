import CarrierCore
import CarrierUI
import SwiftUI

/// What stands under the conversation: the approval the session waits for, the notices of how the session stands, the message held while a turn is open, and the message box with the agent chip. Nothing above it reads what is typed: the box is the only view the draft draws again.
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
                    notices
                    if let held = model.queued { QueuedMessageView(text: held, edit: { model.editQueued() }, remove: { model.cancelQueued() }).moving(.move(edge: .bottom).combined(with: .opacity)) }
                    if model.archived == false { ChatComposer(model: model, offers: offers, choosingAgent: $choosingAgent, autofocus: autofocus) }
                } else {
                    // a run takes nothing from the person but the answer to what it asks, which is the card above; what the host refused of that answer is said under it
                    refusalNotice.padding(.horizontal, Tokens.Space.s12)
                    RunReadOnlyNote(back: backToList)
                }
            }
        }
        .smoothly(value: model.queued)
        .smoothly(value: deleted)
        .smoothly(value: pendingApprovals(model.rows).first?.approvalId)
    }

    /// How the session stands, as the Mac says it above its box, and what the host refused of the last thing asked.
    @ViewBuilder private var notices: some View {
        VStack(spacing: Tokens.Space.s8) {
            if model.archived {
                AlertView(icon: .archive, title: archivedSessionNotice().title, line: archivedSessionNotice().detail, action: (Copy.sessionResume(), resume)).detailLines(2)
            } else if model.folderGone {
                AlertView(icon: .trash, title: folderGoneNotice().title, line: folderGoneNotice().detail)
            } else if model.asleep {
                AlertView(icon: .sleep, title: closedSessionNotice().title, line: model.wakeOptions.isEmpty ? closedSessionNotice().detail : closedSessionNotice().chosen)
            }
            if let failure = model.failure { AlertView(.warning, title: Copy.chatProblemReadFailed(), line: failure) }
            if let refusal = model.optionRefusal { AlertView(.warning, title: Copy.chatProblemFailed(), line: refusal) }
            refusalNotice
        }
        .padding(.horizontal, Tokens.Space.s12)
    }

    /// What the host refused of the last thing asked: a failed message with Try again, or the words of a refusal (a failed answer to an approval too).
    @ViewBuilder private var refusalNotice: some View {
        if let refusal = model.refusal {
            let banner = refusalBanner(agent: offers?.shortName(of: model.agent) ?? model.agent, reason: refusal)
            AlertView(banner.warns ? .warning : .error, title: banner.title, line: banner.detail, action: model.refusedText == nil ? nil : (Copy.pieceTryAgain(), { Task { await model.retry() } })).hint(banner.hint)
        }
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
        .background(RoundedRectangle(cornerRadius: Tokens.Radius.card, style: .continuous).fill(Color(.secondarySystemBackground)))
        .padding(.horizontal, Tokens.Space.s12)
        .accessibilityElement(children: .contain)
    }
}
