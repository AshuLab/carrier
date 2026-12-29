import CarrierCore
import CarrierUI
import SwiftUI
import UniformTypeIdentifiers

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
                ChatComposer(model: model, draft: model == nil ? chat?.draft : nil, sendDraft: { Task { await chat?.send() } }, offers: offers, offline: connection?.downSince != nil, choosingAgent: $choosingAgent, autofocus: autofocus, tall: chat != nil)
            }
        }
        .smoothly(value: deleted)
        // a new session that could not start, or could not move, is said too to someone who does not see the notice come in
        .onChange(of: chat?.draft?.refusal) { _, refusal in
            if let refusal, refusal.isConnection == false { AccessibilityNotification.Announcement("\(refusal.newSessionTitle). \(refusal.shown())").post() }
        }
    }

    /// What is said over the box: a session's; a draft's notices, its refusal among them, are in the empty chat.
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
    let offline: Bool
    @Binding var choosingAgent: Bool
    let autofocus: Bool
    let tall: Bool
    @AppStorage(Preference.chatWhileWorking) private var whileWorking
    @State private var selection: TextSelection?
    @State private var tab = 0
    @State private var focused = false
    /// A file is over the box.
    @State private var dropping = false
    @State private var closedWord: SuggestionWord?
    /// The send that waits while a host the message names is tried: the box is held meanwhile.
    @State private var clearing: Task<Void, Never>?
    @Environment(HostPermissions.self) private var hostPermissions
    @Environment(\.scenePhase) private var phase
    @Environment(\.verticalSizeClass) private var verticalSize

    private var host: String? { model?.key.host ?? draft?.hostId }
    private var commands: [ChatCommand] { model?.shownCommands ?? draft?.agentCommands ?? [] }
    private var picked: [MessageReference] { model?.picked ?? draft?.pickedReferences ?? [] }
    private var word: SuggestionWord? {
        suggestionWord(in: text.wrappedValue, cursor: cursor, commands: commands, picked: picked)
    }
    private var cursor: Int {
        let words = text.wrappedValue
        if case .selection(let range) = selection?.indices, range.upperBound <= words.endIndex { return range.upperBound.utf16Offset(in: words) }
        return words.utf16.count
    }

    private var text: Binding<String> {
        if let model { return Binding(get: { model.draft }, set: { model.draft = $0 }) }
        return Binding(get: { draft?.text ?? "" }, set: { draft?.text = $0 })
    }
    private var files: [AttachedFile] { model?.files ?? draft?.files ?? [] }
    private var uploads: AttachmentUploads? { model?.uploads ?? draft?.uploads }
    private var canSend: Bool { model.map { $0.loaded && $0.canSendDraft } ?? draft?.canSendBox ?? false }
    private var boxMessage: BoxMessage { model?.boxMessage ?? draft?.boxMessage ?? BoxMessage(text: "", references: [], ready: false) }
    private var namedHosts: [MessageReference] { sentReferences(in: text.wrappedValue, picked: picked).filter { $0.kind == .host } }

    var body: some View {
        VStack(spacing: verticalSize == .compact ? Tokens.Space.s4 : Tokens.Space.s8) {
            if focused, let word, word != closedWord, let host { suggestionList(word, host: host) }
            box.layoutPriority(1)
        }
        .onChange(of: word == nil) { tab = 0 }
        .onChange(of: verticalSize) { tab = 0 }
        .onChange(of: word) { if let word, word != closedWord { closedWord = nil } }
        // a message that waits on a host goes only from the box it was sent from, with the app in front: nothing is sent later by surprise
        .onChange(of: [host, model?.sessionId]) { letGo() }
        .onChange(of: canSend && offline == false) { _, can in if can == false { letGo() } }
        .onChange(of: phase) { _, now in if now == .background { letGo() } }
        .onDisappear { letGo() }
    }

    /// The send button. A message that names a host may first ask the person (`HostPermissions`).
    private func fire() {
        guard clearing == nil else { return }
        guard namedHosts.isEmpty == false, let host else { return goOut() }
        clearing = Task {
            let goes = await hostPermissions.clear(on: host, box: { boxMessage }, dropHosts: dropHosts)
            // a cancelled one was let go of already, and `clearing` may be a newer send's
            if Task.isCancelled == false { clearing = nil }
            if goes { goOut() }
        }
    }

    private func letGo() {
        clearing?.cancel()
        clearing = nil
    }

    private func dropHosts() {
        if let model { model.picked.removeAll { $0.kind == .host } } else { draft?.pickedReferences.removeAll { $0.kind == .host } }
    }

    private func goOut() {
        let sent = text.wrappedValue.trimmingCharacters(in: .whitespacesAndNewlines)
        closedWord = commandToken(in: sent, cursor: sent.utf16.count).map(SuggestionWord.command)
        if let model { Task { await model.submitDraft(whileWorking: whileWorking) } } else { sendDraft() }
    }

    private func suggestionList(_ word: SuggestionWord, host: String) -> some View {
        let catalog = ReferenceCatalog.of(host)
        let offersHosts = catalog.hosts(matching: "").isEmpty == false
        let found = suggestions(for: word, tab: tab, commands: commands, catalog: catalog, sessionId: model?.sessionId, folder: model?.baseFolder ?? draft?.folder, hosts: offersHosts)
        let byId = Dictionary(found.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return SuggestionList(
            tabs: word.tabTitles(hosts: offersHosts), tab: tab, rows: found.map(\.row), marked: 0, query: word.query,
            empty: word.emptyText(hosts: offersHosts),
            selectTab: { tab = $0 }, take: { id in if let suggestion = byId[id] { take(suggestion, over: word) } }
        ) { id in
            if let suggestion = byId[id] { SuggestionMark(suggestion, host: host) }
        }
        .padding(.horizontal, Tokens.Space.s12)
    }

    private func take(_ suggestion: Suggestion, over word: SuggestionWord) {
        RecentSuggestions.standard.remember(suggestion.id)
        var tags = picked
        guard let taken = taking(suggestion, over: word, in: text.wrappedValue, picked: &tags) else { return }
        if let model { model.picked = tags } else { draft?.pickedReferences = tags }
        text.wrappedValue = taken.text
        selection = TextSelection(insertionPoint: String.Index(utf16Offset: taken.cursor, in: taken.text))
    }

    private var tray: ComposerTray? {
        let hosts = namedHosts
        guard let host, files.isEmpty == false || hosts.isEmpty == false else { return nil }
        // the files of a first message on its way are what goes: none is added or taken out meanwhile (what is typed goes to the session's box)
        let attached = files.isEmpty ? nil : AttachmentTray(files: files, remove: { if draft?.sending != true { discard($0) } }, retry: { uploads?.retry($0) })
        return ComposerTray(hosts: hosts, host: host, files: attached)
    }

    private var box: some View {
        PhoneMessageBox(
            text: text, selection: $selection, placeholder: dropping ? Copy.chatDropToAttach() : Copy.phoneMessagePlaceholder(), canSend: canSend && offline == false, turn: model?.sendTurn(whileWorking: whileWorking) ?? SendTurn(),
            sending: draft?.sending == true || clearing != nil, sendHelp: clearing == nil ? "" : Copy.chatHostTrying(), offline: offline, autofocus: autofocus, tall: tall,
            tray: tray,
            onFocus: { focused = $0 },
            send: fire, stop: { Task { await model?.stop() } },
            plus: {
                if let uploads {
                    AttachButton(attach: { data in Task { await uploads.attachPhoto(data) } }, attachFile: { uploads.attach([$0]) }, attachChosen: { await uploads.attachChosen($0) })
                        .disabled(draft?.sending == true || clearing != nil)
                }
            },
            agent: { twoRows in AgentChip(model: model, draft: draft, offers: offers, twoRows: twoRows) { choosingAgent = true }.disabled(offline || clearing != nil) } // a sheet would cover the question
        )
        .smoothly(value: files.map(\.id))
        .pasteDestination(for: BroughtFile.self) { take($0) }
        .dropDestination(for: BroughtFile.self) { files, _ in take(files) } isTargeted: { dropping = $0 }
        .onKeyPress(.upArrow) { model?.takeBackQueued() == true ? .handled : .ignored }
    }

    /// Attaches what was pasted in the box or dropped on it, as the `+` does.
    @discardableResult private func take(_ brought: [BroughtFile]) -> Bool {
        guard let uploads, offline == false, draft?.sending != true, brought.isEmpty == false else { return false }
        for one in brought {
            switch one {
            case .picture(let data): Task { await uploads.attachPhoto(data) }
            case .file(let copy): uploads.attach([copy])
            }
        }
        return true
    }

    /// Takes the picture out of the box, and its file (made for it in a folder of its own) with it.
    private func discard(_ file: AttachedFile) {
        uploads?.remove(file)
        // shortcut: the folder of a picture that was sent stays in the temporary folder until the system clears it
        if let source = file.source, source.hasPrefix(FileManager.default.temporaryDirectory.path) { try? FileManager.default.removeItem(atPath: (source as NSString).deletingLastPathComponent) }
    }
}

/// What goes over the field: the tags of the hosts the message names, and its files.
private struct ComposerTray: View {
    let hosts: [MessageReference]
    let host: String
    let files: AttachmentTray?

    var body: some View {
        VStack(spacing: Tokens.Space.s6) {
            if hosts.isEmpty == false {
                HostTags(hosts: hosts, catalog: .of(host)).padding(.horizontal, Tokens.Space.s10).padding(.top, Tokens.Space.s6)
            }
            files
        }
    }
}

/// A file pasted or dropped: a picture, which is scaled, or a video, a PDF or a zip, copied as it is. Words are none of these, so they go to the field.
private enum BroughtFile: Transferable {
    case picture(Data), file(URL)

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(importedContentType: .image) { .picture($0) }
        FileRepresentation(importedContentType: .movie) { .file(try copyToTemporaryFolder($0.file)) }
        FileRepresentation(importedContentType: .pdf) { .file(try copyToTemporaryFolder($0.file)) }
        FileRepresentation(importedContentType: .archive) { .file(try copyToTemporaryFolder($0.file)) }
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
