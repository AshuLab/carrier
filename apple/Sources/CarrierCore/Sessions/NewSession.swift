import Foundation
import Observation

// The draft of a new session (docs/specs/sessions-in-the-app.md, "New session"): the agents it offers, the
// sentence that says where the session works, and the model that opens the session and sends the first message. Nothing exists
// until that message is sent. What the sentence says about the branch, uncommitted changes, non-git folders and the new worktree
// is in WorktreeChoice.swift; the model asks the host what the folder is and drives the worktree's name and branch.

/// An entry of the agent chip's menu: one the host did not find is listed, disabled, with why ("not installed").
public struct AgentChoice: Equatable {
    public let name: String
    public let harness: String
    /// The host found the agent's binary.
    public let available: Bool
    public func note(bundle: Bundle? = nil, locale: Locale = .current) -> String? {
        available ? nil : Copy.newSessionAgentMissing(bundle: bundle, locale: locale)
    }
}

/// The host's agents, each choosable when the host found its binary.
public func agentChoices(_ agents: [ChatAgent]) -> [AgentChoice] {
    agents.map { AgentChoice(name: $0.name, harness: $0.harness, available: $0.found) }
}

/// The draft: loads what it offers, and `send()` opens the session with one request that carries the plan and the first message.
@MainActor @Observable public final class NewSessionModel {
    /// The host's agents, each choosable when the host found it.
    public var agents: [AgentChoice] { agentChoices(listed) }
    /// The language the draft says its sentences in: the app's, unless a test says another.
    @ObservationIgnored let bundle: Bundle?
    @ObservationIgnored let locale: Locale
    var listed: [ChatAgent] = []
    /// The chosen workspace's path, nil until one is chosen (and for Scratch, which has no path until the host makes it).
    public internal(set) var folder: String?
    /// Scratch is the chosen workspace: a new empty folder the host makes when the message is sent, never a project (`NewSessionModel+Scratch.swift`).
    public internal(set) var scratch = false
    public var agent: String?
    /// What the chosen agent offers (models, reasoning, access), as the host listed it before any session; empty while it is being asked,
    /// when the host cannot say, or when it failed: the selects then say what they will hold.
    public internal(set) var agentOptions: [ChatOption] = []
    /// What the chosen agent lets the person invoke (skills and its own commands), listed with the options; empty when the host cannot say.
    public internal(set) var agentCommands: [ChatCommand] = []
    public internal(set) var loadingOptions = false
    /// Why the host did not say what the chosen agent offers, when it failed and nothing was kept of it.
    public internal(set) var optionsRefusal: String?
    /// What the person changed from the agent's own values: an option and a value each, sent when the session opens.
    public internal(set) var chosenOptions: [String: String] = [:]
    @ObservationIgnored var optionsAgent: String?
    /// What each agent offered when last asked, kept between drafts and launches.
    @ObservationIgnored let offers: AgentOfferStore
    /// What each host says a new session opens with and where it works (its `sessions.json`, ADR 0080), read when the draft loads for a host.
    @ObservationIgnored let defaultsStore: SessionsDefaultsStore
    /// What the draft's host says a new session opens with, where it works and where a worktree is cut; the built-in defaults until the host has answered.
    @ObservationIgnored var defaults: SessionsDefaults { defaultsStore.defaults(host: hostId) }
    @ObservationIgnored var start: NewSessionStart { defaults.start }
    @ObservationIgnored var workIn: WorkIn { defaults.workIn }
    public var text = "" {
        didSet {
            if text != oldValue, hydratingDraft == false { scheduleDraftSync() }
        }
    }
    /// The id and host of the server-stored New session draft currently being edited, nil for a fresh New session (ADR 0110).
    public var savedDraftId: String?
    public var savedDraftHost: String?
    @ObservationIgnored var draftGeneration = 0
    @ObservationIgnored var draftSyncTask: Task<Void, Never>?
    @ObservationIgnored var hydratingDraft = false
    /// What the first message replies to (a selection of another session's conversation): a line in the box, sent as `> ` lines at the start of the message.
    public var quote: String?
    /// What was picked from the `@` list, which the first message may name.
    public var pickedReferences: [MessageReference] = []
    /// The files dropped on the box: kept, with the text, until the message is sent (see `reopen`, which keeps them).
    public var files: [AttachedFile] = [] {
        didSet {
            if files != oldValue, hydratingDraft == false { scheduleDraftSync() }
        }
    }
    /// Sends the files of the box to the draft's host as they are dropped.
    @ObservationIgnored public lazy var uploads = AttachmentUploads(box: self, carrierFolder: carrierFolder(environment: ProcessInfo.processInfo.environment, home: NSHomeDirectory())) { [weak self] in self?.host }
    public internal(set) var sending = false
    /// Why `open` was refused (or the host would not start), said in words in the draft; nil when it worked.
    public internal(set) var refusal: Refusal?
    /// What the host says the chosen folder is; nil until it answers (and when it refuses, see `workspaceProblem`).
    public internal(set) var workspace: WorkspaceInfo?
    /// Why the host would not say what the folder is, in words.
    public internal(set) var workspaceProblem: String?
    /// "in a new worktree" instead of "on the base folder"; only a git repository with a working folder offers it.
    public internal(set) var worktree = false
    /// The part of the worktree's branch after `carrier/`: the host's suggestion, or what the person typed.
    public var worktreeName = ""
    public internal(set) var nameState = NameState.suggesting
    /// The branch the worktree starts from; the person's pick, else `defaultStartBranch`.
    public internal(set) var picked: String?
    /// The side of the branch the person left the picker's tab on: the session's own choice, which is sent as `startFrom` and never written
    /// to the setting. Nil until a tab or a row of it is chosen; then the setting decides.
    public internal(set) var chosenStart: WorktreeStart?
    /// `worktreeStart` of the host's `sessions.json`.
    @ObservationIgnored var settingStart: WorktreeStart { defaults.worktreeStart }
    /// Whether a fetch of `origin` is running: Fetch now, or the one that choosing a project starts in the background.
    public internal(set) var fetching = false
    /// Whether the fetch that choosing a project started could not reach `origin`: the picker's footer says so, with when the branches were
    /// last fetched, and nothing else is shown or asked. Cleared by the next fetch that works and when another workspace is chosen.
    public internal(set) var unreachable = false
    /// Why the last Fetch now failed, in the host's words; cleared by the next one.
    public internal(set) var fetchProblem: String?

