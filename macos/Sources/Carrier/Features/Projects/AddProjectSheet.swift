import CarrierCore
import CarrierUI
import SwiftUI
import UniformTypeIdentifiers

/// The shared sheet for choosing a folder or project (docs/macos/projects.md): one search/path field, a strip with Scratch, Open a folder… and New project…, the projects and then
/// the person's repositories that are not projects, a pasted GitHub address or a search over the repositories, drag and drop and keyboard navigation. Open a folder… and New project…
/// are deeper screens of the same frame (`PickerFrame`, `ProjectSheetScreen`; what each puts in it is in `AddProjectScreens`). Driven by `ProjectSheetMode`: in Settings (Add project, which is This Mac's) a choice acts at once; in New session
/// (`newSession` is the draft) a choice only fills its plan, and nothing is cloned or written until the first message is sent, on the host the draft starts on (`projectSheetHosts`).
struct AddProjectSheet: View {
    @Environment(\.pieceTheme) var theme
    let mode: ProjectSheetMode
    var openProject: (String) -> Void = { _ in }
    var newSession: NewSessionModel?

    @Environment(\.dismiss) var dismiss
    @State var query = ""
    @State var highlightedId: String?
    /// Whether the person has moved the highlight: until then it follows the state's default when the acting host's projects first arrive.
    @State var moved = false
    /// What the button of the strip under the pointer does, for the line at the foot.
    @State var hint: String?
    @State var problem: String?
    @State var dropping = false
    /// The sessions each host listed when the sheet opened, for when a session last worked in each project: taken once, so the rows do not reorder under the person.
    @State var sessions = AllSessions.shared.rowsByHost()
    /// What the sheet found out about a pasted repository and the folders chosen for a clone; the repositories themselves are the model's (`state`).
    @State var github = ProjectSheetGithub(defaultParent: "")
    @State var checkTask: Task<Void, Never>?
    /// Whether the repositories have been asked for, so an empty list before that is not "no repositories".
    @State var repositoriesAsked = false
    @State var allRepositories = false
    /// The screen the sheet is on, and those still going out.
    @State var screens = PushTrail(ProjectSheetScreen.list)
    /// Counts the times New project… was opened, so a form opened again has its name checked again.
    @State var formOpenings = 0
    @State var form = NewProjectForm(defaultParent: "")
    /// What the host's listing says of the name typed in the New project… form.
    @State var nameCheck: NewProjectNameCheck = .idle
    @State var making = false
    /// Counts the times the draft's host was changed in the sheet, so the sheet reads the new one again.
    @State var hostEpoch = 0
    /// Whether the list shows the projects of every host (the default) or only the one the sheet acts on.
    @State var showAll = true
    /// What the other hosts said of their projects, by host id.
    @State var others: [String: OtherHost] = [:]
    @State var addingHost = false
    /// The one field of the head, on every screen.
    @FocusState var fieldFocused: Bool

    /// The projects of the host the sheet acts on: This Mac's in Add project, the draft's host's in New session.
    var model: ProjectsModel { mode == .settings ? ProjectsModel.thisMac : (newSession?.projects ?? ProjectsModel.thisMac) }

    /// The projects folder of the host the sheet acts on: the draft's when it has read it, else the model's.
    var defaultParent: String {
        guard let newSession, newSession.projectsPath.isEmpty == false else { return model.projectsPath }
        return newSession.projectsPath
    }

    var loadingRepos: Bool { model.repositoriesLoading || (repositoriesAsked == false && model.repositories.isEmpty) }

