import CarrierCore
import CarrierUI
import SwiftUI
import UniformTypeIdentifiers

/// The shared sheet for choosing a folder or project (docs/macos/projects.md): one search/path field, a strip with Scratch, Open a folder… and New project…, the projects and then
/// the person's repositories that are not projects, a pasted GitHub address or a search over the repositories, drag and drop and keyboard navigation. Open a folder… and New project…
/// are other screens of the same frame (`PickerFrame`). Driven by `ProjectSheetMode`: in Settings (Add project, which is This Mac's) a choice acts at once; in New session
/// (`newSession` is the draft) a choice only fills its plan, and nothing is cloned or written until the first message is sent, on the host the draft starts on (`projectSheetHosts`).
struct AddProjectSheet: View {
    @Environment(\.pieceTheme) var theme
    let mode: ProjectSheetMode
    var openProject: (String) -> Void = { _ in }
    var newSession: NewSessionModel?

    @Environment(\.dismiss) var dismiss
    @State var query = ""
    @State var highlightedId: String?
    /// Whether the person has moved the highlight: until then it is the state's default, as what it lists arrives.
    @State var moved = false
    /// What the button of the strip under the pointer does, for the line at the foot.
    @State private var hint: String?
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
    @State var creating = false
    /// Set while the sheet shows the folder browser instead of the list or the New project… form.
    @State var browsing: FolderBrowsing?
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
    @FocusState private var fieldFocused: Bool
    @FocusState var nameFocused: Bool
    /// The listed row Tab has reached: it becomes the chosen one, so the foot says what it does and offers its Change….
    @FocusState var focusedRowId: String?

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
            projectsKnown: model.loaded && model.hostReadProblem == nil && read.count == listed.count, offersScratch: newSession?.offersScratch ?? false)
    }

    var body: some View {
        Group {
            if let browsing { browser(browsing) } else if creating { newProjectForm } else { chooser }
        }
        .windowSheetSize(maxWidth: 800)
        .sheet(isPresented: $addingHost) {
            AddRemoteHostSheet { addedHost() }.themed()
        }
        // read once for the sheet and again when the draft's host is changed in it: New project… and the folder browser swap the chooser out, and what was read stays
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

    private var chooser: some View {
        let current = state
        return ScrollViewReader { proxy in
            PickerFrame(
                title: mode.title(),
                field: PickerField(
                    text: $query, prompt: mode.fieldPlaceholder(), label: mode.title(), focus: $fieldFocused, submit: submit, step: { move($0, proxy: proxy) }),
                escape: { if query.isEmpty { dismiss() } else { query = "" } },
                cancel: (Copy.projectsCancel(), { dismiss() })
            ) {
                hostSelect
            } strip: {
                strip(current)
            } content: {
                resultsList(current)
            } footer: {
                footer(current)
            }
            .overlay { if dropping { dropVeil } }
            // a folder dragged from Finder is a folder of this Mac: only the server that is this Mac can use it
            .onDrop(of: model.hostIsHere ? [.fileURL] : [], isTargeted: $dropping) { handleDrop($0) }
            .onAppear {
                fieldFocused = true
                hint = nil
                // back from the folder browser or the form, the row the person had moved to is still the chosen one (its Change… was what they went to)
                if moved == false || highlightedId.map(current.stops.contains) != true { highlightedId = current.defaultResult?.id }
                // after the field has the keyboard: a scroll while it is being given to it keeps it from arriving
                if let id = highlightedId { Task { proxy.scrollTo(id) } }
            }
            .onChange(of: focusedRowId) { _, id in
                if let id { (highlightedId, moved) = (id, true) }
            }
            .onChange(of: query) {
                problem = nil
                moved = false
                highlightedId = state.defaultResult?.id
                checkPastedRepository()
            }
            .onChange(of: current.stops) { _, stops in
                if moved, let highlightedId, stops.contains(highlightedId) { return }
                highlightedId = state.defaultResult?.id
            }
            .onKeyPress(.downArrow) { move(1, proxy: proxy) }
            .onKeyPress(.upArrow) { move(-1, proxy: proxy) }
        }
    }

    // MARK: Strip & Footer

    @ViewBuilder private func strip(_ current: ProjectSheetState) -> some View {
        if current.offersScratch {
            stripButton(Copy.sessionScratch(), icon: .pencil, help: Copy.newSessionScratchNote()) {
                newSession?.chooseScratch()
                dismiss()
            }
        }
        stripButton(Copy.projectsOpenFolder(), icon: .folder, keys: "⌘O", help: Copy.projectsOpenFolderHelp()) { browse(.openFolder(mode)) }
            .keyboardShortcut("o", modifiers: .command)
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

    private func move(_ step: Int, proxy: ScrollViewProxy) -> KeyPress.Result {
        let stops = state.stops
        guard stops.isEmpty == false else { return .ignored }
        let index = highlightedId.flatMap(stops.firstIndex(of:))
        let next = index.map { min(max($0 + step, 0), stops.count - 1) } ?? (step > 0 ? 0 : stops.count - 1)
        (highlightedId, moved, hint) = (stops[next], true, nil)
        proxy.scrollTo(stops[next])
        return .handled
    }

    /// Return: the chosen row, or what the empty list offers first.
    private func submit() {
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
