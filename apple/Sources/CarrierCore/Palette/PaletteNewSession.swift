import Foundation

// New session from the palette (docs/macos/palette.md): the row asks which project in a second step, then the first message. A step is what a
// row opens instead of running: another list (here the projects) or a message with the plan it will start.

/// What a row opens instead of running: the field's words, the footer's and what the step shows.
public struct PaletteStep {
    public enum Content {
        /// Another list of rows, narrowed by what is typed as the first one is.
        case list([PaletteRow])
        /// A list read from the window's lists each time the box draws, so it follows them while it is open (`PaletteBrowse.swift`).
        case live((PaletteInput) -> [PaletteRow])
        /// A message to write, with the plan it will start.
        case message(PaletteMessage)
    }

    /// The words of the empty field.
    public let field: String
    /// The line of the footer.
    public let hint: String
    public let content: Content

    public init(field: String, hint: String, content: Content) {
        self.field = field
        self.hint = hint
        self.content = content
    }
}

/// The step that asks for a first message: the plan the project gives it and what Return with no text, or ⌘↵, does.
public struct PaletteMessage {
    public let title: String
    /// The title once there is text to send.
    public let titleWithText: String
    /// What it says while the session starts.
    public let starting: String
    public let plan: [CardFact]
    public let note: String
    /// Return with no text and ⌘↵: opens the draft with the project chosen, nothing is created.
    public let openDraft: (PaletteContext) -> Void
    /// Return with text: starts the session with the project's defaults, or says why not.
    public let send: (PaletteContext, String) async -> PaletteStart
}

/// The projects a new session can start in, the last one used first and tagged as such; one that is hidden in the Projects list is left out, as in the sheet New session opens.
func newSessionProjects(_ input: PaletteInput) -> [PaletteProject] {
    let shown = input.projects.filter { $0.hidden == false }
    let used = shown.filter { $0.lastActive != nil }.sorted { ($0.lastActive ?? .distantPast) > ($1.lastActive ?? .distantPast) }
    return used + shown.filter { $0.lastActive == nil }
}

/// The plan a project's defaults give: its agent and where it works, else what its host's `sessions.json` says (a folder that is not a repository has no worktree).
/// With no agent chosen anywhere the draft takes the first that can work, which Settings > Sessions words as "First that can work".
func newSessionPlan(_ project: PaletteProject, _ input: PaletteInput) -> [CardFact] {
    let host = input.sessionDefaults[project.host] ?? SessionsDefaults()
    let workIn = project.isGit ? project.defaults.workIn ?? host.workIn : .baseFolder
    let chosen = project.defaults.agent ?? host.start.agent
    let agent = chosen.isEmpty ? Copy.sessionsSettingsFirstProviderShort(bundle: input.bundle, locale: input.locale) : chosen
    return [
        CardFact(label: Copy.paletteLineProject(bundle: input.bundle, locale: input.locale), value: project.name, detail: (project.path as NSString).abbreviatingWithTildeInPath),
        CardFact(label: Copy.paletteLineAgent(bundle: input.bundle, locale: input.locale), value: agent),
        CardFact(label: Copy.paletteLineWorksIn(bundle: input.bundle, locale: input.locale), value: workIn.title(bundle: input.bundle, locale: input.locale)),
    ]
}

/// The first message of a session in `project`.
func newSessionMessageStep(_ project: PaletteProject, _ input: PaletteInput) -> PaletteStep {
    PaletteStep(
        field: Copy.paletteMessageField(bundle: input.bundle, locale: input.locale), hint: Copy.paletteMessageHint(bundle: input.bundle, locale: input.locale),
        content: .message(
            PaletteMessage(
                title: Copy.paletteMessageTitle(bundle: input.bundle, locale: input.locale), titleWithText: Copy.paletteMessageTitleSend(bundle: input.bundle, locale: input.locale),
                starting: Copy.paletteMessageStarting(bundle: input.bundle, locale: input.locale), plan: newSessionPlan(project, input),
                note: Copy.paletteMessageNote(bundle: input.bundle, locale: input.locale), openDraft: { $0.startNewSession(project.path, project.host) },
                send: { await $0.startSession(project.path, project.host, $1) })))
}

/// New session: the row opens the list of projects, and a project opens the first message.
let newSessionSource = PaletteSource(order: 15) { input in
    let tag = Copy.paletteLastUsed(bundle: input.bundle, locale: input.locale)
    let projects = newSessionProjects(input).enumerated().map { index, project in
        PaletteRow(
            id: "newSession.\(project.host)|\(project.path)", icon: .folder, title: project.name,
            subtitle: ([project.hostName, (project.path as NSString).abbreviatingWithTildeInPath].compactMap { $0 }).joined(separator: " · "),
            kind: index == 0 && project.lastActive != nil ? tag : nil, step: newSessionMessageStep(project, input))
    }
    let step = PaletteStep(
        field: Copy.paletteProjectField(bundle: input.bundle, locale: input.locale), hint: Copy.paletteBackHint(bundle: input.bundle, locale: input.locale), content: .list(projects))
    return [
        PaletteRow(
            id: "create.newSession", icon: .plus, title: Copy.shortcutNewSession(bundle: input.bundle, locale: input.locale),
            key: input.table.combo(for: .newSession)?.text, step: step)
    ]
}
