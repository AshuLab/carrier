import AppKit
import CarrierCore
import CarrierUI
import SwiftUI
import UniformTypeIdentifiers

/// The host a project is on, as its page says it: the host's row of the host menu (its name, icon and state), the name of the server in use, and what View host does.
struct ProjectDetailHost {
    let server: ServerRow
    let inUseName: String
    let view: () -> Void

    /// A server added that does not answer: the page shows what it last said, read-only.
    var isDown: Bool { server.tone == .bad && server.record != nil }
}

/// One project's screen (docs/macos/projects.md): its header (icon, name, host, repository, tags), then the groups Location, New sessions, Worktrees and disk, Watching and Remove, all asked
/// of and written to the model of the project's host, which is not always the one in use. `answered` is false when that host has said nothing of the project (it does not answer and there is
/// no last answer): the page is then the banner and the header, made from the list's row.
struct ProjectDetailView: View {
    @Environment(\.pieceTheme) var theme
    let row: ProjectRow
    let model: ProjectsModel
    let host: ProjectDetailHost
    var answered = true
    /// The local engine's state, for the epics a Stop watching would stop (only a server that is this Mac's has them).
    let state: ConnectionState?
    let openActions: () -> Void
    let close: () -> Void
    /// Called with the project's new path after Locate… wrote it, which is the page's place now.
    let moved: (String) -> Void
    @Environment(\.settingsHeaderButtons) var headerButtons
    @State var confirmingRemove = false
    /// A project Carrier made asks first whether its files go too (docs/adr/0040); the question the host's fresh answer, the Trash or the host's own refusal raised, and whether the delete is under way.
    @State var choosingRemove = false
    @State var deletionAsk: DeletionAsk?
    @State var deleting = false
    @State var owner = UUID()
    @State var pickingIcon = false
    @State var newTag = ""
    @State var pointerOnIcon = false
    @State var worktrees: ProjectWorktrees?
    @State var worktreesProblem: String?
    /// What Clean up would take, asked when the page has a finished worktree (Merged or In main); nil while it is not known.
    @State var cleanup: ProjectCleanup?
    @State var confirmingCleanup = false
    /// The worktrees whose Remove is running (or Clean up's), the reason the host refused each one, and what the last Clean up did.
    @State var removing: Set<String> = []
    @State var removeProblems: [String: String] = [:]
    @State var cleanUpNote: String?
    /// The branches the project's folder has, read when the page opens; empty for a folder that is not a git repository, and while the host has not answered.
    @State var branches: [WorkspaceInfo.Branch] = []
    let catalog = ModelCatalog.shared
    /// What Settings > Sessions starts a new session with, which a project left on "Same as everywhere" follows.
    @AppStorage(Preference.chatNewSessionAgent) var everywhereAgent
    @AppStorage(Preference.chatNewSessionModel) var everywhereModel
    @AppStorage(Preference.chatNewSessionEffort) var everywhereEffort
    @AppStorage(Preference.chatNewSessionAccess) var everywhereAccess
    /// The question asked before the Carrier switch goes off.
    @State var confirmingStop = false
    /// The folder browser of a server that is not this Mac, which Locate… opens in place of the folder panel.
    @State var locating: FolderBrowserModel?

