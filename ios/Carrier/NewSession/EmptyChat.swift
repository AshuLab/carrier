import CarrierCore
import CarrierUI
import SwiftUI

/// The chat of a new session before its first message: which project it is, the chip of its branch and what sending will do. The message box at its foot is the chat's own (`ChatFooter`), so it stays where it is when the message is sent.
/// The branch and the agent are already chosen the way the Mac chooses them (the project's own, else Settings > Sessions on that server); changing one is optional. Nothing exists on the server until Send.
struct EmptyChat: View {
    let chat: NewChat
    @Bindable var model: NewSessionModel
    @Environment(\.openNewBranch) private var openNewBranch
    /// Try again, tapped or because the server answers again, this many times.
    @State private var tries = 0

    /// What the server is read again for.
    private struct Reading: Equatable {
        let asked: Int
        let tries: Int
    }

    var body: some View {
        ScrollView {
            VStack(spacing: Tokens.Space.s12) {
                if let project = chat.project {
                    ProjectTileView(tile: project.row.tile, side: 52).accessibilityHidden(true)
                } else {
                    ProjectIcon(initials: "", color: ProjectIcon.palette[0], scratch: chat.scratch, side: 52, solid: true).accessibilityHidden(true)
                }
                Text(chat.scratch ? Copy.phoneNewSessionScratchWriteTitle() : Copy.phoneNewSessionWriteTitle(project: chat.name())).scaledFont(20, weight: .bold).multilineTextAlignment(.center)
                Text(model.scratchNote ?? Copy.phoneNewSessionWriteLine()).scaledFont(14).foregroundStyle(.secondary).multilineTextAlignment(.center)
                if let chip = model.branchChip {
                    BoxChip(title: chip.title, label: Copy.newSessionBranchOfFolder(), action: openBranch) { Glyph(.gitBranch, size: 13).foregroundStyle(.secondary) }
                }
                notices.padding(.top, Tokens.Space.s8)
            }
            .padding(.horizontal, Tokens.Space.s20).padding(.vertical, Tokens.Space.s16)
            .frame(maxWidth: .infinity)
        }
        // what is shown is centred while it is short, and starts at the top once it is longer than the screen
        .defaultScrollAnchor(.center)
        .scrollDismissesKeyboard(.interactively)
        .task(id: Reading(asked: model.starts, tries: tries)) { await chat.load() }
        // not when it goes quiet: a read would only take away the notice of a send that just failed
        .onChange(of: model.hostAnswers) { _, answers in if answers { tries += 1 } }
        .onChange(of: model.agents) {
            model.pickAvailableAgent()
            Task { await model.loadOptions() }
        }
    }

    private func openBranch() { openNewBranch(NewBranchRoute(chat: chat)) }

    // MARK: what is said before sending

    @ViewBuilder private var notices: some View {
        VStack(spacing: Tokens.Space.s8) {
            if model.stalled {
                AlertView(.warning, title: Copy.hostStrip(name: model.draftHost.name), action: (Copy.phoneTryAgain(), { tries += 1 }))
            } else if let problem = model.workspaceProblem {
                AlertView(.error, title: Copy.newSessionFolderFailed(), line: problem)
            }
            if let reason = model.noAgentReason { AlertView(.warning, line: reason) }
            if case .problem(let reason) = model.nameState, model.worktree { AlertView(.error, title: Copy.newSessionNameCannotBeUsed(), line: reason, action: (Copy.phoneNewSessionBranchTitle(), openBranch)) }
            if let warning = model.warning {
                let parts = splitNotice(warning)
                AlertView(.warning, title: parts.title, line: parts.detail, action: model.offersWorktree && model.worktree == false ? (Copy.newSessionUseWorktree(), { Task { await model.useWorktree(true) } }) : nil)
            }
            if let note = model.projectNote { AlertView(.info, line: note) }
            if let start = model.startWarning, model.worktree { AlertView(.warning, line: start) }
            ForEach(model.sendSteps, id: \.parts) { step in sendStep(step) }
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

/// A chip of the draft: what the message will be sent with (the branch), a button that opens the choice. `leading` is its mark.
struct BoxChip<Leading: View>: View {
    let title: String
    /// What VoiceOver says: the chip's meaning and its value, which `title` alone does not give.
    let label: String
    let action: () -> Void
    @ViewBuilder let leading: Leading

    var body: some View {
        Button(action: action) {
            HStack(spacing: Tokens.Space.s5) {
                leading
                Text(title).lineLimit(1).truncationMode(.middle)
                Glyph(.chevronDown, size: 9).foregroundStyle(.tertiary)
            }
            .scaledFont(13, weight: .medium)
            .padding(.horizontal, Tokens.Space.s10).frame(height: 32)
            .background(Capsule().fill(Color.primary.opacity(0.08)))
            // 44 pt to the finger
            .padding(.vertical, 6).contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityValue(title)
    }
}
