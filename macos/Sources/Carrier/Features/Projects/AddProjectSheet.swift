import AppKit
import CarrierCore
import CarrierUI
import SwiftUI
import UniformTypeIdentifiers

/// The shared sheet for choosing a folder or project (docs/specs/projects.md, "Add project"): one search/path field, the projects and then
/// the person's repositories that are not projects, a pasted GitHub address or a search over the repositories (cloned with the host, the list showing the clone), drag and drop,
/// keyboard navigation, Open a folder… and New project…, which swaps the sheet for a form (a name and where it is made). Driven by `ProjectSheetMode`:
/// in Settings a choice acts at once; in New session (`newSession` is the draft) a choice only fills its plan, and nothing is cloned or written until the
/// first message is sent.
struct AddProjectSheet: View {
    @Environment(\.pieceTheme) var theme
    let mode: ProjectSheetMode
    let model: ProjectsModel
    var openProject: (String) -> Void = { _ in }
    var newSession: NewSessionModel?
    /// Opens the Health tab of Settings, for the reason `gh` gives when it blocks the repositories.
    var openHealth: () -> Void = {}

    @Environment(\.dismiss) var dismiss
    @State var query = ""
    @State var highlightedId: String?
    /// The row under the pointer: it shows its destination line like the chosen one, but is not chosen, so Return does not follow it.
    @State var hoveredId: String?
    @State var problem: String?
    @State private var dropping = false
    /// The sessions the host lists, active and archived, for when a session last worked in each project.
    @State var sessions: [SessionRow] = []
    @State var github = ProjectSheetGithub(defaultParent: "")
    @State var checkTask: Task<Void, Never>?
    @State var capabilities: Set<Capability> = []
    /// True while the person's repositories are being read from GitHub.
    @State var loadingRepos = false
    @State var creating = false
    /// Set while the sheet shows the folder browser instead of the list or the New project… form.
    @State var browsing: FolderBrowsing?
    @State var form = NewProjectForm(defaultParent: "")
    /// What the host's listing says of the name typed in the New project… form.
    @State var nameCheck: NewProjectNameCheck = .idle
    @State var making = false
    /// Counts the times the host in use changed, so the sheet reads the new one again.
    @State var hostEpoch = 0
    @State var hostMenuOpen = false
    /// Whether the list shows the projects of every host (the default) or only the one the sheet acts on.
    @State var showAll = true
    /// What the other hosts said of their projects, by host id.
    @State var others: [String: OtherHost] = [:]
    @State var addingHost = false
    @FocusState private var fieldFocused: Bool
    @FocusState var nameFocused: Bool
    /// The listed row Tab has reached: it becomes the chosen one, so its destination line opens and stays while Tab goes on to Change….
    @FocusState var focusedRowId: String?

    /// The projects folder of the host the app is connected to: the draft's when it has read it, else the model's.
    var defaultParent: String {
        guard let newSession, newSession.projectsPath.isEmpty == false else { return model.projectsPath }
        return newSession.projectsPath
    }

    private var state: ProjectSheetState {
        var known = github
        known.defaultParent = defaultParent
        let projects = projectsWithUnpushed(projectsWithDisk(projectsWithLastActive(model.rows, sessions: sessions, home: model.home), figures: model.disk, home: model.home), folders: model.unpushed, home: model.home)
        let own = projectSheetState(mode: mode, query: query, projects: projects, github: known, home: model.home)
        return showAll ? own.appending(otherSections) : own
    }

    var body: some View {
        Group {
            if let browsing { browser(browsing) } else if creating { newProjectForm } else { chooser }
        }
        .windowSheetSize(maxWidth: 800)
        .sheet(isPresented: $addingHost) {
            AddRemoteHostSheet { addedHost() }.themed()
        }
        // read once for the sheet and again when the host in use changes: New project… and the folder browser swap the chooser out, and what was read stays
        .task(id: hostEpoch) {
            await RemoteHostsModel.shared.refresh(ServerRegistry.shared.choices.compactMap { if case .remote(let record) = $0 { record } else { nil } })
            let host = SessionsClient()
            async let ready: Void = model.refresh()
            async let othersRead: Void = loadOtherHosts()
            if hostEpoch > 0 { await newSession?.load() } else { await newSession?.openPicker() }
            await ready
            // the worktrees are read apart, one project after another, and a row says what asks for the person when its project's are
            async let unpushed: Void = model.refreshUnpushed()
            let active = (try? await host.list(archived: false)) ?? []
            let archived = (try? await host.list(archived: true)) ?? []
            sessions = sessionRows(active + archived)
            await loadRepositories(host)
            await unpushed
            await othersRead
        }
    }

