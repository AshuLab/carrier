import AppKit
import CarrierCore
import CarrierUI
import SwiftUI

/// The draft of a new session in the centre (chat-ui-where2.html): the question, the sentence that says where it works (the workspace,
/// then a new worktree or the current folder), and the box with the agent chip and Send. Sending opens the session and `opened` selects it.
struct NewSessionView: View {
    @Environment(\.pieceTheme) private var theme
    @Bindable var model: NewSessionModel
    /// The session that was started, named by the host the start went to.
    let opened: (SessionKey) -> Void
    /// The last shortcut that asked something of the box (focus it, dictate into it), as the conversation's.
    var request: ConversationRequest?
    @State private var foldersOpen = false
    @State private var branchesOpen = false
    @State private var currentBranchOpen = false
    @State private var whereOpen = false
    @State private var boxFocused = false
    /// The times the global shortcut asked the box to dictate.
    @State private var dictations = 0
    @State private var attachNotice: String?
    @State private var floating = CGRect.zero
    @State private var titleFrame = CGRect.zero
    @State private var subtitleFrame = CGRect.zero
    @AppStorage(Preference.chatShowsContextUsage) private var showsContextUsage
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: Tokens.Space.s14) {
            Spacer(minLength: 0)
            // the title carries the page alone: large, and centred however many lines it takes
            VStack(spacing: Tokens.Space.s6) {
                Text(Copy.newSessionTitle()).scaledFont(28, weight: .semibold)
                    .hiddenUnder(floating, frame: $titleFrame, animated: reduceMotion == false)
                Text(Copy.newSessionSubtitle()).font(.title3).foregroundStyle(.secondary)
                    .hiddenUnder(floating, frame: $subtitleFrame, animated: reduceMotion == false)
            }
            .multilineTextAlignment(.center).frame(maxWidth: .infinity)
            .padding(.bottom, Tokens.Space.s14)
            VStack(alignment: .leading, spacing: Tokens.Space.s16) {
                sentence
                box
                if let warning = model.warning { uncommittedNotice(warning) }
                if let reason = model.noAgentReason { ProblemNotice(sentences: reason) }
                notices
                if model.sendSteps.isEmpty == false { sendSteps }
                if let refusal = model.refusal {
                    // the same banner the conversation shows for a refused send, with the line that says where to sign in when that is why
                    FailureBannerView(banner: refusalBanner(agent: ProviderIdentityStore.shared.shortName(of: model.agent ?? "", host: model.hostId), reason: refusal), agent: model.agent, host: model.hostId, copyDetails: false)
                }
            }
            // never narrower than 320: the window asks for its smallest size with no width, and the notes under the sentence would be a word a line
            .frame(minWidth: 320, maxWidth: 820)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, Tokens.Space.s40)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .promptPane()
        // a workspace's + while the draft is open asks again, for another folder
        .task(id: model.starts) {
            await model.load()
            await model.loadOptions()
        }
        .onAppear { boxFocused = true }
        // Scratch has nothing more to choose: the cursor goes to the message
        .onChange(of: model.inScratch) { if model.inScratch { boxFocused = true } }
        .onChange(of: request) {
            switch request?.action {
            case .focusBox: boxFocused = true
            case .dictate: dictations += 1
            default: break
            }
        }
        // a host that connects, or stops answering, changes where a draft whose host was not picked starts
        .onChange(of: answeringHosts) { model.hostsChanged() }
        .onChange(of: model.agents) {
            model.pickAvailableAgent()
            Task { await model.loadOptions() }
        }
    }

    /// What the draft says is wrong before anything is sent: no host answering.
    @ViewBuilder private var notices: some View {
        if model.noHostAnswers { ProblemNotice(sentences: model.noHostNotice) }
    }

    /// The hosts that answer now, in the registry's order: what the draft's host rule reads.
    private var answeringHosts: [String] { HostConnections.shared.shown.filter { $0.reach.answers }.map(\.id) }

    /// "Work in <workspace> on <Current folder | New worktree>": the workspace is a chip that opens the folders, and where it works
    /// is another. Scratch has neither: "Work in Scratch" and a line under it that the folder is new and empty. A new worktree shows the name it will have (with ↻, and the name is typed over in place) and the branch it starts from;
    /// the other cases (no git repository, a bare one, the host not answering yet) are said in words, as `model.sentence` has them.
    @ViewBuilder private var sentence: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s6) {
            FlowLayout(spacing: Tokens.Space.s8) {
                Text(Copy.newSessionWorkIn())
                Button {
                    foldersOpen.toggle()
                } label: {
                    chip(
                        model.inScratch ? Copy.sessionScratch() : model.folder.map { URL(fileURLWithPath: $0).lastPathComponent } ?? Copy.newSessionChooseWorkspace(),
                        tint: model.hasWorkspace ? .primary : .orange, icon: model.inScratch ? ProjectIcon.scratchMark : nil
                    )
                }
                .buttonStyle(SelectButtonStyle()).accessibilityLabel(Copy.newSessionWorkspace())
                // GitHub's branches are being read, or the fetch that choosing a project starts is bringing its own up to date
                if model.loadingBranches || model.fetching { ProgressView().controlSize(.small).accessibilityLabel(model.fetching ? Copy.newSessionFetchingBranches() : Copy.newSessionReadingBranches()) }
                if model.folder != nil {
                    if model.offersWorktree {
                        Text(Copy.newSessionOn())
                        Button { whereOpen.toggle() } label: { chip(model.worktree ? Copy.newSessionNewWorktree() : Copy.newSessionCurrentFolder(), icon: model.worktree ? .copy : .folder) }
                            .buttonStyle(SelectButtonStyle()).accessibilityLabel(Copy.newSessionWhereItWorks())
                        if model.worktree { worktreeControls } else { currentBranch }
                    } else {
                        Text(model.sentenceRest)
                    }
                }
            }
            .font(.body).foregroundStyle(.secondary)
            .accessibilityElement(children: .contain)
            if model.branchesPartial { Text(Copy.newSessionBranchesPartial()).font(.subheadline).foregroundStyle(.secondary) }
            // what sending will make, said beforehand: the new project's folder, or Scratch's new empty one
            if let note = model.projectNote ?? model.scratchNote { Label(note, icon: .folderPlus).font(.subheadline).foregroundStyle(.secondary).textSelection(.enabled) }
            if case .problem(let reason) = model.nameState, model.worktree {
                ProblemNotice(title: Copy.newSessionNameCannotBeUsed(), detail: reason)
            }
            if let problem = model.workspaceProblem { ProblemNotice(title: Copy.newSessionFolderFailed(), detail: problem, failed: true) }
        }
        // the sheets of the sentence's chips hang here, outside its styled stack: a sheet inherits the font and foreground style of where it is attached
        .sheet(isPresented: $foldersOpen) { AddProjectSheet(mode: .newSession, newSession: model).themed() }
        .sheet(isPresented: $whereOpen) { WhereItWorksSheet(model: model).themed() }
        .sheet(isPresented: $currentBranchOpen) { BranchSheet(model: model, browsing: true).themed() }
        .sheet(isPresented: $branchesOpen) { BranchSheet(model: model).themed() }
    }

    /// The uncommitted files of the folder, under the box where the other notes about sending are: the first sentence is the title, the rest
    /// what to do, and a worktree is one tap away.
    private func uncommittedNotice(_ warning: String) -> some View {
        let parts = splitNotice(warning)
        return UncommittedNotice(title: parts.title, detail: parts.detail, offersWorktree: model.offersWorktree && model.worktree == false, useWorktree: { Task { await model.useWorktree(true) } })
    }

    /// The branch the chosen folder is on: a chip that opens its local branches, like the other controls.
    private var currentBranch: some View {
        Button { currentBranchOpen.toggle() } label: { chip(model.picked ?? model.workspace?.branch ?? Copy.newSessionDetachedHead(), icon: .gitBranch) }
            .buttonStyle(SelectButtonStyle()).accessibilityLabel(Copy.newSessionBranchOfFolder())
    }

    /// A control of the sentence, with the face of every select of the app: an icon if it has one, its value and `SelectChevron` after it. Its
    /// button takes `SelectButtonStyle`.
    private func chip(_ title: String, tint: Color = .primary, icon: AppIcon? = nil) -> some View {
        HStack(spacing: Tokens.Space.s6) {
            if let icon { Glyph(icon, size: 13).foregroundStyle(.secondary).frame(width: 15) }
            Text(title).fontWeight(.medium).foregroundStyle(tint)
            SelectChevron()
        }
        // with the button's 4 pt above and below, as tall as the worktree's name field
        .frame(height: controlHeight - 8)
    }

    /// What sending does, a step each: its badge, what it does in a few words and the sentence that tells it, with the names in monospace and
    /// the full path in the tooltip. The surface and the layout are the closed-session notice's.
    private var sendSteps: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s12) {
            ForEach(model.sendSteps, id: \.parts) { step in
                HStack(spacing: Tokens.Space.s12) {
                    Glyph(step.icon, size: 14, bold: true).foregroundStyle(.white)
                        .frame(width: 30, height: 30)
                        // the accent a little deepened, with a faint rim of light: the badge of the closed-session notice
                        .background {
                            RoundedRectangle(cornerRadius: Tokens.Radius.control).fill(theme.accent.mix(with: .black, by: 0.18))
                                .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.control).strokeBorder(.white.opacity(0.2), lineWidth: 0.5))
                        }
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: Tokens.Space.s1) {
                        Text(step.title).fontWeight(.semibold)
                        step.parts.reduce(Text("")) { text, part in
                            switch part {
                            case .text(let words): Text("\(text)\(Text(words))")
                            case .code(let name): Text("\(text)\(Text(name).monospaced().fontWeight(.medium).foregroundStyle(.primary))")
                            }
                        }
                        .scaledFont(11).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
                        .help(step.help ?? "")
                    }
                    Spacer(minLength: 0)
                }
            }
        }
        .scaledFont(12).padding(Tokens.Space.s12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassSurface(.regular.tint(theme.accent.opacity(0.15)), flat: theme.accent.opacity(0.14), in: RoundedRectangle(cornerRadius: Tokens.Radius.card))
        .accessibilityElement(children: .contain)
    }

    /// The fixed `carrier/` prefix, the name (typed over in place) with ↻, and the branch it starts from.
    @ViewBuilder private var worktreeControls: some View {
        HStack(spacing: Tokens.Space.s8) {
            // the prefix and the name are one word to the eye: no space between them
            HStack(spacing: Tokens.Space.none) {
                Text(worktreeBranchPrefix).foregroundStyle(.secondary)
                TextField(Copy.newSessionNamePlaceholder(), text: $model.worktreeName)
                    .textFieldStyle(.plain).autocorrectionDisabled().fixedSize()
                    .foregroundStyle(nameColor).accessibilityLabel(Copy.newSessionWorktreeName())
            }
            IconButton(icon: .refresh, name: Copy.newSessionSuggestAnother()) { Task { await model.rollName() } }.foregroundStyle(.secondary)
        }
        .font(.callout.monospaced())
        .padding(.horizontal, Tokens.Space.s10).frame(height: controlHeight)
        .controlSurface()
        .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.control).strokeBorder(nameBorder, lineWidth: 1))
        // the name is checked a moment after typing; typing again cancels the check that was waiting
        .task(id: model.worktreeName) { await model.verifyName() }
        Text(Copy.newSessionFrom())
        // the chip wears the colour of the side the worktree is cut from: the remote copy or the local branch
        Button { branchesOpen.toggle() } label: { chip(model.startPoint?.ref ?? Copy.newSessionChooseBranch(), tint: model.startPoint?.side?.tint ?? .primary, icon: model.startPoint?.side?.icon ?? .gitBranch) }
            .buttonStyle(SelectButtonStyle()).accessibilityLabel(Copy.newSessionStartBranch())
            .accessibilityValue(model.startPoint.map { "\(($0.side ?? .local).tabTitle()) \($0.ref)" } ?? Copy.newSessionNoneChosen())
    }

    private var nameColor: Color {
        if case .problem = model.nameState { .red } else { .primary }
    }

    private var nameBorder: Color {
        if case .problem = model.nameState { .red } else { .clear }
    }

    /// The first message and what it runs with: the message box shared with the open session, with the one button for the provider, the
    /// model, the reasoning and the access.
    private var box: some View {
        MessageBox(
            text: $model.text, attachments: $model.files, placeholder: model.hasWorkspace == false ? Copy.newSessionPlaceholderNone() : model.quote == nil ? Copy.newSessionPlaceholderWrite() : Copy.chatReplyPlaceholder(),
            dimmed: model.hasWorkspace == false, canSend: model.canSend, sendHelp: model.canSend ? Copy.newSessionSend() : model.noHostAnswers ? model.noHostNotice : model.noAgentReason ?? Copy.newSessionSendHelp(),
            focus: $boxFocused, commands: model.agentCommands, picked: $model.pickedReferences, quote: $model.quote, folder: model.folder, dictationOwner: "new-session", dictateRequest: dictations, history: { NewSessionPrompts.standard.recent }, uploads: model.uploads, host: model.hostId, folderRefusal: model.folderAttachRefusal, attachNotice: $attachNotice, floating: { floating = $0 }, meter: showsContextUsage ? limitsMeter : nil, send: send
        ) {
            ComposerMenuButton(
                host: model.hostId,
                providers: model.agents.map { ProviderTab(name: $0.name, icon: $0.harness, available: $0.available, note: $0.note()) }, agent: model.agent ?? "",
                options: model.shownOptions,
                emptyNote: model.loadingOptions ? Copy.newSessionReadingOptions() : model.optionsRefusal ?? Copy.newSessionEmptyOptions(),
                chooseAgent: { name in
                    model.agent = name
                    Task { await model.loadOptions() }
                },
                choose: { option, value in model.choose(option: option, value: value) }
            )
        }
    }

    /// The ring of the limits of the account that is chosen, on the usage of the host the session begins on.
    private var limitsMeter: AnyView? {
        guard let agent = model.agent, let connection = HostConnections.shared.connection(for: model.hostId) else { return nil }
        return AnyView(ContextUsageButton(
            context: nil, account: connection.offers?.account(of: agent) ?? agent, store: connection.usage,
            hostName: connection.isLocal ? nil : connection.name, busy: false, local: runsOnLocalModel(model.shownOptions), isNew: true))
    }

    private func send() {
        // the box has put the files and pasted texts into the message by now: what is kept is what was sent
        let message = model.text
        // the host the draft starts on now is the one this start uses, whatever the app looks at by the time it answers
        let host = model.hostId
        Task {
            if let id = await model.send() {
                NewSessionPrompts.standard.remember(message)
                opened(SessionKey(host: host, id: id))
            }
        }
    }
}

private extension View {
    func hiddenUnder(_ floating: CGRect, frame: Binding<CGRect>, animated: Bool) -> some View {
        let hidden = isHalfCovered(frame.wrappedValue, by: floating)
        return onGeometryChange(for: CGRect.self) { $0.frame(in: .named(PromptPane.space)) } action: { frame.wrappedValue = $0 }
            .opacity(hidden ? 0 : 1)
            .animation(animated ? .easeOut(duration: 0.15) : nil, value: hidden)
    }
}

/// The uncommitted files of the folder, as a notice under the box: the first sentence is the title, the rest what to do, and a worktree is one tap away.
struct UncommittedNotice: View {
    let title: String
    let detail: String?
    let offersWorktree: Bool
    let useWorktree: () -> Void

    var body: some View {
        AlertView(.warning, title: title, line: detail, action: offersWorktree ? (Copy.newSessionUseWorktree(), useWorktree) : nil)
    }
}
