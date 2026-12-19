import CarrierCore
import CarrierUI
import SwiftUI
import UniformTypeIdentifiers

/// The message box of the draft and of an open session: a roomy text area with a hint and the send button, which is Stop while the
/// agent answers, and beside it at the left the button of what the session runs with. The key chosen in Settings sends (Return or ⌘Return), the other
/// and Shift+Return add a line.
struct MessageBox<Selects: View>: View {
    @Environment(\.pieceTheme) private var theme
    @Environment(\.colorScheme) private var scheme
    @Environment(\.textScale) private var textScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.promptDraftOrigin) var draftOrigin
    @Binding var text: String
    /// The files dropped on the box, which go with the next message as paths under it: the session's, so they are still there when the person comes back to it.
    /// The long texts pasted into it are in `text`, cards in the place they were pasted.
    @Binding var attachments: [AttachedFile]
    var placeholder: String
    var minLines = 3
    var canSend: Bool
    var sendHelp = Copy.chatSend()
    /// Whether the agent is answering: the button is Stop, and Enter still sends (the session holds the message until the turn ends).
    var busy = false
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
    /// What was said of a refused folder, until a file is accepted or the host changes.
    @State var attachNotice: String?
    /// What goes beside the microphone: the ring of the context and the limits in an open session; nothing in the draft, which has neither yet.
    var meter: AnyView?
    var send: () -> Void
    var stop: () -> Void = {}
    @ViewBuilder var selects: () -> Selects
    /// Counts the sends, so the arrow bounces up each time one goes.
    @State private var sent = 0
    /// The row of the list of commands that Enter or Tab would take.
    @State var highlighted = 0
    /// The word for which the list was closed with Escape: it opens again as soon as the word is another.
    @State private var closedFor: CommandToken?
    @State var closedWord: ReferenceWord?
    /// The agent tag whose panel is open, and where the tag is in the text.
    @State private var tuning: (token: String, at: CGRect)?
    /// Where the caret is in the text.
    @State var cursor = 0
    /// The attachment being looked at in the preview.
    @State private var previewing: AttachedFile?
    /// Whether files are being dragged over the box.
    @State private var dropping = false
    /// Where the text a dictation is still hearing is; it is drawn in a colour with a touch of the accent and with a dotted underline.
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

    /// The word under the caret, while it is a slash and what is typed of a name.
    /// None while a walk through the messages sent is under way: a message that ends in a slash word would open the list under the caret, and Up and Down would move its marker and not the walk.
    var token: CommandToken? { commands.isEmpty || walk.walking ? nil : commandToken(in: text, cursor: cursor) }

    /// The commands that word leads to.
    var matches: [ChatCommand] {
        guard let token, closedFor != token else { return [] }
        return commandMatches(commands, query: token.query)
    }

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
                if matches.isEmpty == false {
                    commandList
                    Divider()
                }
                if referenceRows.isEmpty == false {
                    referenceList
                    Divider()
                }
                if let quote, let words = quote.wrappedValue {
                    QuoteLine(text: words) { withAnimation(.smooth(duration: 0.2)) { quote.wrappedValue = nil } }
                        .transition(.opacity.combined(with: .scale(scale: 0.98, anchor: .top)))
                }
                if attachments.isEmpty == false {
                    FlowLayout(spacing: Tokens.Space.s8) {
                        ForEach(attachments) { file in
                            AttachmentChip(file: file, remove: { discard(file) }, open: file.canPreview ? { previewing = file } : nil)
                                .transition(.scale(scale: 0.9).combined(with: .opacity))
                        }
                    }
                    .animation(.smooth(duration: 0.2), value: attachments)
                    .attachmentPreview(of: attachments, showing: $previewing)
                }
                textArea
                .onChange(of: text) { _, now in
                    highlighted = 0
                    walk.changed(to: now)
                }
                HStack(spacing: Tokens.Space.s8) {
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
                    button
                }
            }
            .padding(.horizontal, Tokens.Space.s16).padding(.top, Tokens.Space.s14).padding(.bottom, Tokens.Space.s12)
            // while it listens: the line with its arc that follows the voice, outside the box and under the text; a drop's veil makes it wait
            .background {
                if dictationEdgeShown(dictationPresentation, dropping: dropping) {
                    DictationIndicator(levels: dictation.voice).transition(.opacity)
                }
            }
            .animation(.smooth(duration: 0.2), value: dictationEdgeShown(dictationPresentation, dropping: dropping))
            // glass: the conversation that scrolls under the box is blurred, not seen through it
            // flat: a notch darker than the window (a lighter fill read as flat against it), so the box is where the eye goes
            .glassSurface(flat: scheme == .dark ? Color.black.opacity(0.22) : Color.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: Tokens.Radius.panel))
            .overlay { if dropping { dropVeil } }
            // while the person walks back through what they sent: where they are, outside the box at its left, where the text starts
            .overlay(alignment: .leading) {
                if let place = walk.place {
                    PromptRecallRail(back: place.back, count: place.of, nudges: nudges, wordFits: roomAtLeft >= PromptRecallRail.roomForWord)
                        .offset(x: -(PromptRecallRail.width + 10)).transition(.opacity)
                }
                if misses > 0 { PromptRecallNote().id(misses).offset(x: -10) }
            }
            .animation(reduceMotion ? nil : .easeOut(duration: 0.15), value: walk.walking)
            .onGeometryChange(for: CGFloat.self) { $0.frame(in: .named(PromptPane.space)).minX } action: { roomAtLeft = $0 }
            .offset(y: dropping ? -3 : 0)
            .animation(.smooth(duration: 0.2), value: dropping)
            .onDrop(of: [.fileURL, .image], isTargeted: $dropping) { drop($0) }
            if let failure = dictation.session.failure(for: dictationOwner) {
                ProblemNotice(title: Copy.chatDictationFailed(), detail: failure.cause, failed: true)
            }
            if let attachNotice, folderRefusal != nil { ProblemNotice(sentences: attachNotice) }
        }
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
            dictation.stop(ownedBy: dictationOwner)
            // a walk left under way would leave the message of the walk as the session's draft: what was typed comes back
            if let draft = walk.cancel() { leaveWalk(with: draft) }
        }
        .onChange(of: dictateRequest) {
            focus.wrappedValue = true
            dictate()
        }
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

    /// The keys of the text that mean something to the list while it is open; Enter takes the marked row, or sends.
    private func handle(_ key: CommandTextView.Key) -> Bool {
        // one list at a time: a word starts with `/` or `@`
        let references = referenceRows
        let count = matches.count + references.count
        func takeMarked() {
            let index = min(highlighted, count - 1)
            if matches.isEmpty { take(references[index]) } else { take(matches[index]) }
        }
        switch key {
        case .send:
            // Enter ends a dictation and does not send; the next one sends
            if dictationPresentation?.sendEnabled == false { dictation.stop(ownedBy: dictationOwner) } else if count > 0 { takeMarked() } else { fire() }
        case .tab:
            guard count > 0 else { return false }
            takeMarked()
        case .up:
            guard count > 0 else { return false }
            highlighted = max(0, highlighted - 1)
        case .down:
            guard count > 0 else { return false }
            highlighted = min(count - 1, highlighted + 1)
        case .older: return walkOlder()
        case .newer: return walkNewer()
        case .escape:
            // Escape first cancels a dictation, keeping the text that is there; with none, it closes the list of commands
            if dictation.cancel(ownedBy: dictationOwner) { return true }
            if count == 0 {
                // with no list to close, Escape ends a walk and puts back what was typed
                guard let draft = walk.cancel() else { return false }
                leaveWalk(with: draft)
                return true
            }
            closedFor = token
            closedWord = typedReference
        }
        return true
    }

    /// A chosen command goes into the text in place of the word being typed, ready for what follows it.
    func take(_ command: ChatCommand) {
        guard let token else { return }
        let taken = inserting(command, over: token, in: text)
        text = taken.text
        cursor = taken.cursor
        focus.wrappedValue = true
    }

    /// Enter and the button: sends, and makes the arrow bounce when there is something to send.
    private func fire() {
        guard sendAllowed || busy, waitingForFiles == false else { return }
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
        if ready || busy { sent += 1 }
        // the files go as paths under what is typed (the long texts are in it already, where they were pasted); the files are taken out of the box once the message is on its way
        if ready {
            var message = text.trimmingCharacters(in: .whitespacesAndNewlines)
            if attachments.isEmpty == false { message = messageWithAttachments(message, files: attachments) }
            if message != text { text = message }
            attachments = heldDraft?.files ?? []
        } else {
            held = heldDraft
            mergeHeld()
        }
        send()
    }

    /// A round glass button, tinted like the New session pill when there is something to send and plain when there is not; it gives under the
    /// finger and springs back. The arrow becomes the Stop square while the agent answers and bounces up on a send.
    @ViewBuilder private var button: some View {
        let active = (ready && sendAllowed) || busy
        let label = Glyph(busy ? .stopFilled : .arrowUp, size: busy ? 12 : 14, bold: true).foregroundStyle(active ? .white : .secondary)
            .glyphKick(sent)
            .frame(width: 32, height: 32)
            .contentShape(Circle())
        Button(action: busy ? stop : fire) { label }
            .buttonStyle(.plain)
            .glassSurface(active ? .regular.tint(theme.accentGlass).interactive() : .regular, flat: active ? theme.accentGlass : Color.primary.opacity(0.08), in: Circle())
            .disabled(active == false)
            .animation(.smooth(duration: 0.25), value: active)
        .help(busy ? Copy.chatStop() : waitingForFiles ? Copy.chatSendUploading() : Copy.chatSendHelp(send: sendHelp, key: sendKey == .return ? "↩" : "⌘↩", newLine: sendKey == .return ? "⇧↩" : "↩")).accessibilityLabel(busy ? Copy.chatStop() : Copy.chatSend())
    }
}
