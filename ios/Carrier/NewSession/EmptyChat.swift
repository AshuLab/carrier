import CarrierCore
import CarrierUI
import SwiftUI

/// The chat of a new session before its first message: the project's tile and name and one card of where it runs (the server and, for a git folder, the worktree and the branch it starts from), with what
/// there is to say before sending under it. The message box at its foot is the chat's own (`ChatFooter`), so it stays where it is when the message is sent.
/// The branch and the agent are already chosen the way the Mac chooses them (the project's own, else Settings > Sessions on that server); changing one is optional. Nothing exists on the server until Send.
struct EmptyChat: View {
    let chat: NewChat
    @Bindable var model: NewSessionModel
    /// The color the person gave each server, by id.
    let colors: [String: HostColor]
    /// Opens the branch sheet, from the card's rows and from a notice.
    let openBranch: () -> Void
    /// Try again, tapped or because the server answers again, this many times.
    @State private var tries = 0
    /// The height there is for the screen, and the one of what stands under the tile.
    @State private var room: CGFloat = 0
    @State private var needed: CGFloat = 0

    /// What the server is read again for.
    private struct Reading: Equatable {
        let asked: Int
        let tries: Int
    }

    private struct Notice: Identifiable {
        let id: Int
        let variant: AlertVariant
        var title: String?
        var line: String?
        var action: (title: String, run: () -> Void)?
    }

    private static let tileSide: CGFloat = 52
    private static let noticesID = "notices"