    /// The repository `owner/name` the plan is for, nil when it is for a folder or a new project. Nothing is cloned and nothing is written
    /// when it is chosen: the host clones it (or fetches it when it is in the projects folder) when the message is sent.
    public internal(set) var repo: String?
    /// Whether the repository is not on this Mac: its branches come from GitHub, it has no uncommitted changes and its worktree has no name yet.
    public internal(set) var toClone = false
    /// Whether GitHub's branches are being read, and whether there are more than the ones listed.
    public internal(set) var loadingBranches = false
    public internal(set) var branchesPartial = false
    /// The name of the new project the draft is planned for, nil when the workspace is a folder that exists. Nothing is made until the
    /// message is sent: `folder` is the path the host will make.
    public internal(set) var newProject: String?
    /// The projects folder, where the host clones a repository and makes a new project when the first message is sent: the host's, read when the sheet opens (`openPicker`); empty until then.
    public internal(set) var projectsPath = ""
    /// What `~` means on the host, read with `projectsPath`; empty until then, and a path is shown as it is.
    public internal(set) var home = ""

    /// The host the draft starts on, with what it needs of it (`DraftHost`). The draft names its own host and no global one decides it (docs/adr/server/0080): the rule is `newSessionHost`, applied
    /// when New session opens (`opened(from:)`), and the person may change it for this draft alone (`choose(host:)`).
    public internal(set) var draftHost: DraftHost
    @ObservationIgnored var host: SessionsHost { draftHost.client }
    /// The id of the host the draft talks to (`ServerChoice.id`): what the offers it lists are kept under, and the host of the session it starts.
    public var hostId: String { draftHost.id }
    /// The projects of the draft's host, which a chosen folder is matched against; nil in a draft with none.
    @ObservationIgnored public var projects: ProjectsModel? { draftHost.projects }
    @ObservationIgnored var ensureHost: @MainActor () async -> Bool { draftHost.ensure }
    /// How the draft chooses and changes its host; nil in a draft that has the one it was made with.
    @ObservationIgnored let hosts: DraftHosts?
    /// No host answers: the draft says so in words and sends nothing until one does.
    public internal(set) var noHostAnswers = false
    /// The host was picked for this draft (in the sheet): it stays while it answers, whatever is selected.
    @ObservationIgnored var hostPicked = false
    /// The host a `+` or a project's page asked for, kept until the draft opens.
    @ObservationIgnored var hostRequest: String?
    /// The host of what was selected when the draft opened, kept so a change in which hosts answer applies the same rule again.
    @ObservationIgnored var selectedHostId: String?
    /// Counts the fetches (and the times the workspace was chosen), so the answer of one that was left behind is dropped.
    @ObservationIgnored var fetchRuns = 0
    /// The fetch that choosing a project runs behind the branches, for `refreshed()`.
    @ObservationIgnored var refresh: Task<Void, Never>?
    @ObservationIgnored let log: (String) -> Void
    @ObservationIgnored let sleep: (Duration) async throws -> Void
    /// The name the host last vouched for (suggested or checked), so a name it already vouched for is not asked about again.
    @ObservationIgnored var verifiedName: String?
    /// The first message of each session the draft opened, by session id, until its conversation takes it.
    @ObservationIgnored var firstMessages: [String: String] = [:]
    /// The plan of a cancelled preparation, put back in the draft the next time it loads, and the options of it that wait for the agent's list.
    @ObservationIgnored var restoring: SessionPlan?
    @ObservationIgnored var restoredOptions: [String: String]?
    /// The agent the restored options are of; nil for what Settings > Sessions names, which is worked out again for each agent.
    @ObservationIgnored var restoredAgent: String?
    /// The server could not be reached for the agents, or for what the folder is (a refusal is an answer): see `stalled`.
    var agentsUnread = false
    var workspaceUnread = false
    /// What was typed while each session's first message was on its way, until its box takes it.
    @ObservationIgnored var typedSince: [String: BoxContent] = [:]
    /// The folder a workspace header's + asked for, chosen when the draft loads next, and the branch a session's menu asked to cut the worktree from.
    @ObservationIgnored var startFolder: String?
    @ObservationIgnored var startBranchName: String?
    /// The host that folder is on.
    @ObservationIgnored var startFolderHost: String?
    /// A way into Scratch asked for it: chosen when the draft loads next, like the folder a + asked for (the last of the two asks wins).
    @ObservationIgnored var startsScratch = false
    /// What the chosen project sets for a new session here: its agent, where to work and its base branch. Over Settings > Sessions, and the draft shows each
    /// and lets the person change it. Empty for a folder that is not a project.
    public internal(set) var projectDefaults = ProjectDefaults()
    /// Counts the asks for a folder, so the open draft loads again for the new one.
    public internal(set) var starts = 0