    var body: some View {
        let page = ProjectPage(for: row)
        Group {
            banner
            header
            if answered {
                Group {
                    locationGroup
                    newSessionsGroup(page)
                    if page.git { worktreesGroup }
                    watchingGroup
                    removeGroup
                }
                // a host that does not answer shows what it last said and takes no change; the page is dimmed so that is seen
                .opacity(host.isDown ? 0.55 : 1).allowsHitTesting(host.isDown == false)
            }
        }
        .writingToolsBehavior(.disabled)
        // the ellipsis of Remove… is this question
        .alert(Copy.projectsRemoveQuestion(name: row.name), isPresented: $confirmingRemove) {
            Button(Copy.projectsCancel(), role: .cancel) {}
            Button(Copy.projectsRemove(), role: .destructive) { Task { if await model.remove(path: row.path) { close() } } }
        } message: {
            Text(projectRemovalWords())
        }
        .confirmationDialog(Copy.projectsRemoveDialog(name: row.name), isPresented: $choosingRemove, titleVisibility: .visible) {
            Button(Copy.projectsRemoveFromCarrier()) { Task { if await model.remove(path: row.path) { close() } } }
            Button(Copy.projectsAlsoDelete(), role: .destructive) { Task { await model.hostIsHere ? deleteFromDisk(confirmed: false) : deleteFromServer() } }
            Button(Copy.projectsCancel(), role: .cancel) {}
        } message: {
            Text(Copy.projectsRemoveDialogMessage(
                words: projectRemovalWords(),
                delete: model.hostIsHere
                    ? deleteFromDiskWords(worktrees: worktrees?.worktrees.count ?? 0, bytes: model.disk[hostFolder(row.path, home: model.home)]?.bytes)
                    : deleteFromServerWords(host: model.hostName, bytes: model.disk[hostFolder(row.path, home: model.home)]?.bytes)))
        }
        .alert(deletionAsk?.title ?? "", isPresented: Binding(get: { deletionAsk != nil }, set: { if $0 == false { deletionAsk = nil } }), presenting: deletionAsk) { ask in
            Button(ask.canConfirm ? Copy.projectsCancel() : Copy.projectsOk(), role: .cancel) {}
            if ask.canConfirm { Button(Copy.projectsMoveToTrashAnyway(), role: .destructive) { Task { await deleteFromDisk(confirmed: true) } } }
        } message: { ask in
            Text(ask.message)
        }
        .alert(cleanup.flatMap { cleanUpWords($0) }.map { Copy.projectsCleanUpQuestion(words: $0) } ?? Copy.projectsCleanUp(), isPresented: $confirmingCleanup) {
            Button(Copy.projectsCancel(), role: .cancel) {}
            Button(Copy.projectsCleanUp(), role: .destructive) { Task { await runCleanup() } }
        } message: {
            Text(cleanUpQuestionWords)
        }
        .alert(Copy.projectsStopWatchingQuestion(repo: row.repo ?? ""), isPresented: $confirmingStop) {
            Button(Copy.projectsCancel(), role: .cancel) {}
            Button(Copy.projectsStopWatching(), role: .destructive) { setWatching(false) }
        } message: {
            Text(row.repo.map { model.stopWatchingWords(epics: repoEpics($0, snapshot: snapshot)) } ?? "")
        }
        .task(id: row.path) {
            // a fresh figure is asked for and the host measures in the background; the list's follow loop reads it as it lands (a model of a host that is not the one in use has none, so the page does)
            guard answered, ProjectPage(for: row).git else { return }
            await model.refreshDisk(.now, of: [row.path])
            if model !== ProjectsModel.shared { await followMeasuring() }
        }
        .task(id: row.path) {
            guard answered, ProjectPage(for: row).git else { return }
            await loadWorktrees()
        }
        .task(id: row.path) {
            guard answered else { return }
            branches = await model.branches(of: row.path)
        }
        // what the project's host watches is asked when its page opens, so the switch shows it as it is then
        .task(id: row.path) { if answered { await model.refreshWatched() } }
        .sheet(isPresented: Binding(get: { locating != nil }, set: { if $0 == false { locating = nil } })) {
            if let browser = locating {
                FolderBrowserView(
                    model: browser, purpose: .locateProject(name: row.name), hostName: model.hostName, hostIsHere: model.hostIsHere, home: model.home, carrierFolder: model.carrierFolder,
                    choose: { folder in
                        locating = nil
                        let path = row.path
                        Task { if await model.locate(path: path, to: folder) { moved(folder) } }
                    },
                    back: { locating = nil }, cancel: { locating = nil })
                .windowSheetSize(maxWidth: 800)
                .themed()
            }
        }
        .onAppear(perform: publishHeader)
        .onChange(of: row.pinned) { publishHeader() }
        .onChange(of: row.path) { publishHeader() }
        .onChange(of: row.status) { publishHeader() }
        .onChange(of: host.isDown) { publishHeader() }
        .onChange(of: host.server.isChosen) { publishHeader() }
        .onDisappear { headerButtons?.clear(owner) }
    }

    private var snapshot: PanelSnapshot? {
        if case .running(let snapshot)? = state { return snapshot }
        return nil
    }

    /// Asks the project's host to watch the repository or stop; what its engine did with the change, or why it refused, shows on the row.
    func setWatching(_ on: Bool) {
        guard let repo = row.repo else { return }
        Task { await model.setWatching(on, repo: repo) }
    }