    var state: ProjectSheetState {
        var known = github
        known.defaultParent = defaultParent
        known.repos = model.repositories
        known.loading = loadingRepos
        known.listingProblem = model.repositoriesProblem
        let listed = hosts.listed
        let read = listed.compactMap { id in
            others[id].flatMap { $0.problem == nil ? ProjectSheetHost(id: id, name: hostName(id), home: $0.home, projects: $0.rows) : nil }
        }
        return projectSheetState(
            mode: mode, query: query, projects: model.sheetRows(sessions: sessions[actingHost] ?? []), github: known, home: model.home,
            hostName: listed.isEmpty ? nil : hostName(nil), others: read, current: newSession?.folder, allRepositories: allRepositories,
            projectsKnown: projectSheetKnowsProjects([model.loaded ? model.hostReadProblem == nil : nil] + listed.map { others[$0].map { $0.problem == nil } }),
            offersScratch: newSession?.offersScratch ?? false)
    }

    var body: some View {
        let current = state
        // the reader is around the whole frame: ↑ and ↓ in the field, which is the frame's, scroll the list
        ScrollViewReader { proxy in
            PickerFrame(
                trail: $screens,
                title: screenTitle,
                back: screens.current.parent == nil ? nil : (Copy.projectsBack(), goBack),
                field: field(proxy),
                escape: escape,
                cancel: (Copy.projectsCancel(), { dismiss() }),
                primary: primary
            ) {
                if screens.current == .list { hostSelect } else { place }
            } strip: { screen, isCurrent in
                switch screen {
                case .list: strip(current, isCurrent: isCurrent)
                case .newProject: destination
                case .folders(let browsing): FolderBrowserStrip(model: browsing.model, isCurrent: isCurrent)
                }
            } content: { screen, _ in
                switch screen {
                case .list: list(current, proxy: proxy)
                case .newProject: newProjectBody
                case .folders(let browsing): FolderBrowserFolders(model: browsing.model, purpose: browsing.purpose) { choose(browsing) }
                }
            } footer: {
                switch screens.current {
                case .list: footer(current)
                case .newProject: newProjectStatus
                case .folders(let browsing): folderStatus(browsing)
                }
            }
            .overlay { if dropping { dropVeil } }
            // a folder dragged from Finder is a folder of this Mac: only the server that is this Mac can use it
            .onDrop(of: screens.current == .list && model.hostIsHere ? [.fileURL] : [], isTargeted: $dropping) { handleDrop($0) }
            .onKeyPress(.downArrow) { screens.current == .list ? move(1, proxy: proxy) : .ignored }
            .onKeyPress(.upArrow) { screens.current == .list ? move(-1, proxy: proxy) : .ignored }
        }
        .windowSheetSize(maxWidth: 800)
        .sheet(isPresented: $addingHost) {
            AddRemoteHostSheet { addedHost() }.themed()
        }
        // read once for the sheet and again when the draft's host is changed in it: what was read stays while another screen is up
        .task(id: hostEpoch) {
            // the model is the acting host's: This Mac's in Add project, so nothing here asks another host (the draft reloads itself when its host changes)
            async let ready: Void = model.refresh()
            async let othersRead: Void = loadOtherHosts()
            async let repositories: Void = readRepositories()
            await newSession?.openPicker()
            await ready
            // the worktrees are read apart, one project after another, and a row says what asks for the person when its project's are
            await model.refreshUnpushed()
            await othersRead
            await repositories
        }
    }

    private func list(_ current: ProjectSheetState, proxy: ScrollViewProxy) -> some View {
        resultsList(current)
            .onAppear {
                fieldFocused = true
                // back from the folder browser or the form, the chosen row is still the one (its Change… was what the person went to)
                if highlightedId.map(current.stops.contains) != true { highlightedId = current.defaultResult?.id }
                // after the field has the keyboard: a scroll while it is being given to it keeps it from arriving
                if let id = highlightedId { Task { proxy.scrollTo(id) } }
            }
            .onChange(of: query) {
                problem = nil
                moved = false
                highlightedId = state.defaultResult?.id
                checkPastedRepository()
            }
            // what arrives late never moves the chosen row under the person: it stays while it is listed
            .onChange(of: current.stops) { _, stops in
                if let highlightedId, stops.contains(highlightedId) { return }
                highlightedId = state.defaultResult?.id
            }
            // until the acting host's projects are first read there is nothing to choose among yet (the draft's folder is one of them)
            .onChange(of: model.loaded) {
                if moved == false { highlightedId = state.defaultResult?.id }
            }
    }

