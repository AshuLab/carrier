import CarrierCore
import CarrierUI
import SwiftUI

/// The frame of what a stopped epic asks: its mark, title and line, over the content. Minimized it is one line.
struct AskFrame<Content: View>: View {
    let title: String
    let subtitle: String
    let icon: AppIcon
    let minimized: Bool
    let minimize: (Bool) -> Void
    @ViewBuilder let content: Content

    var body: some View {
        Group {
            if minimized { line } else { full }
        }
        .background(RoundedRectangle(cornerRadius: Tokens.Radius.panel).fill(Color.attention.opacity(0.08)))
        .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.panel).strokeBorder(Color.attention.opacity(0.3), lineWidth: 1))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(title)
    }

    private var line: some View {
        Button { minimize(false) } label: {
            HStack(spacing: Tokens.Space.s10) {
                mark(side: 22)
                Text(title).scaledFont(13, weight: .semibold).lineLimit(1)
                Spacer(minLength: Tokens.Space.s8)
                Glyph(.chevronUp, size: 12).foregroundStyle(.secondary)
            }
            .padding(.horizontal, Tokens.Space.s12)
            .frame(maxWidth: .infinity, minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Copy.chatApprovalShow(title: title))
    }

    private var full: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s10) {
            HStack(spacing: Tokens.Space.s10) {
                mark(side: 26)
                VStack(alignment: .leading, spacing: Tokens.Space.s1) {
                    Text(title).scaledFont(14, weight: .semibold).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                    Text(subtitle).scaledFont(11).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                IconButton(icon: .chevronDown, name: Copy.chatApprovalMinimize(), size: .mini) { minimize(true) }
            }
            content
        }
        .padding(Tokens.Space.s12)
        .onExitCommand { minimize(true) }
    }

    private func mark(side: CGFloat) -> some View {
        Avatar(size: AvatarSize(side), fill: .color(.attention)) { _ in Glyph(icon, size: 12, bold: true) }
            .accessibilityHidden(true)
    }
}

/// The question of a stopped epic and the chat's message box, one piece (`CarrierCore/Epics/EpicAnswer.swift` decides what it says and
/// what is sent). Minimized it is one line.
struct AnswerPieceView: View {
    let piece: AnswerPiece
    let epic: EpicRef
    /// The step's agents, newest first: the box names the one that asked, or both sides of a disagreement.
    let agents: [TimelineAgent]
    var resume: (card: ResumeCard, store: EpicStore)?
    @State private var box: AnswerBox?

    var body: some View {
        // a stack and not a Group: an empty Group never appears, and the box is made on appear
        VStack(spacing: Tokens.Space.none) {
            if let box { AnswerForm(piece: piece, epic: epic, agents: agents, resume: resume, box: box) }
        }
        // made once the view is there: making it reads the saved draft and may start an upload again
        .onAppear { box = EpicAnswers.standard.box(epic, stop: piece.stop) }
    }
}

private struct AnswerForm: View {
    let piece: AnswerPiece
    let epic: EpicRef
    let agents: [TimelineAgent]
    let resume: (card: ResumeCard, store: EpicStore)?
    @Bindable var box: AnswerBox
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var focused = false
    @State private var attachNotice: String?
    @State private var hovered: Int?
    @State private var controlDown = false
    @State private var wordsHeight: CGFloat = 0
    @State private var allShown = false
    /// The positions that do not fit in `positionLines` at this width.
    @State private var cut: Set<Int> = []

    private var sending: Bool { if case .sending = box.phase { true } else { false } }
    private var resuming: Bool { resume?.store.resuming.contains(epic) ?? false }

    var body: some View {
        AskFrame(title: piece.title, subtitle: piece.subtitle, icon: .question, minimized: box.minimized, minimize: minimize) { full }
            .onAppear { if EpicAnswers.standard.isAsked(epic) { box.minimized = false } }
            .onChange(of: box.phase) { _, phase in
                if case .unconfirmed = phase { AccessibilityNotification.Announcement(Copy.epicsAnswerChecking()).post() }
            }
    }

