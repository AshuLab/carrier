import CarrierCore
import CarrierUI
import SwiftUI

/// What a stopped epic asks of the person, under the step it stopped in: the question and its box, the choices of one with no quota, or Resume (`FleetEpic.Stop` decides which).
struct EpicStopView: View {
    let step: TimelineStep
    let epic: EpicRef
    let stop: FleetEpic.Stop
    let host: HostFleet
    let answers: EpicAnswers

    var body: some View {
        if step.state == .waiting {
            if stop.resume.showsButton { ResumeRow(words: Copy.epicsQuotaWaitingLine(), epic: epic, stop: stop, host: host) }
        } else if let piece = stop.answer {
            EpicAnswerView(piece: piece, epic: epic, asker: step.agents.first, stop: stop, host: host, answers: answers).id(piece.stop)
        } else if let quota = stop.quota {
            EpicQuotaView(piece: quota, epic: epic, stop: stop, host: host).id(quota.stop)
        } else {
            AlertView(stop.resume.attention.alert, title: stop.resume.title, line: stop.resume.words)
                .actions { if stop.resume.showsButton { ResumeButton(epic: epic, stop: stop, host: host, prominent: true) } }
                .footer {
                    VStack(alignment: .leading, spacing: Tokens.Space.s6) {
                        if let detail = stop.resume.detail { Text(detail).scaledFont(12).foregroundStyle(.secondary).textSelection(.enabled).fixedSize(horizontal: false, vertical: true) }
                        RefusalLine(epic: epic, host: host)
                    }
                }
        }
    }
}

/// Resume, which says what will happen in a sheet before it asks the host.
private struct ResumeButton: View {
    let epic: EpicRef
    let stop: FleetEpic.Stop
    let host: HostFleet
    var prominent = false
    @State private var confirming = false

    private var resuming: Bool { host.epics.resuming.contains(epic) }

    var body: some View {
        Button { confirming = true } label: { Label(resuming ? Copy.epicsResuming() : Copy.epicsResume(), icon: .playFilled) }
            .labelStyle(.titleAndIcon).buttonStyle(.carrier(prominent ? .primary : .secondary, size: .large)).disabled(resuming)
            .sheet(isPresented: $confirming) {
                ResumeSheet(card: stop.resume, accounts: stop.accounts) { move in Task { await host.resume(epic, move: move) } }.themed()
            }
    }
}

private struct ResumeSheet: View {
    let card: ResumeCard
    let accounts: [ResumeAccount]
    let resume: (QuotaMove?) -> Void
    @State private var option: String?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                if accounts.isEmpty == false {
                    // rows and not a menu: the page under it is read again every few seconds, which can close an open menu
                    Picker(Copy.phoneFleetAccount(), selection: $option) {
                        Text(Copy.phoneFleetSameAccount()).tag(String?.none)
                        ForEach(accounts) { Text($0.name).tag(Optional($0.option)) }
                    }
                    .pickerStyle(.inline)
                }
                Section {
                    ForEach(card.sheet, id: \.self) { Text($0).scaledFont(15) }
                }
            }
            .scrollContentBackground(.hidden)
            .themedWindowBackground()
            .navigationTitle(Copy.epicsResumeQuestion())
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(Copy.epicsCancel()) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(Copy.epicsResume()) {
                        dismiss()
                        resume(accounts.first { $0.option == option }?.move)
                    }
                }
            }
        }
        .presentationDetents([.medium, .large])
        // the chosen account is no longer offered: the list shows what Resume will use
        .onChange(of: accounts.map(\.option)) { _, offered in if let option, offered.contains(option) == false { self.option = nil } }
    }
}

/// Why its host did not do what was last asked of the epic.
private struct RefusalLine: View {
    let epic: EpicRef
    let host: HostFleet

    var body: some View {
        if let refusal = host.epics.resumeRefusals[epic] { ProblemLine(text: refusal, size: 13) }
    }
}