    /// `host`, `hostId` (`ServerChoice.id`) and `hostName` (as the person knows it, for the sentences that name it) are the host the draft starts on until `hosts` says another; `hosts` is how the app chooses it and gives what a host needs (nil in a draft that keeps one).
    /// `ensureHost` starts This Mac's sessions service when it is not running (#503) and says whether the host answers now.
    /// `bundle` and `locale` say the language of the draft's sentences. `sleep` is the wait before a typed name is checked. `defaults` keeps what each host says a new session opens with.
    public init(
        host: SessionsHost, hostId: String, hostName: String = "", hosts: DraftHosts? = nil, offers: AgentOfferStore? = nil, ensureHost: @escaping @MainActor () async -> Bool = { true },
        log: @escaping (String) -> Void = { FileHandle.standardError.write(Data("carrier: \($0)\n".utf8)) },
        sleep: @escaping (Duration) async throws -> Void = { try await Task.sleep(for: $0) },
        defaults: SessionsDefaultsStore? = nil,
        projects: ProjectsModel? = nil,
        bundle: Bundle? = nil,
        locale: Locale = .current
    ) {
        self.bundle = bundle
        self.locale = locale
        defaultsStore = defaults ?? SessionsDefaultsStore()
        draftHost = DraftHost(id: hostId, name: hostName, client: host, projects: projects, ensure: ensureHost)
        self.hosts = hosts
        self.offers = offers ?? AgentOfferStore()
        self.log = log
        self.sleep = sleep
    }
}

/// One thing sending will do, as a line of text with the names set apart; `help` is the detail for a tooltip.
public struct SendStep: Equatable {
    public enum Part: Hashable { case text(String), code(String) }
    public let icon: AppIcon
    /// What the step does in a few words, over the sentence that tells it.
    public let title: String
    public let parts: [Part]
    public let help: String?
}

/// The parts of a step's sentence: `build` says the sentence with a marker where each of `codes` goes, and the parts are the words between the markers and the
/// names in them, which the view sets apart. A sentence is one copy key, so the names stay arguments of it and the order they come in is the language's.
func sendParts(_ codes: [String], _ build: ([String]) -> String) -> [SendStep.Part] {
    let open: Character = "\u{1}", close: Character = "\u{2}"
    let sentence = build(codes.indices.map { "\(open)\($0)\(close)" })
    var parts: [SendStep.Part] = []
    var words = ""
    var index = sentence.startIndex
    while index < sentence.endIndex {
        let char = sentence[index]
        if char == open, let end = sentence[index...].firstIndex(of: close), let number = Int(sentence[sentence.index(after: index)..<end]), codes.indices.contains(number) {
            if words.isEmpty == false { parts.append(.text(words)) }
            words = ""
            parts.append(.code(codes[number]))
            index = sentence.index(after: end)
        } else {
            words.append(char)
            index = sentence.index(after: index)
        }
    }
    if words.isEmpty == false { parts.append(.text(words)) }
    return parts
}

extension NewSessionModel: AttachmentBox {}