    @ViewBuilder private var full: some View {
        if let words = piece.words {
            ScrollView {
                Text(words).scaledFont(13.5).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { wordsHeight = $0 }
            }
            .scrollBounceBehavior(.basedOnSize)
            .frame(height: min(wordsHeight, 220))
            .padding(.leading, Tokens.Space.s34)
        }
        if piece.options.isEmpty == false { options }
        if cut.isEmpty == false {
            Button(Copy.epicsAnswerShowPositions(open: allShown ? .shown : .other)) { allShown.toggle() }
                .buttonStyle(.carrier(size: .small)).padding(.leading, Tokens.Space.s10)
        }
        // in the flow, not floating over the question
        BoxNotices(dictation: DictationController.shared, owner: dictationOwner, attachNotice: $attachNotice)
        composer
        status
        if let resume, resume.card.showsButton {
            // resuming drops the draft and its files
            let blocked = box.hasDraft ? Copy.epicsAnswerResumeBlocked() : ""
            ResumeCardView(
                card: resume.card, store: resume.store, epic: epic,
                quietWords: piece.sides.isEmpty ? Copy.epicsAnswerAlreadyDid() : Copy.epicsAnswerDecideNothing()
            )
            .disabled(sending || box.hasDraft)
            .help(blocked)
            .accessibilityHint(blocked)
        }
    }

    private var options: some View {
        VStack(spacing: Tokens.Space.none) {
            ForEach(Array(piece.options.enumerated()), id: \.offset) { index, option in
                let side = piece.sides.indices.contains(index) ? piece.sides[index] : nil
                let chosen = side.map { box.side == $0 } ?? (box.option == option.title)
                NumberedOptionRow(
                    index: index, label: option.title, detail: option.detail, chosen: chosen, controlDown: controlDown, hovered: $hovered,
                    detailLines: piece.sides.isEmpty ? nil : positionLines, detailOpen: allShown,
                    onCut: { if $0 { cut.insert(index) } else { cut.remove(index) } }
                ) {
                    if let side { box.side = chosen ? nil : side } else { box.option = chosen ? nil : option.title }
                    focused = true
                }
            }
        }
        .controlKey(down: $controlDown)
        .disabled(box.phase != .idle)
    }

    private var composer: some View {
        MessageBox(
            text: $box.text, attachments: $box.files,
            placeholder: piece.sides.isEmpty == false ? Copy.epicsAnswerPlaceholderDecision()
                : piece.options.isEmpty ? Copy.epicsAnswerPlaceholder() : Copy.epicsAnswerPlaceholderDetail(), minLines: 2,
            dimmed: sending, canSend: box.canSend && resuming == false, sendHelp: Copy.epicsAnswerSend(), focus: $focused,
            dictationOwner: dictationOwner, approval: .open, minimizeApproval: { minimize(true) },
            uploads: box.uploads, host: ServerChoice.thisMacID, folderRefusal: Copy.epicsAnswerNoFolders(), attachNotice: $attachNotice,
            noticesInDock: true, sendsContentApart: true, send: send
        ) {
            if piece.sides.isEmpty == false {
                Badge {
                    HStack(spacing: Tokens.Space.s5) {
                        ForEach(Array(piece.both.enumerated()), id: \.offset) { ProviderMark(name: agentName($0.element), size: 12) }
                        Text(Copy.epicsAnswerBoth())
                    }
                }
            } else if let asker = agents.first {
                Badge {
                    HStack(spacing: Tokens.Space.s5) {
                        ProviderMark(name: agentName(asker.harness), size: 12)
                        Text(asker.role)
                    }
                }
            }
        }
        .disabled(sending || resuming)
        .onAppear {
            if EpicAnswers.standard.takeFocus(epic) { focused = true }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Copy.epicsAnswerBox())
    }

    private var dictationOwner: String { "epic-\(epic.repo)#\(epic.issue)" }

    @ViewBuilder private var status: some View {
        switch box.phase {
        case .sending: busy(Copy.epicsAnswerSending())
        case .unconfirmed: busy(Copy.epicsAnswerChecking())
        case .idle:
            if let problem = box.blocked() ?? box.problem { ProblemLine(text: problem, size: 11.5) }
        }
    }

    private func busy(_ words: String) -> some View {
        HStack(spacing: Tokens.Space.s8) {
            ProgressView().controlSize(.small).accessibilityHidden(true)
            Text(words).scaledFont(11.5).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func minimize(_ minimized: Bool) {
        if minimized == false { focused = true }
        withAnimation(reduceMotion ? nil : .snappy(duration: 0.2)) { box.minimized = minimized }
    }

    private func send() {
        guard resuming == false, let answer = EpicAnswers.standard.begin(box, piece: piece, at: Date().epochMilliseconds) else { return }
        // the box's state outlives this view: another epic may be selected before the engine answers
        let (path, box, piece, epic) = (controlSocketPath(), box, piece, epic)
        NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested, userInfo: [.announcement: Copy.epicsAnswerSending()])
        DispatchQueue.global().async {
            let result = resumeEpic(socketPath: path, repo: epic.repo, issue: epic.issue, answer: answer)
            DispatchQueue.main.async { EpicAnswers.standard.finished(epic, box, piece: piece, result: result) }
        }
    }
}