/// Resume as the quiet way out, under what the person is asked.
private struct ResumeRow: View {
    let words: String
    let epic: EpicRef
    let stop: FleetEpic.Stop
    let host: HostFleet

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s8) {
            Text(words).scaledFont(13).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            ResumeButton(epic: epic, stop: stop, host: host)
            RefusalLine(epic: epic, host: host)
        }
    }
}

private struct EpicQuotaView: View {
    let piece: QuotaPiece
    let epic: EpicRef
    let stop: FleetEpic.Stop
    let host: HostFleet
    @State private var chosen: Int?

    private var busy: Bool { host.epics.resuming.contains(epic) }

    var body: some View {
        AskFrame(title: piece.title, subtitle: Copy.epicsQuotaChoose(), icon: .exclamation) {
            VStack(spacing: Tokens.Space.none) {
                ForEach(Array(piece.choices.enumerated()), id: \.offset) { index, choice in
                    NumberedOptionRow(index: index, label: choice.title, detail: choice.detail, chosen: chosen == index, controlDown: false, hovered: .constant(nil)) {
                        chosen = chosen == index ? nil : index
                    }
                }
            }
            .padding(.horizontal, -Tokens.Space.s10)
            .disabled(busy)
            Button(busy ? Copy.epicsResuming() : Copy.epicsQuotaContinue()) {
                guard let chosen, piece.choices.indices.contains(chosen) else { return }
                Task { await host.goOn(epic, piece.choices[chosen].action) }
            }
            .buttonStyle(.carrier(.primary, size: .large)).disabled(chosen == nil || busy)
            .frame(maxWidth: .infinity, alignment: .trailing)
            if stop.resume.showsButton {
                ResumeRow(words: Copy.epicsQuotaUnchanged(), epic: epic, stop: stop, host: host)
            } else {
                RefusalLine(epic: epic, host: host)
            }
        }
    }
}

/// The question of a stopped epic, its options and the phone's message box. What is written is kept by `EpicAnswers` for that host, epic and stop.
private struct EpicAnswerView: View {
    let piece: AnswerPiece
    let epic: EpicRef
    let asker: TimelineAgent?
    let stop: FleetEpic.Stop
    let host: HostFleet
    let answers: EpicAnswers
    @State private var box: AnswerBox?

    var body: some View {
        // a stack and not a Group: an empty Group never appears, and the box is made on appear
        VStack(spacing: Tokens.Space.none) {
            if let box { EpicAnswerForm(piece: piece, epic: epic, asker: asker, stop: stop, host: host, answers: answers, box: box) }
        }
        .onAppear { box = answers.box(epic, stop: piece.stop) }
    }
}

private struct EpicAnswerForm: View {
    let piece: AnswerPiece
    let epic: EpicRef
    let asker: TimelineAgent?
    let stop: FleetEpic.Stop
    let host: HostFleet
    let answers: EpicAnswers
    @Bindable var box: AnswerBox
    @State private var selection: TextSelection?
    @State private var allShown = false
    /// The positions that do not fit in `positionLines`.
    @State private var cut: Set<Int> = []

    private var sending: Bool { if case .sending = box.phase { true } else { false } }
    private var resuming: Bool { host.epics.resuming.contains(epic) }

    var body: some View {
        AskFrame(title: piece.title, subtitle: piece.subtitle, icon: .question) {
            if let words = piece.words { Text(words).scaledFont(15).textSelection(.enabled).fixedSize(horizontal: false, vertical: true) }
            if piece.options.isEmpty == false { options }
            if cut.isEmpty == false {
                Button(Copy.epicsAnswerShowPositions(open: allShown ? .shown : .other)) { allShown.toggle() }.buttonStyle(.carrier(size: .large))
            }
            composer
            status
            if stop.resume.showsButton {
                // resuming drops the draft and its files
                if box.hasDraft {
                    Text(Copy.epicsAnswerResumeBlocked()).scaledFont(13).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                } else {
                    ResumeRow(words: piece.sides.isEmpty ? Copy.epicsAnswerAlreadyDid() : Copy.epicsAnswerDecideNothing(), epic: epic, stop: stop, host: host).disabled(sending)
                }
            }
        }
        .onChange(of: box.phase) { _, phase in
            switch phase {
            case .sending: AccessibilityNotification.Announcement(Copy.epicsAnswerSending()).post()
            case .unconfirmed: AccessibilityNotification.Announcement(Copy.epicsAnswerChecking()).post()
            case .idle: break
            }
        }
    }

