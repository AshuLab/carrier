import CarrierCore
import CarrierUI
import SwiftUI
import UniformTypeIdentifiers

struct MessageBox<Selects: View>: View {
    @Environment(\.textScale) private var textScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.promptDraftOrigin) var draftOrigin
    @Environment(HostPermissions.self) private var hostPermissions: HostPermissions?
    @Binding var text: String
    /// The files dropped on the box, which go with the next message as paths under it: the session's, so they are still there when the person comes back to it.
    /// The long texts pasted into it are in `text`, cards in the place they were pasted.
    @Binding var attachments: [AttachedFile]
    var placeholder: String
    var minLines = 3
    var dimmed = false
    var canSend: Bool
    var sendHelp = Copy.chatSend()
    var turn = SendTurn()
    /// Set to true to put the caret in the text.
    var focus: Binding<Bool>
    /// What the person can invoke by typing a slash and its name (skills and the provider's own commands); empty when there is none to list.
    var commands: [ChatCommand] = []
    /// What was picked from the `@` list; nil for a box that takes none.
    var picked: Binding<[MessageReference]>?
    /// What the message replies to: one line inside the box with a way to let go of it; nil for a box that takes none.
    var quote: Binding<String?>?
    /// What a file explorer attached to the text (`src/a.ts:36-38`): where the text names one it is drawn as a pill, and it is sent as the words it is.
    var chips: [String] = []
    /// The session being written, which the `@` list leaves out, and its repository's folder, whose sessions it lists first.
    var sessionId: String?
    var folder: String?
    /// The sessions and agents of the box's host: what its `@` list offers.
    var catalog: ReferenceCatalog { .of(host) }
    /// Which box this is to the dictation, so only the one that dictates draws its state: the new-session view or an open session.
    var dictationOwner = "message-box"
    var dictation = DictationController.shared
    /// Counts the times the global shortcut asked this box to dictate: each change focuses the box and starts the dictation or stops the one that listens.
    var dictateRequest = 0
    var editQueued: () -> Bool = { false }
    var queued = false
    var approval: ApprovalShown?
    var takeBackQueued: () -> Void = {}
    var minimizeApproval: () -> Void = {}
    var stopTurn: () -> Void = {}
    /// The messages the person sent in this session, oldest first, read when Up starts a walk back through them; none when there is nothing to walk (the draft).
    var history: () -> [String] = { [] }
    /// Reads older messages when the walk is at the oldest held; false when nothing was read: the session has none older, or its host did not answer.
    var loadOlderHistory: () async -> Bool = { false }
    /// Whether the session has older events than the ones held, which Up reads.
    var hasOlderHistory: () -> Bool = { false }
    /// Sends the files dropped on the box to the host of the session, and takes the host's copy away when a chip is taken out.
    var uploads: AttachmentUploads
    /// The host the box's session is on, which decides how the files of a message already sent are shown (`sentFile`).
    var host: String
    /// Why a folder cannot be attached here, in words: the session is on another host, which cannot read a path on this Mac. Nil when folders can be attached. A file is never refused for its host.
    var folderRefusal: String?
    @Binding var attachNotice: String?
    var noticesInDock = false
    var floating: (CGRect) -> Void = { _ in }
    /// What goes beside the microphone: the ring of the context and the limits in an open session; nothing in the draft, which has neither yet.
    var meter: AnyView?
    /// The owner sends the text and the files apart and clears them itself once they are taken (an epic's answer): a send leaves the box as it is.
    var sendsContentApart = false
    var send: () -> Void
    var stop: () -> Void = {}
    @ViewBuilder var selects: () -> Selects
    @State private var sent = 0
    /// The send that waits while a host the message names is tried: the box is held meanwhile.
    @State private var clearing: Task<Void, Never>?
    @State var highlighted = 0
    @State var tab = 0
    @State var closedWord: SuggestionWord?
    /// The agent tag whose panel is open, and where the tag is in the text.
    @State private var tuning: (token: String, at: CGRect)?
    /// Where the caret is in the text.
    @State var cursor = 0
    /// The attachment being looked at in the preview.
    @State private var previewing: AttachedFile?
    /// Whether files are being dragged over the box.
    @State private var dropping = false
    /// Where the text a dictation is still hearing is; it is drawn in a colour with a touch of the accent.
    @State private var tentative: Range<Int>?
    /// The text the dictation last wrote, so the text view knows a change of the text is the dictation's and keeps its caret.
    @State private var dictated: String?
    /// Whether the popover of a blocked microphone is open.
    @State private var microphoneBlocked = false
    @AppStorage(Preference.chatSendKey) private var sendKey
    @AppStorage(Preference.chatWritingTools) private var writingTools
    @AppStorage(Preference.chatCheckSpelling) private var checksSpelling
    @AppStorage(Preference.chatCorrectSpelling) private var correctsSpelling

    /// The walk back through the messages sent with Up and Down.
    @State var walk = PromptRecall()
    /// What the box held when the walk began: the walk puts the files of each message in their place and brings these back.
    @State var held: HeldDraft?
    /// Counts the Ups that found no older message, so the rail gives a nudge, and the Ups that found no message that starts as the text does, so a note says so.
    @State var nudges = 0
    @State var misses = 0
    /// Older events are being read for the walk: another Up waits for them.
    @State var readingOlder = false
    /// How much room there is at the left of the box, in the pane that holds it: the word that says how far back the walk is hangs there when it fits.
    @State private var roomAtLeft: CGFloat = .infinity

    /// Whether a file is still going to the host: the message waits for it.
    var waitingForFiles: Bool { attachments.contains { $0.uploading != nil } }

    /// Whether there is something to send: a text, a long pasted one among it; not while a file is still going to the host.
    private var ready: Bool { waitingForFiles == false && canSend }

    private var dictationPresentation: DictationPresentation? { dictation.presentation(for: dictationOwner) }

    /// Whether Send may send: not while a dictation listens.
    var sendAllowed: Bool { dictationPresentation?.sendEnabled ?? true }

    /// The text, with the panel of an agent's tag over it.
    private var textArea: some View {
        let references = picked?.wrappedValue ?? []
        let pills = referencePills(references, catalog: catalog, host: host)
        let shownTuning = Binding(get: { tuning != nil }, set: { if $0 == false { tuning = nil } })
        return CommandTextView(
            text: $text, cursor: $cursor, tentative: tentative, dictated: walk.shown ?? dictated, focus: focus, placeholder: placeholder, minLines: minLines, commands: commands,
            pills: pills, chips: chips, onPill: { pill, rect in tuning = (pill.reference.token, rect) },
            onKey: handle, onTyped: { dictation.stop(ownedBy: dictationOwner) }, onFiles: attach, onFileDrag: { dropping = $0 },
            sendKey: sendKey, writingTools: writingTools, checksSpelling: checksSpelling, correctsSpelling: correctsSpelling,
            textSize: textScale.percent
        )
        .popover(isPresented: shownTuning, attachmentAnchor: .rect(.rect(tuning?.at ?? .zero)), arrowEdge: .top) {
            if let tuning { tuningPanel(token: tuning.token) }
        }
        // a draft that comes back with tags needs their titles and defaults
        .task(id: references.map(\.token)) { await catalog.fill(references) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s10) {
            VStack(alignment: .leading, spacing: Tokens.Space.s10) {
                if let quote, let words = quote.wrappedValue {
                    Quote(line: words) { withAnimation(.smooth(duration: 0.2)) { quote.wrappedValue = nil } }
                        .transition(.opacity.combined(with: .scale(scale: 0.98, anchor: .top)))
                }
                if attachments.isEmpty == false {
                    AttachmentRow {
                        ForEach(attachments) { file in
                            AttachmentChip(file: file, open: file.opening { previewing = file }, retry: { uploads.retry(file) }, remove: { discard(file) })
                                .transition(reduceMotion ? .opacity : .scale(scale: 0.9).combined(with: .opacity))
                        }
                    }
                    .animation(.smooth(duration: 0.2), value: attachments)
                    .attachmentPreview(of: attachments, showing: $previewing)
                }
                textArea
                .onChange(of: text) { _, now in
                    highlighted = 0
                    if word == nil { tab = 0 }
                    if now.isEmpty { closedWord = nil }
                    walk.changed(to: now)
                }
                HStack(spacing: Tokens.Space.s8) {
                    IconButton(icon: .plus, name: Copy.chatAttachFile(), size: .control, action: chooseFiles).foregroundStyle(.secondary)
                    selects()
                    Spacer(minLength: 0)
                    if let caption = dictationPresentation?.caption {
                        // the caption goes first when the row is tight
                        ViewThatFits(in: .horizontal) {
                            Text(caption).scaledFont(12).foregroundStyle(.secondary).lineLimit(1).fixedSize()
                            Color.clear.frame(width: 0, height: 0)
                        }
                        .layoutPriority(-1)
                    }
                    PromptDraftButton(holdsMessage: content.isEmpty == false, save: saveDraft, use: useDraft)
                    if let meter { meter }
                    if let presentation = dictationPresentation {
                        DictationButton(presentation: presentation, level: dictation.level, action: dictate)
                            // Escape from the microphone, which holds the focus when a keyboard user came to it, cancels what it listens to
                            .onExitCommand { _ = dictation.cancel(ownedBy: dictationOwner) }
                            .popover(isPresented: $microphoneBlocked, arrowEdge: .top) { blockedPopover }
                    }
                    if clearing != nil {
                        ProgressView().controlSize(.small).help(Copy.chatHostTrying()).accessibilityLabel(Copy.chatHostTrying())
                    }
                    button
                }
            }
            // while it listens: the line with its arc that follows the voice, outside the box and under the text; a drop's veil makes it wait
            .composerSurface {
                if dictationEdgeShown(dictationPresentation, dropping: dropping) {
                    DictationIndicator(levels: dictation.voice).transition(.opacity)
                }
            }
            .animation(.smooth(duration: 0.2), value: dictationEdgeShown(dictationPresentation, dropping: dropping))
            .overlay { if dropping { dropVeil } }
            // while the person walks back through what they sent: where they are, outside the box at its left, where the text starts
            .overlay(alignment: .leading) {
                if let place = walk.place {
                    HistoryRail(back: place.back, count: place.of, nudges: nudges, wordFits: roomAtLeft >= HistoryRail.roomForWord)
                        .offset(x: -(HistoryRail.width + 10)).transition(.opacity)
                }
                if misses > 0 { HistoryRailNote().id(misses).offset(x: -10) }
            }
            .animation(reduceMotion ? nil : .easeOut(duration: 0.15), value: walk.walking)
            .onGeometryChange(for: CGFloat.self) { $0.frame(in: .named(PromptPane.space)).minX } action: { roomAtLeft = $0 }
            .offset(y: dropping ? -3 : 0)
            .animation(.smooth(duration: 0.2), value: dropping)
            .onDrop(of: [.fileURL, .image], isTargeted: $dropping) { drop($0) }
            .opacity(dimmed ? 0.55 : 1)
            .overlay(alignment: .topLeading) {
                floatingPieces
                    .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(PromptPane.space)) } action: { floating($0) }
                    .alignmentGuide(.top) { $0[.bottom] + Tokens.Space.s8 }
            }
        }
        .onChange(of: folderRefusal) { attachNotice = nil }
        // a send that waits belongs to the box as it was: another session or host, or a box that may not send, keeps the message
        .onChange(of: [host, sessionId ?? "", dictationOwner]) { letGo() }
        .onChange(of: canSend) { _, now in if now == false { letGo() } }
        // a walk that ends by typing keeps the message being edited with its files and texts, and what the box held before is added after them
        .onChange(of: walk.walking) { _, walking in
            guard walking == false else { return }
            mergeHeld()
            nudges = 0
        }
        // the note of a miss goes out of the tree once it has faded
        .task(id: misses) {
            guard misses > 0 else { return }
            // a newer miss cancels this wait: it must not take the note that miss raised
            do { try await Task.sleep(for: .seconds(2)) } catch { return }
            misses = 0
        }
        // switching session: the box of the one left stops listening and keeps what it heard
        .onDisappear {
            letGo()
            dictation.stop(ownedBy: dictationOwner)
            // a walk left under way would leave the message of the walk as the session's draft: what was typed comes back
            if let draft = walk.cancel() { leaveWalk(with: draft) }
        }
        .onChange(of: dictateRequest) {
            focus.wrappedValue = true
            dictate()
        }
    }

    private var floatingPieces: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s8) {
            if openWord != nil {
                suggestionList.frame(maxWidth: 560)
            } else if noticesInDock == false {
                BoxNotices(dictation: dictation, owner: dictationOwner, attachNotice: $attachNotice)
            }
        }
        .animation(.smooth(duration: 0.25), value: attachNotice)
        .animation(.smooth(duration: 0.25), value: dictation.session.failure(for: dictationOwner)?.cause)
    }

    /// The click on the microphone: starts a dictation at the caret, or stops the one that listens.
    private func dictate() {
        let click = dictation.toggle(into: DictationField(
            owner: dictationOwner, text: { text }, caret: { cursor },
            put: { written, caret, range in
                dictated = written
                text = written
                cursor = caret
                tentative = range
            }
        ))
        microphoneBlocked = click == .explainBlock
    }

    /// What a blocked microphone offers: the way to the Microphone pane of System Settings.
    private var blockedPopover: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s8) {
            Text(MicrophoneBlockedPopover.title()).scaledFont(13, weight: .semibold)
            Text(MicrophoneBlockedPopover.message()).scaledFont(12).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Button(MicrophoneBlockedPopover.button()) {
                MicrophoneAccess.openSystemSettings()
                microphoneBlocked = false
            }
            .buttonStyle(.carrier())
        }
        .padding(Tokens.Space.s14).frame(width: 260, alignment: .leading)
    }

    private func handle(_ key: CommandTextView.Key) -> Bool {
        let open = openWord
        let rows = selectable
        let marked = min(highlighted, rows.count - 1)
        switch key {
        case .send:
            if dictationPresentation?.sendEnabled == false { dictation.stop(ownedBy: dictationOwner) } else if marked >= 0 { take(rows[marked]) } else { fire() }
        case .take:
            guard marked >= 0 else { return false }
            take(rows[marked])
        case .nextTab:
            guard let open else { return false }
            showTab((tab + 1) % open.tabs(hosts: offersHosts).count)
        case .up:
            guard marked >= 0 else { return false }
            highlighted = max(0, marked - 1)
        case .down:
            guard marked >= 0 else { return false }
            highlighted = min(rows.count - 1, marked + 1)
        case .older: return editQueued() || walkOlder()
        case .newer: return walkNewer()
        case .escape: return escape(open)
        }
        return true
    }

    /// Enter and the button. A message that names a host may first ask the person (`HostPermissions`).
    private func fire() {
        guard sendAllowed || turn.running, waitingForFiles == false, clearing == nil else { return }
        guard ready, boxMessage.references.contains(where: { $0.kind == .host }), let hostPermissions else { return goOut() }
        clearing = Task {
            let goes = await hostPermissions.clear(on: host, box: { boxMessage }, dropHosts: { picked?.wrappedValue.removeAll { $0.kind == .host } })
            // a cancelled one was let go of already, and `clearing` may be a newer send's
            if Task.isCancelled == false { clearing = nil }
            if goes { goOut() }
        }
    }

    private var boxMessage: BoxMessage {
        BoxMessage(text: text, references: sentReferences(in: text, picked: picked?.wrappedValue ?? []), files: attachments.map(\.id), ready: ready && (sendAllowed || turn.running))
    }

    private func letGo() {
        clearing?.cancel()
        clearing = nil
    }

    /// Sends, and makes the arrow bounce when there is something to send.
    private func goOut() {
        // the walk ends with the send: what the box held before it comes back once the message is on its way, so the draft's files and texts are not lost
        let heldDraft = held
        walk.reset()
        held = nil
        // a copy the host may have swept (it is old) is uploaded again first, and a file that cannot be had any more says so on its chip: the send waits for the person to see it
        if ready, attachments.isEmpty == false, uploads.refreshStale() {
            held = heldDraft
            mergeHeld()
            return
        }
        if ready { sent += 1 }
        if sendsContentApart {
            if ready { send() }
            return
        }
        // the files go as paths under what is typed (the long texts are in it already, where they were pasted); the files are taken out of the box once the message is on its way
        if ready {
            var message = text.trimmingCharacters(in: .whitespacesAndNewlines)
            if attachments.isEmpty == false { message = messageWithAttachments(message, files: attachments) }
            closedWord = commandToken(in: message, cursor: (message as NSString).length).map(SuggestionWord.command)
            if message != text { text = message }
            attachments = heldDraft?.files ?? []
        } else {
            held = heldDraft
            mergeHeld()
        }
        send()
    }

    private var button: some View {
        SendButton(
            turn: turn, written: canSend || attachments.isEmpty == false, canSend: ready && sendAllowed && clearing == nil, sends: sent,
            sendHelp: clearing != nil ? Copy.chatHostTrying() : waitingForFiles ? Copy.chatSendUploading() : Copy.chatSendHelp(send: sendHelp, key: sendKey == .return ? "↩" : "⌘↩", newLine: sendKey == .return ? "⇧↩" : "↩"),
            send: fire, stop: stop)
    }
}