    private var chooser: some View {
        let current = state
        return ScrollViewReader { proxy in
            VStack(spacing: Tokens.Space.none) {
                VStack(alignment: .leading, spacing: Tokens.Space.s14) {
                    header
                    HStack(spacing: Tokens.Space.s10) {
                        TextField("", text: $query, prompt: Text(mode.fieldPlaceholder()))
                            .settingsField(icon: .search, focused: $fieldFocused)
                            .autocorrectionDisabled()
                            .writingToolsBehavior(.disabled)
                            .accessibilityLabel(mode.title())
                            .onSubmit {
                                if let item = highlightedOrFirst(in: current) {
                                    activate(item)
                                }
                            }
                            .onKeyPress(.downArrow) { move(1, in: current, proxy: proxy) }
                            .onKeyPress(.upArrow) { move(-1, in: current, proxy: proxy) }
                            .onKeyPress(.escape) {
                                dismiss()
                                return .handled
                            }
                        hostChip
                    }
                    // the menu floats over the rows that follow
                    .zIndex(1)
                    if loadingRepos {
                        HStack(spacing: Tokens.Space.s6) {
                            ProgressView().controlSize(.small)
                            Text(Copy.projectsSheetLoadingRepos()).scaledFont(12).foregroundStyle(.secondary)
                        }
                        .accessibilityElement(children: .combine)
                    }
                    if let problem {
                        ProblemLine(text: problem)
                    } else if let notice = current.notice {
                        ProblemLine(text: notice, announces: false)
                    } else if let hostProblem = model.hostProblem {
                        // the server could not be read: the list is what it last said
                        ProblemLine(text: hostProblem, announces: false)
                    }
                    if let gh = newSession?.ghState, gh.blocks {
                        if model.hostIsHere {
                            HealthFixButton(tool: .gh, state: gh)
                            Button(Copy.projectsOpenHealth()) {
                                dismiss()
                                openHealth()
                            }
                            .buttonStyle(.link).scaledFont(12)
                        } else {
                            // the command and Health are of this Mac: another server's gh is signed in on that server
                            Text(Copy.projectsGhOnHost(host: ServerRegistry.shared.active.displayName())).scaledFont(12).foregroundStyle(.secondary)
                        }
                    }
                }
                .padding(.horizontal, Tokens.Space.s24)
                .padding(.top, Tokens.Space.s22)
                .padding(.bottom, Tokens.Space.s16)

                SettingsDivider()

                resultsList(current)

                SettingsDivider()

                footer
            }
            .overlay { if dropping { dropVeil } }
            // a folder dragged from Finder is a folder of this Mac: only the server that is this Mac can use it
            .onDrop(of: model.hostIsHere ? [.fileURL] : [], isTargeted: $dropping) { handleDrop($0) }
            .onAppear {
                fieldFocused = true
                highlightedId = current.firstResult?.id
            }
            .onChange(of: focusedRowId) { _, id in
                if let id { highlightedId = id }
            }
            .onChange(of: query) {
                problem = nil
                highlightedId = state.firstResult?.id
                checkPastedRepository()
            }
            .onChange(of: current.items.map(\.id)) { _, ids in
                if let currentId = highlightedId, ids.contains(currentId) { return }
                highlightedId = ids.first
            }
            .onKeyPress(.downArrow) { move(1, in: current, proxy: proxy) }
            .onKeyPress(.upArrow) { move(-1, in: current, proxy: proxy) }
            .onKeyPress(.escape) {
                dismiss()
                return .handled
            }
        }
    }

    // MARK: Header & Footer