    private var options: some View {
        VStack(spacing: Tokens.Space.none) {
            ForEach(Array(piece.options.enumerated()), id: \.offset) { index, option in
                let side = piece.sides.indices.contains(index) ? piece.sides[index] : nil
                let chosen = side.map { box.side == $0 } ?? (box.option == option.title)
                NumberedOptionRow(
                    index: index, label: option.title, detail: option.detail, chosen: chosen, controlDown: false, hovered: .constant(nil),
                    detailLines: piece.sides.isEmpty ? nil : positionLines, detailOpen: allShown,
                    onCut: { if $0 { cut.insert(index) } else { cut.remove(index) } }
                ) {
                    if let side { box.side = chosen ? nil : side } else { box.option = chosen ? nil : option.title }
                }
            }
        }
        // the numbers start where the words do
        .padding(.horizontal, -Tokens.Space.s10)
        .disabled(box.phase != .idle)
    }

    private var composer: some View {
        PhoneMessageBox(
            text: $box.text, selection: $selection,
            placeholder: piece.sides.isEmpty == false ? Copy.epicsAnswerPlaceholderDecision() : piece.options.isEmpty ? Copy.epicsAnswerPlaceholder() : Copy.epicsAnswerPlaceholderDetail(),
            canSend: box.canSend && resuming == false, sending: sending, sendHelp: Copy.epicsAnswerSend(), tall: true,
            tray: box.files.isEmpty ? nil : AttachmentTray(files: box.files, remove: { if sending == false { box.uploads.remove($0) } }, retry: { box.uploads.retry($0) }),
            onFocus: { _ in }, send: { Task { await host.answer(epic, box, to: piece, of: answers) } }, stop: {},
            plus: {
                AttachButton(attach: { data in Task { await box.uploads.attachPhoto(data) } }, attachFile: { box.uploads.attach([$0]) }, attachChosen: { await box.uploads.attachChosen($0) })
            },
            agent: { _ in
                if piece.sides.isEmpty == false {
                    Badge { HStack(spacing: Tokens.Space.s5) { ForEach(Array(piece.both.enumerated()), id: \.offset) { ProviderMark(name: agentName($0.element), size: 12) }; Text(Copy.epicsAnswerBoth()) } }
                } else if let asker {
                    Badge { HStack(spacing: Tokens.Space.s5) { ProviderMark(name: agentName(asker.harness), size: 12); Text(asker.role) } }
                }
            }
        )
        // the box brings the margins it has at the foot of a chat
        .padding(.horizontal, -Tokens.Space.s12)
        .disabled(box.phase != .idle || resuming)
        .smoothly(value: box.files.map(\.id))
        .accessibilityElement(children: .contain).accessibilityLabel(Copy.epicsAnswerBox())
    }

    @ViewBuilder private var status: some View {
        switch box.phase {
        case .sending: busy(Copy.epicsAnswerSending())
        case .unconfirmed: busy(Copy.epicsAnswerChecking())
        case .idle: if let problem = box.blocked() ?? box.problem { ProblemLine(text: problem, size: 13) }
        }
    }

    private func busy(_ words: String) -> some View {
        HStack(spacing: Tokens.Space.s8) {
            ProgressView().controlSize(.small).accessibilityHidden(true)
            Text(words).scaledFont(13).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }
}
