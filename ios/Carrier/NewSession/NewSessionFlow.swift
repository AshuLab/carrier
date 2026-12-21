import CarrierCore
import CarrierUI
import SwiftUI

/// A new session, as a sheet over the sessions' list: the project first (`ProjectPickerView`), then the first message with its chips (`WriteView`), and the branch from its chip (`BranchView`). The draft is made when a project is picked and dropped when the person
/// comes back to the projects, so another project starts clean; the one server it is on is the project's. A Scratch session is picked on the first screen too, a project can come in already chosen, with the picker under the write screen, and from a host's page (`only`) the picker offers that host alone. Sending closes the sheet, and the list shows the new session when its server says it changed.
struct NewSessionFlow: View {
    let servers: PhoneServers
    /// A cancelled preparation gave its plan back: the flow opens on the write screen of that project with the message and the choices of the plan, as the Mac's draft takes it back.
    let restoring: (host: String, plan: SessionPlan)?
    /// The menu of a session's `…`: the flow opens on the write screen of its project, with a worktree cut from its branch when it has one (the Mac's "New session on <branch>").
    let starting: (host: String, base: String, branch: String?)?
    /// The flow waits for the project of the plan to be found.
    @State private var resuming: Bool
    @Environment(\.dismiss) private var dismiss
    @State private var picker: NewSessionPicker
    @State private var path: [Step] = []
    @State private var draft: NewSessionModel?
    @State private var project: PickerProject?
    @State private var agentSheet = false
    /// The sheet opens at part of the screen, on the projects; a screen past them takes it whole.
    @State private var detent: PresentationDetent
    /// It opens on the write screen: there is no half height to show.
    private let direct: Bool

    private static let part = PresentationDetent.fraction(0.66)

    enum Step: Hashable { case write, branch }

    init(servers: PhoneServers, restoring: (host: String, plan: SessionPlan)? = nil, starting: (host: String, base: String, branch: String?)? = nil, only: String? = nil, sharing: NewSessionPicker? = nil) {
        self.servers = servers
        self.restoring = restoring
        self.starting = starting
        _resuming = State(initialValue: restoring?.plan.folder != nil || starting != nil)
        direct = restoring?.plan.folder != nil || starting != nil
        _detent = State(initialValue: direct ? .large : Self.part)
        let picker = NewSessionPicker(connections: servers.connections, only: only, sharing: sharing)
        // a plan with no folder (a repository, a new project) has no project to open: the person picks one, and the message goes with it
        if let plan = restoring?.plan, plan.folder == nil { picker.keep(plan.text) }
        _picker = State(initialValue: picker)
    }

    var body: some View {
        NavigationStack(path: $path) {
            ProjectPickerView(picker: picker, colors: servers.hostColors, expanded: Binding(get: { detent == .large }, set: { if $0 { detent = .large } }), pick: { open($0) }, scratch: { startScratch(on: $0) }, close: { dismiss() })
                .navigationDestination(for: Step.self) { step in
                    if let draft {
                        switch step {
                        case .write:
                            WriteView(model: draft, project: project, hostName: project?.hostName ?? servers.connections.connection(for: draft.hostId)?.name ?? "", offers: servers.connections.connection(for: draft.hostId)?.offers, openBranch: { path.append(.branch) }, sent: { id, first in
                                servers.keepFirstMessage(first, of: SessionKey(host: draft.hostId, id: id))
                                dismiss()
                            }, choosingAgent: $agentSheet)
                        case .branch:
                            BranchView(model: draft)
                        }
                    }
                }
        }
        // back on the projects: nothing was made, so the draft is only dropped, and what was written waits for the project picked next
        .onChange(of: path.isEmpty) { _, none in
            if none == false { detent = .large }
            guard none, let draft else { return }
            picker.keep(draft.text)
            self.draft = nil
        }
        // the project of the plan is found as the picker reads the servers: until then nothing is drawn but the wait
        .overlay { if resuming, draft == nil { ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity).background(Color(.systemBackground)) } }
        .presentationDetents(path.isEmpty && direct == false ? [Self.part, .large] : [.large], selection: $detent)
        .presentationDragIndicator(.visible)
        .onDisappear { picker.stop() }
        .task { await playFixture() }
        .task { await resume() }
        .task { await begin() }
    }

    /// Fixture mode's `--fixture-new ...`: walks the flow to the screen asked for, and writes and sends, as a person would, so each screen can be looked at with no tapping.
    private func playFixture() async {
        let script = servers.script
        guard servers.fixtureMode, let step = script.newSession, step != "picker" else { return }
        // the fixture servers connect a moment after launch; the picker reads them as they do
        func find() -> PickerProject? { picker.sections.flatMap(\.projects).first(where: { $0.row.name == (script.project ?? "carrier") }) }
        for _ in 0..<100 where find() == nil && Task.isCancelled == false { try? await Task.sleep(for: .milliseconds(100)) }
        guard let found = find() else { return }
        open(found)
        guard let made = draft else { return }
        // the write screen loads the draft; what the script does waits for it
        while made.workspace == nil, Task.isCancelled == false { try? await Task.sleep(for: .milliseconds(50)) }
        if script.worktree { await made.useWorktree(true) }
        if let text = script.text { made.text = text }
        switch step {
        case "branch": path.append(.branch)
        case "agent": agentSheet = true
        default: break
        }
        if script.send {
            try? await Task.sleep(for: .milliseconds(500))
            if let id = await made.send() {
                servers.keepFirstMessage(made.takeFirstMessage(of: id), of: SessionKey(host: found.host, id: id))
                dismiss()
            }
        }
    }

    /// Opens the write screen of the plan's project, with the plan's message in the draft; a project the servers do not list any more (or none that answers) leaves the picker, with nothing lost to the person but the choice.
    private func resume() async {
        guard let (host, plan) = restoring, let folder = plan.folder else { return }
        func find() -> PickerProject? { picker.sections.flatMap(\.projects).first { $0.host == host && $0.row.path == folder } }
        for _ in 0..<100 where find() == nil && Task.isCancelled == false { try? await Task.sleep(for: .milliseconds(100)) }
        guard let found = find() else {
            // the project is gone or did not answer in time: the picker, with the message kept for the one picked
            picker.keep(plan.text)
            return resuming = false
        }
        open(found, plan: plan)
    }

    /// Opens the write screen of the project the menu named, with the branch: a project the servers do not list (or that did not answer in time) leaves the picker.
    private func begin() async {
        guard let (host, base, branch) = starting else { return }
        func find() -> PickerProject? { picker.sections.flatMap(\.projects).first { $0.host == host && $0.row.path == base } }
        for _ in 0..<100 where find() == nil && Task.isCancelled == false { try? await Task.sleep(for: .milliseconds(100)) }
        guard let found = find() else { return resuming = false }
        open(found)
        draft?.start(in: base, host: host, branch: branch)
    }

    /// Opens the write screen of a Scratch session on the server the picker's row named; a server that cannot start one leaves the picker.
    private func startScratch(on host: String) {
        guard let made = picker.scratchDraft(on: host) else { return }
        (project, draft) = (nil, made)
        path = [.write]
    }

    private func open(_ picked: PickerProject, plan: SessionPlan? = nil) {
        guard let made = picker.draft(for: picked) else { return }
        if let plan { made.restore(plan) }
        (project, draft) = (picked, made)
        path = [.write]
    }
}