    private var header: some View {
        HStack(spacing: Tokens.Space.s12) {
            Glyph(.folderPlus, size: 16).foregroundStyle(.tint)
                .frame(width: 36, height: 36)
                .background(RoundedRectangle(cornerRadius: Tokens.Radius.control).fill(.tint.opacity(0.16)))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Tokens.Space.s2) {
                Text(mode.title()).scaledFont(16, weight: .semibold)
                Text(mode.subtitle()).scaledFont(12).foregroundStyle(.secondary)
            }
        }
    }

    private var footer: some View {
        HStack(spacing: Tokens.Space.s12) {
            Button { browse(.openFolder(mode)) } label: {
                Label(Copy.projectsOpenFolder(), icon: .folderPlus).labelStyle(.titleAndIcon)
            }
            .buttonStyle(SecondaryCapsuleButtonStyle())
            .keyboardShortcut("o", modifiers: .command)
            .help(Copy.projectsOpenFolderHelp())
            if mode.actsAtOnce || newSession?.hostCreates == true {
                Button(Copy.projectsNewProjectEllipsis()) {
                    form = NewProjectForm(defaultParent: defaultParent)
                    nameCheck = .idle
                    problem = nil
                    creating = true
                }
                .buttonStyle(SecondaryCapsuleButtonStyle())
                .help(mode.actsAtOnce ? Copy.projectsNewProjectHelpSettings() : Copy.projectsNewProjectHelpNewSession())
            }
            Spacer(minLength: 8)
            Button(Copy.projectsCancel()) { dismiss() }
                .buttonStyle(SecondaryCapsuleButtonStyle())
                .keyboardShortcut(.cancelAction)
        }
        .padding(.horizontal, Tokens.Space.s20)
        .padding(.vertical, Tokens.Space.s12)
    }

    // MARK: Actions & Keyboard

    private func highlightedOrFirst(in current: ProjectSheetState) -> ProjectSheetResult? {
        if let highlightedId, let found = current.items.first(where: { $0.id == highlightedId }) {
            return found
        }
        return current.firstResult
    }

    private func move(_ step: Int, in current: ProjectSheetState, proxy: ScrollViewProxy) -> KeyPress.Result {
        let ids = current.items.map(\.id)
        guard ids.isEmpty == false else { return .ignored }
        let index = highlightedId.flatMap(ids.firstIndex(of:))
        let next = index.map { min(max($0 + step, 0), ids.count - 1) } ?? (step > 0 ? 0 : ids.count - 1)
        highlightedId = ids[next]
        proxy.scrollTo(ids[next])
        return .handled
    }

    func activate(_ item: ProjectSheetResult) {
        guard item.isEnabled else { return }
        if item.host != nil {
            openOnOtherHost(item)
            return
        }
        if item.isMissing {
            locate(item)
            return
        }
        if let newSession {
            dismiss()
            Task { await newSession.choose(item) }
            return
        }
        switch item.kind {
        case .addPath(let path):
            addFolder(path)
        case .existingProject(let project):
            dismiss()
            openProject(project.path)
        case .cloneRepo(let repo, let parent):
            clone(repo, into: parent)
        }
    }

    /// Points the project whose folder is gone at the folder the person chooses, as its page's Locate… does; the row follows the file.
    private func locate(_ item: ProjectSheetResult) {
        guard let folder = chooseLocatedFolder(of: item.title) else { return }
        problem = nil
        Task { if await model.locate(path: item.path, to: folder) == false { problem = model.failure } }
    }

    func addFolder(_ path: String) {
        problem = nil
        if let newSession {
            dismiss()
            Task { await newSession.choose(folder: path) }
            return
        }
        Task {
            switch await model.add(folder: path) {
            case .added(let addedPath), .existing(let addedPath):
                dismiss()
                openProject(addedPath)
            case nil:
                problem = model.failure ?? model.problems.first?.text() ?? Copy.projectsDropCannotAdd()
            }
        }
    }

    private func handleDrop(_ providers: [NSItemProvider]) -> Bool {
        let fileProviders = providers.filter { $0.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) }
        guard fileProviders.isEmpty == false else { return false }
        let total = fileProviders.count
        var loaded: [Int: URL] = [:]
        var remaining = total
        let lock = NSLock()
        for (index, provider) in fileProviders.enumerated() {
            _ = provider.loadObject(ofClass: URL.self) { url, _ in
                let collected: [URL]? = lock.withLock {
                    if let url { loaded[index] = url }
                    remaining -= 1
                    guard remaining == 0 else { return nil }
                    return (0..<total).compactMap { loaded[$0] }
                }
                guard let urls = collected else { return }
                Task { @MainActor in
                    applyDrop(urls.map(\.path))
                }
            }
        }
        return true
    }

    private func applyDrop(_ paths: [String]) {
        problem = nil
        if newSession != nil, let first = paths.first {
            addFolder(first)
            return
        }
        Task {
            let outcome = await applyDroppedProjectPaths(paths, home: model.home) { path in
                let result = await model.add(folder: path)
                return (result, model.failure ?? model.problems.first?.text())
            }
            switch outcome {
            case .open(let path):
                dismiss()
                openProject(path)
            case .addedMultiple:
                dismiss()
            case .refused(let message):
                problem = message
            }
        }
    }
}
