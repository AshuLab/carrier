import CarrierCore
import CarrierUI
import SwiftUI

/// The second screen of a new session: an empty chat of the project, whose message box carries where it works and which agent as chips. Both are already chosen the way the Mac chooses them (the project's own, else Settings > Sessions on that server);
/// changing one is optional and opens its own view. Nothing exists on the server until Send: it makes the session there, and the list shows it. A refusal says why and keeps what was written.
struct WriteView: View {
    @Bindable var model: NewSessionModel
    /// The project the session starts in; nil for a Scratch session, which has none.
    let project: PickerProject?
    /// The server the session starts on.
    let hostName: String
    /// The host's accounts, which name the agents and mark them.
    let offers: HostOffers?
    /// The server does not answer: the session cannot start.
    let offline: Bool
    let openBranch: () -> Void
    /// The session was made, with its id and the first message it was sent with: the flow closes and the list is where it is.
    let sent: (String, String?) -> Void
    /// The agent sheet is open: the flow owns it so fixture mode can open it with no tapping.
    @Binding var choosingAgent: Bool

    var body: some View {
        ScrollView {
            VStack(spacing: Tokens.Space.s12) {
                if let project {
                    ProjectTileView(tile: project.row.tile, side: 52).accessibilityHidden(true)
                } else {
                    ProjectIcon(initials: "", color: ProjectIcon.palette[0], scratch: true, side: 52, solid: true).accessibilityHidden(true)
                }
                Text(project.map { Copy.phoneNewSessionWriteTitle(project: $0.row.name) } ?? Copy.phoneNewSessionScratchWriteTitle()).scaledFont(20, weight: .bold).multilineTextAlignment(.center)
                Text(model.scratchNote ?? Copy.phoneNewSessionWriteLine()).scaledFont(14).foregroundStyle(.secondary).multilineTextAlignment(.center)
                notices.padding(.top, Tokens.Space.s8)
            }
            .padding(.horizontal, Tokens.Space.s20).padding(.vertical, Tokens.Space.s16)
            .frame(maxWidth: .infinity)
        }
        // what is shown is centred while it is short, and starts at the top once it is longer than the screen
        .defaultScrollAnchor(.center)
        .themedWindowBackground()
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle(project?.row.name ?? Copy.sessionScratch())
        .navigationSubtitle(hostName)
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom, spacing: 0) { box }
        .sheet(isPresented: $choosingAgent) {
            AgentSheet(
                tabs: agentTabs(model.agents, offers: offers), agent: model.agent ?? "", options: model.shownOptions,
                emptyNote: model.loadingOptions ? Copy.newSessionReadingOptions() : Copy.newSessionEmptyOptions(),
                chooseAgent: { name in
                    model.agent = name
                    Task { await model.loadOptions() }
                },
                choose: { option, value in model.choose(option: option, value: value) }
            )
            .themed()
        }
        .task(id: model.starts) {
            await model.load()
            await model.loadOptions()
        }
        .onChange(of: model.agents) {
            model.pickAvailableAgent()
            Task { await model.loadOptions() }
        }
    }

    // MARK: the box

    private var box: some View {
        PhoneMessageBox(
            text: $model.text, placeholder: Copy.phoneMessagePlaceholder(), canSend: model.canSend && offline == false, sending: model.sending, autofocus: true,
            send: { Task { if let id = await model.send() { sent(id, model.takeFirstMessage(of: id)) } } }
        ) {
            if let chip = model.branchChip {
                Button(action: openBranch) {
                    ComposerChip([chip.title]) { Glyph(.gitBranch, size: 13).foregroundStyle(.secondary) }
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Copy.newSessionBranchOfFolder()).accessibilityValue(chip.title)
            }
            agentChip
        }
    }

    private var agentChip: some View {
        let tab = agentTabs(model.agents, offers: offers).first { $0.name == model.agent }
        let title = model.agentChip.isEmpty ? "…" : model.agentChip.joined(separator: " · ")
        return Button { choosingAgent = true } label: {
            ComposerChip([title]) { if let tab { ProviderMark(name: tab.icon, size: 14) } }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Copy.phoneAgentChip()).accessibilityValue(title)
    }

    // MARK: what is said before sending

    @ViewBuilder private var notices: some View {
        VStack(spacing: Tokens.Space.s8) {
            if let problem = model.workspaceProblem { AlertView(.error, title: Copy.newSessionFolderFailed(), line: problem) }
            if let reason = model.noAgentReason { AlertView(.warning, line: reason) }
            if case .problem(let reason) = model.nameState, model.worktree { AlertView(.error, title: Copy.newSessionNameCannotBeUsed(), line: reason, action: (Copy.phoneNewSessionBranchTitle(), openBranch)) }
            if let warning = model.warning {
                let parts = splitNotice(warning)
                AlertView(.warning, title: parts.title, line: parts.detail, action: model.offersWorktree && model.worktree == false ? (Copy.newSessionUseWorktree(), { Task { await model.useWorktree(true) } }) : nil)
            }
            if let note = model.projectNote { AlertView(.info, line: note) }
            if let start = model.startWarning, model.worktree { AlertView(.warning, line: start) }
            ForEach(model.sendSteps, id: \.parts) { step in sendStep(step) }
            if let refusal = model.refusal { AlertView(.error, title: Copy.phoneNewSessionFailed(), line: refusal.shown()) }
        }
        .accessibilityElement(children: .contain)
    }

    /// What sending will do, a line each: the name of the step and the sentence that tells it, with the names in monospace.
    private func sendStep(_ step: SendStep) -> some View {
        HStack(alignment: .top, spacing: Tokens.Space.s10) {
            Glyph(step.icon, size: 14).foregroundStyle(.secondary).frame(width: 20).padding(.top, Tokens.Space.s1).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Tokens.Space.s2) {
                Text(step.title).scaledFont(13, weight: .semibold)
                step.parts.reduce(Text("")) { text, part in
                    switch part {
                    case .text(let words): Text("\(text)\(Text(words))")
                    case .code(let name): Text("\(text)\(Text(name).monospaced().fontWeight(.medium).foregroundStyle(.primary))")
                    }
                }
                .scaledFont(12).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}