    /// The project's new place: this Mac's folder panel for a server that is this Mac, the server's own folders (the folder browser) for any other; the folder goes through the check for folders that cannot be projects before the path is replaced.
    func locate() {
        guard model.hostIsHere else {
            locating = model.folderBrowser(starting: hostFolder(row.path, home: model.home))
            return
        }
        guard let folder = chooseLocatedFolder(of: row.name) else { return }
        let path = row.path
        Task { if await model.locate(path: path, to: folder) { moved(folder) } }
    }

    /// The toolbar's two pills: Pin, which toggles, and New session here, the page's one main action.
    private func publishHeader() {
        let path = row.path, pinned = row.pinned
        let start = newSession
        headerButtons?.set(owner, [
            (
                SettingsHeaderButton(
                    title: pinned ? Copy.projectsPinned() : Copy.projectsPin(), icon: pinned ? .pinFilled : .pin, enabled: host.isDown == false,
                    help: pinned ? Copy.projectsUnpinHelp() : Copy.projectsPinHelp(), active: pinned),
                { Task { await model.setPinned(!pinned, path: path) } }
            ),
            (
                SettingsHeaderButton(title: Copy.projectsNewSessionHere(), icon: .plus, enabled: start.isEnabled, help: start.help() ?? "", primary: true),
                { WindowController.shared.startNewSession(in: path, branch: nil); WindowController.shared.open() }
            ),
        ])
    }

    /// Whether New session here can start one: the app's draft is made on the server in use (`PanelModel.makeNewSession`), so a project of another host waits until that host is the one in use.
    // step 2: `hostInUse` and `inUseName` go when a session can start on the project's own host.
    var newSession: ProjectNewSession {
        ProjectNewSession(row: row, hostName: host.server.title, hostDown: host.isDown, hostInUse: host.server.isChosen, inUseName: host.inUseName)
    }

    /// Reads the measure the host is making of the project until it lands, once a second.
    private func followMeasuring() async {
        let folder = hostFolder(row.path, home: model.home)
        while Task.isCancelled == false, model.measuring.contains(folder) {
            try? await Task.sleep(for: .seconds(1))
            await model.refreshDisk(.read, of: [row.path])
        }
    }

    func addTag() {
        let candidate = newTag
        newTag = ""
        guard addingProjectTag(candidate, to: row.tags) != row.tags else { return }
        let path = row.path
        Task { await model.addTag(candidate, path: path) }
    }

    var iconSummary: String {
        if row.iconImage != nil { return Copy.projectsIconCustom() }
        let color = row.iconColor?.title() ?? Copy.projectsIconAutoColor()
        let mark = row.iconMark.map { projectMarkTitle($0) } ?? Copy.projectsIconInitials()
        return Copy.projectsIconSummary(color: color, mark: mark)
    }

    func chooseImage() {
        pickingIcon = false
        let path = row.path
        DispatchQueue.main.async {
            let panel = NSOpenPanel()
            panel.canChooseFiles = true
            panel.canChooseDirectories = false
            panel.allowsMultipleSelection = false
            panel.allowedContentTypes = [.image]
            panel.prompt = Copy.projectsChoose()
            panel.message = Copy.projectsChooseImageMessage()
            guard panel.runModal() == .OK, let url = panel.url else { return }
            let rasterized = ProjectIconStore.canRead(url) ? nil : rasterizedImage(at: url)
            Task {
                if let rasterized { await model.setIconImage(cgImage: rasterized, path: path) } else { await model.setIconImage(from: url, path: path) }
            }
        }
    }

    private func rasterizedImage(at url: URL) -> CGImage? {
        guard let image = NSImage(contentsOf: url) else { return nil }
        let size = image.size
        guard size.width > 0, size.height > 0 else { return nil }
        let limit = CGFloat(ProjectIconStore.maxPixelSize)
        let scale = min(1, min(limit / size.width, limit / size.height))
        let target = NSSize(width: max(1, (size.width * scale).rounded()), height: max(1, (size.height * scale).rounded()))
        var rect = NSRect(origin: .zero, size: target)
        return image.cgImage(forProposedRect: &rect, context: nil, hints: nil)
    }
}

/// The system's folder panel for the new place of the project `name`, whose folder is gone; nil when the person cancels.
@MainActor func chooseLocatedFolder(of name: String) -> String? {
    let panel = NSOpenPanel()
    panel.canChooseDirectories = true
    panel.canChooseFiles = false
    panel.allowsMultipleSelection = false
    panel.prompt = Copy.projectsLocatePrompt()
    panel.message = Copy.projectsLocateMessage(name: name)
    return panel.runModal() == .OK ? panel.url?.path : nil
}