    var body: some View {
        let notices = notices
        // with a notice showing, the tile gives its room up when the rest would not fit with it over the keyboard
        let showsTile = notices.isEmpty || needed + Self.tileSide + Tokens.Space.s12 + Tokens.Space.s8 * 2 <= room
        ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: Tokens.Space.s12) {
                    if showsTile { tile }
                    VStack(spacing: Tokens.Space.s12) {
                        Text(chat.name()).scaledFont(20, weight: .bold).multilineTextAlignment(.center).lineLimit(2).truncationMode(.middle)
                        card
                        if notices.isEmpty == false { list(of: notices).id(Self.noticesID) }
                    }
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { needed = $0 }
                }
                .padding(.horizontal, Tokens.Space.s16).padding(.vertical, Tokens.Space.s8)
                .frame(maxWidth: .infinity)
            }
            // what is shown is centred while it is short, and starts at the top once it is longer than the screen
            .defaultScrollAnchor(.center, for: .alignment)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { room = $0 }
            .scrollDismissesKeyboard(.interactively)
            // why a send or a move was refused is brought into view
            .onChange(of: model.refusal) { _, refusal in if refusal != nil { withSmooth { proxy.scrollTo(Self.noticesID, anchor: .bottom) } } }
        }
        .task(id: Reading(asked: model.starts, tries: tries)) { await chat.load() }
        // not when it goes quiet: a read would only take away the notice of a send that just failed
        .onChange(of: model.hostAnswers) { _, answers in if answers { tries += 1 } }
        .onChange(of: model.agents) {
            model.pickAvailableAgent()
            Task { await model.loadOptions() }
        }
    }

    @ViewBuilder private var tile: some View {
        Group {
            if let project = chat.project {
                ProjectTileView(tile: project.row.tile, side: Self.tileSide)
            } else {
                ProjectIcon(initials: "", color: ProjectIcon.palette[0], scratch: chat.scratch, side: Self.tileSide, solid: true)
            }
        }
        .accessibilityHidden(true)
    }

    // MARK: the card

    private var card: some View {
        InsetCard {
            machineRow
            if let place = model.workplace {
                worktreeRow(place)
                startRow(place)
            } else if reading {
                // a git project's rows hold their place while its folder is read
                placeholder(detail: true)
                placeholder(detail: false)
            }
        }
        .disabled(model.sending)
    }

    /// The folder of a git project is still to be read.
    private var reading: Bool {
        model.workspace == nil && model.workspaceProblem == nil && model.stalled == false && chat.project?.row.isGit == true
    }

    /// The server, which a tap changes when there is another to run on: what was written goes with the draft.
    @ViewBuilder private var machineRow: some View {
        let machines = chat.machines
        let name = model.draftHost.name
        let row = CardRow(title: Text(name)) {
            HostGlyph(icon: chat.machineIcon, size: 17).foregroundStyle(colors[model.hostId]?.textColor ?? Color.secondary)
        } trailing: {
            if machines.isEmpty == false { chevron }
        }
        .cardInset()
        if machines.isEmpty {
            row.accessibilityElement(children: .ignore).accessibilityLabel(Copy.sessionsFilterHost()).accessibilityValue(name)
        } else {
            Menu {
                ForEach(machines) { machine in
                    Toggle(isOn: Binding(get: { machine.id == model.hostId }, set: { _ in chat.choose(machine.choice) })) {
                        Text(machine.name)
                        if let path = machine.path { Text(path) }
                    }
                }
            } label: {
                row
            }
            .menuOrder(.fixed)
            .buttonStyle(CardButtonStyle())
            .accessibilityLabel(Copy.sessionsFilterHost()).accessibilityValue(name)
        }
    }

    private func worktreeRow(_ place: Workplace) -> some View {
        Button(action: openBranch) {
            CardRow(title: Text(place.worktree ? Copy.newSessionNewWorktree() : Copy.newSessionCurrentFolder()), detail: Text(place.newBranch ?? Copy.phoneNewSessionWorksInFolder())) {
                Glyph(place.worktree ? .copy : .folder, size: 17)
            } trailing: {
                chevron
            }
            .cardInset()
        }
        .buttonStyle(CardButtonStyle())
    }

    private func startRow(_ place: Workplace) -> some View {
        Button(action: openBranch) {
            CardRow(title: Text(place.from)) {
                Glyph(place.from.hasPrefix("origin/") ? .cloud : .gitBranch, size: 17)
            } trailing: {
                chevron
            }
            .cardInset()
        }
        .buttonStyle(CardButtonStyle())
        .accessibilityLabel(place.worktree ? Copy.phoneNewSessionStartsFrom() : Copy.newSessionBranchOfFolder()).accessibilityValue(place.from)
    }

    private func placeholder(detail: Bool) -> some View {
        CardRow(title: Text(Copy.newSessionNewWorktree()), detail: detail ? Text(Copy.newSessionFetchingBranches()) : nil) {
            Glyph(.gitBranch, size: 17)
        } trailing: {
            chevron
        }
        .cardInset()
        .redacted(reason: .placeholder)
        .accessibilityElement(children: .ignore).accessibilityLabel(Copy.newSessionFetchingBranches())
    }

    private var chevron: some View { Glyph(.chevronRight, size: 13, bold: true).foregroundStyle(.tertiary).accessibilityHidden(true) }

    // MARK: what is said before sending

    private var notices: [Notice] {
        var all: [Notice] = []
        func say(_ variant: AlertVariant, _ title: String? = nil, line: String? = nil, action: (title: String, run: () -> Void)? = nil) {
            all.append(Notice(id: all.count, variant: variant, title: title, line: line, action: action))
        }
        if let refusal = model.refusal { say(.error, refusal.newSessionTitle, line: refusal.shown()) }
        if model.stalled {
            if chat.serverDown == false {
                say(.warning, Copy.hostStrip(name: model.draftHost.name), action: (Copy.phoneTryAgain(), { tries += 1 }))
            }
        } else if let problem = model.workspaceProblem {
            say(.error, Copy.newSessionFolderFailed(), line: problem)
        }
        if let reason = model.noAgentReason { say(.warning, line: reason) }
        if case .problem(let reason) = model.nameState, model.worktree { say(.error, Copy.newSessionNameCannotBeUsed(), line: reason, action: (Copy.phoneNewSessionBranchTitle(), openBranch)) }
        if let warning = model.warning {
            let parts = splitNotice(warning)
            say(.warning, parts.title, line: parts.detail, action: model.offersWorktree && model.worktree == false ? (Copy.newSessionUseWorktree(), { Task { await model.useWorktree(true) } }) : nil)
        }
        if let left = model.leftBehindNote { say(.warning, line: left) }
        if let note = model.projectNote { say(.info, line: note) }
        if let start = model.startWarning, model.worktree { say(.warning, line: start) }
        for step in model.folderSteps { say(.info, step.title, line: step.sentence) }
        return all
    }

    private func list(of notices: [Notice]) -> some View {
        VStack(spacing: Tokens.Space.s8) {
            ForEach(notices) { AlertView($0.variant, title: $0.title, line: $0.line, action: $0.action) }
        }
        .accessibilityElement(children: .contain)
    }
}

extension Refusal {
    /// What a new session's refusal is headed with: the draft that could not move to another server, or the session that could not start.
    var newSessionTitle: String { has("app.draft.filesHeld") ? Copy.phoneNewSessionNotMoved() : Copy.phoneNewSessionFailed() }
}

private extension SendStep {
    var sentence: String {
        parts.map { part in
            switch part {
            case .text(let words): words
            case .code(let name): name
            }
        }.joined()
    }
}