    // MARK: Strip & Footer

    @ViewBuilder private func strip(_ current: ProjectSheetState, isCurrent: Bool) -> some View {
        if current.offersScratch {
            stripButton(Copy.sessionScratch(), icon: .pencil, help: Copy.newSessionScratchNote()) {
                newSession?.chooseScratch()
                dismiss()
            }
        }
        stripButton(Copy.projectsOpenFolder(), icon: .folder, keys: "⌘O", help: Copy.projectsOpenFolderHelp()) { browse(.openFolder(mode)) }
            // a list that is going out takes no key
            .keyboardShortcut(isCurrent ? KeyboardShortcut("o", modifiers: .command) : nil)
        stripButton(Copy.projectsNewProjectEllipsis(), icon: .folderPlus, help: mode.actsAtOnce ? Copy.projectsNewProjectHelpSettings() : Copy.projectsNewProjectHelpNewSession()) {
            startNewProject("")
        }
    }

    private func stripButton(_ title: String, icon: AppIcon, keys: String? = nil, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: Tokens.Space.s6) {
                Glyph(icon, size: 12)
                Text(title).lineLimit(1)
                if let keys { Text(verbatim: keys).scaledFont(11).foregroundStyle(.tertiary) }
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(CarrierButtonStyle(size: .regular))
        .onHover { inside in
            if inside { hint = help } else if hint == help { hint = nil }
        }
        .accessibilityHint(help)
    }

    /// What the chosen row would do, with its Change… for where a clone goes; what an action ran into takes its place.
    @ViewBuilder private func footer(_ current: ProjectSheetState) -> some View {
        let item = current.items.first { $0.id == highlightedId }
        if let problem {
            PickerStatus(text: problem, problem: true, announces: true)
        } else {
            PickerStatus(text: hint ?? item?.status ?? "", problem: hint == nil && (item?.problem != nil || item?.isMissing == true))
        }
        if let item, item.problem == nil, let destination = item.destination, destination.canChoose, case .cloneRepo(let repo, _) = item.kind {
            Button(Copy.projectsChange()) { browse(.cloneParent(repo: repo), from: destination.parent) }
                .buttonStyle(CarrierButtonStyle())
                .help(destination.parent + "/" + repo)
                .accessibilityLabel(Copy.projectsCloneChooseWhere(repo: repo))
        }
        if mode.actsAtOnce == false {
            Text(Copy.projectsSheetNothingUntilSend()).scaledFont(11).foregroundStyle(.tertiary).fixedSize()
        }
    }

    // MARK: Keyboard

    // `state` is asked for here and not handed over: the field keeps the closure it was first given, with what was listed then

    func move(_ step: Int, proxy: ScrollViewProxy) -> KeyPress.Result {
        let stops = state.stops
        guard stops.isEmpty == false else { return .ignored }
        let index = highlightedId.flatMap(stops.firstIndex(of:))
        let next = index.map { min(max($0 + step, 0), stops.count - 1) } ?? (step > 0 ? 0 : stops.count - 1)
        (highlightedId, moved, hint, problem) = (stops[next], true, nil, nil)
        proxy.scrollTo(stops[next])
        return .handled
    }

    /// Return on the list: the chosen row, or what the empty list offers first.
    func submit() {
        let current = state
        if highlightedId == ProjectSheetState.showAllStop {
            showAllRepositories()
        } else if let item = current.items.first(where: { $0.id == highlightedId }) ?? current.defaultResult {
            activate(item)
        } else {
            switch current.empty {
            case .nothing: browse(.openFolder(mode))
            case .noMatch(let name?): startNewProject(name)
            case .noMatch: query = ""
            case .noProjects, nil: break
            }
        }
    }
}
