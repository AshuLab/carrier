import CarrierCore
import CarrierUI
import SwiftUI

/// A new session, as a sheet over the sessions' list: the project first (`ProjectPickerView`), then the first message with its chips (`WriteView`), and the branch from its chip (`BranchView`). The draft is made when a project is picked and dropped when the person
/// comes back to the projects, so another project starts clean; the one server it is on is the project's. Sending closes the sheet, and the list shows the new session when its server says it changed.
struct NewSessionFlow: View {
    let servers: PhoneServers
    @Environment(\.dismiss) private var dismiss
    @State private var picker: NewSessionPicker
    @State private var path: [Step] = []
    @State private var draft: NewSessionModel?
    @State private var project: PickerProject?
    @State private var agentSheet = false

    enum Step: Hashable { case write, branch }

    init(servers: PhoneServers) {
        self.servers = servers
        _picker = State(initialValue: NewSessionPicker(connections: servers.connections))
    }

    var body: some View {
        NavigationStack(path: $path) {
            ProjectPickerView(picker: picker, colors: servers.hostColors, pick: open, close: { dismiss() })
                .navigationDestination(for: Step.self) { step in
                    if let draft, let project {
                        switch step {
                        case .write:
                            WriteView(model: draft, project: project, offers: servers.connections.connection(for: project.host)?.offers, openBranch: { path.append(.branch) }, sent: { dismiss() }, choosingAgent: $agentSheet)
                        case .branch:
                            BranchView(model: draft)
                        }
                    }
                }
        }
        // back on the projects: nothing was made, so the draft is only dropped
        .onChange(of: path.isEmpty) { _, none in if none { draft = nil } }
        .onDisappear { picker.stop() }
        .task { await playFixture() }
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
            if await made.send() != nil { dismiss() }
        }
    }

    private func open(_ picked: PickerProject) {
        guard let made = picker.draft(for: picked) else { return }
        (project, draft) = (picked, made)
        path = [.write]
    }
}
