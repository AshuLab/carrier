import Foundation
import Observation

extension NewSessionModel {
    /// Reads the agents again, each time the draft is shown. The draft is as the person left it (workspace, branch, worktree and what was written);
    /// only an old refusal goes. A host that does not answer is started (the + is always on, so this is where it comes up) and asked once more; one
    /// that still does not answer leaves what was there, and what was asked of it stays pending for the next load.
    public func load() async {
        refusal = nil
        // the ask this load answers: a newer one (another project was picked) has a load of its own, which takes what is pending
        let asked = starts
        // where the host puts a clone or a new project is what the plan says of it, so it is known before anything is chosen
        await loadHostInfo()
        do {
            do { try await read() } catch {
                guard await ensureHost() else { throw error }
                try await read()
            }
            agentsUnread = false
        } catch {
            if case ControlError.remote = error {} else { agentsUnread = true }
            log("new session: \(ConversationModel.refusal(error).text)")
        }
        guard asked == starts, Task.isCancelled == false else { return }
        pickAvailableAgent()
        if let plan = restoring {
            // the plan says its own workspace: a folder asked for to open this draft must not be chosen again over it by a later load
            startFolder = nil
            startBranchName = nil
            startsScratch = false
            await apply(plan, asked: asked)
            if asked == starts, workspaceUnread == false, Task.isCancelled == false { restoring = nil }
        } else if let path = startFolder {
            // a folder is a folder of one host: a draft on another host (the first did not answer) does not choose it
            guard startFolderHost == hostId else { return (startFolder, startBranchName) = (nil, nil) }
            let branch = startBranchName
            await choose(folder: path)
            guard asked == starts, Task.isCancelled == false else { return }
            if let branch { await cutWorktree(from: branch) }
            if workspaceUnread == false { (startFolder, startBranchName) = (nil, nil) }
        } else if startsScratch {
            startsScratch = false
            chooseScratch()
        } else if workspaceUnread, let folder {
            await choose(folder: folder)
        }
    }

    /// The server could not be reached for what the draft needs of it (its agents, or what the folder is): nothing is sent until a load gets through.
    public var stalled: Bool { workspaceUnread || (agentsUnread && agents.isEmpty) }

    /// Whether the draft's host answers now; a draft that does not choose its host says yes.
    public var hostAnswers: Bool { hosts?.options().first { $0.id == hostId }?.answers ?? true }

    /// Whether the draft's host is still one of the app's: a removed one takes nothing more.
    var hostListed: Bool { hosts?.options().contains { $0.id == hostId } ?? true }

    /// The folder the draft is on, or was asked for while its server has not answered.
    public var askedFolder: String? { folder ?? (startFolderHost == hostId ? startFolder : nil) ?? restoring?.folder }

    /// The name of the workspace, the one asked for while it is not read yet; empty with none.
    public var workspaceName: String {
        if let askedFolder { return URL(fileURLWithPath: askedFolder).lastPathComponent }
        return switch restoring?.workspace {
        case .repo(let name), .newProject(let name): URL(fileURLWithPath: name).lastPathComponent
        default: ""
        }
    }

    /// The + of a workspace in the sidebar: the draft opens (or starts over, if it is open) with that folder chosen, on `host`, the host the folder is on.
    public func start(in path: String, host: String) {
        start(in: path, host: host, branch: nil)
    }

    /// The same for "New session on <branch>" of a session's menu: the draft opens with the folder chosen and a new worktree cut from that branch.
    public func start(in path: String, host: String, branch: String?) {
        startFolder = path
        startsScratch = false
        startBranchName = branch
        hostRequest = host
        startFolderHost = host
        starts += 1
    }

    /// A worktree cut from `branch`, on the side of it the folder has (its local branch, else the remote one); a folder that has no such branch, or
    /// offers no worktree, keeps the draft as the project sets it.
    private func cutWorktree(from branch: String) async {
        guard let workspace, workspace.branches.isEmpty == false else { return }
        if workspace.branches.contains(where: { $0.name == branch && $0.remote == false }) {
            choose(startBranch: branch, on: .local)
        } else if workspace.branches.contains(where: { $0.remote && $0.name == "origin/" + branch }) {
            choose(startBranch: branch, on: .remote)
        } else {
            return
        }
        await useWorktree(true)
    }

    /// A cancelled preparation gives the plan back: its text is in the draft at once, and the draft that loads next has the folder, the branch or the worktree, the agent and its
    /// options it was sent with, so nothing typed is lost. With `filesAsChips` the copies its text names (`sessions/pending`) come back as files of the box and not as lines of text.
    public func restore(_ plan: SessionPlan, filesAsChips: Bool = false) {
        restoring = plan
        var sent = plan.text
        if filesAsChips {
            let split = extractAttachments(sent, isThere: { pendingCopyId($0) != nil })
            sent = split.text
            files += split.paths.compactMap { path in
                pendingCopyId(path).map { id in
                    var file = AttachedFile(path: path, kind: attachmentKind(ofExtension: (path as NSString).pathExtension), id: id)
                    file.copy = HostCopy(id: id, at: Date())
                    file.onHost = true
                    return file
                }
            }
        }
        // the plan's text goes first and what was already written stays under it, as `editQueued` does; the files stay with their text
        // a quote the message started with is the line over the box again, not raw `> ` lines in it
        let split = splitQuote(sent)
        let words = split.quote == nil || quote != nil ? sent : split.rest
        if quote == nil, let quoted = split.quote { quote = quoted }
        text = text.isEmpty ? words : words + "\n" + text
        if plan.agent.isEmpty == false { agent = plan.agent }
        (restoredOptions, restoredAgent) = (plan.options, plan.agent)
    }

    private func apply(_ plan: SessionPlan, asked: Int) async {
        switch plan.workspace {
        case .folder(let path): await choose(folder: path)
        case .repo(let name): await choose(repo: name)
        case .newProject(let name): choose(newProject: name)
        case .scratch: keepScratch()
        }
        // another project was picked while this one was read: the rest of the plan was for the old one
        guard asked == starts else { return }
        if agents.contains(where: { $0.name == plan.agent && $0.available }) { agent = plan.agent }
        (restoredOptions, restoredAgent) = (plan.options, plan.agent)
        if let wanted = plan.worktree {
            if wanted.from.isEmpty { picked = nil } else { restorePick(wanted.from, worktree: true) }
            chosenStart = wanted.startFrom
            await useWorktree(true)
            // an empty name is the host's to generate, which the draft already did
            if let name = wanted.name, name.isEmpty == false, worktree { worktreeName = name }
        } else {
            // the plan asked for the base folder: what it was sent with wins over "Work in"
            await useWorktree(false)
            if let branch = plan.branch { restorePick(branch, worktree: false) }
        }
    }

    /// New session asked for again while its draft is open (and after a send) starts here: no workspace (nor the branch and worktree that depend
    /// on it) and nothing the last opening left half done, except what the person wrote (the text, with the texts pasted into it, and the files): it stays
    /// until it is sent. The agent and its options are the person's taste, not part of where the session works, and stay.
    public func reopen() {
        clearWorkspace()
        refusal = nil
    }

    /// After a send, nothing of it is left: `reopen`, and no text either.
    public func blank() {
        reopen()
        text = ""
        quote = nil
        files = []
        pickedReferences = []
        savedDraftId = nil
        savedDraftHost = nil
        (restoredOptions, restoredAgent) = (nil, nil)
    }

    /// The workspace chip's ✕: drops the workspace and what depends on it (branch, worktree choice and name), and what was asked for and not read yet.
    public func clearWorkspace() {
        (startFolder, startBranchName, startsScratch, restoring) = (nil, nil, false, nil)
        reset(folder: nil)
    }

    /// Keeps the chosen provider while it can be chosen, else takes the one Settings > Sessions names when it can work, else the first one
    /// that can; none when none can.
    public func pickAvailableAgent() {
        guard agents.contains(where: { $0.name == agent && $0.available }) == false else { return }
        let wanted = start.agent
        agent = agents.first(where: { $0.name == wanted && $0.available })?.name ?? agents.first(where: \.available)?.name
    }

    /// Why no provider can start a session, when the host listed some and none can; nil otherwise.
    public var noAgentReason: String? {
        guard agents.isEmpty == false, agents.contains(where: \.available) == false else { return nil }
        let reasons = agents.map { Copy.newSessionAgentIs(name: $0.name, note: Copy.newSessionAgentMissing(bundle: bundle, locale: locale), bundle: bundle, locale: locale) }
        return Copy.newSessionNoProvider(reasons: reasons.joined(separator: ", "), bundle: bundle, locale: locale)
    }

    func read() async throws {
        let asked = hostId
        let client = host
        // what the host says a new session opens with, before its agents are listed: a host that does not answer leaves what was known, else the built-in defaults
        await defaultsStore.refresh(host: asked, client: client)
        let agents = try await client.agents()
        // the person may have picked another host while this one was asked
        guard asked == hostId else { return }
        listed = agents
    }

    /// Lists what the chosen agent offers: what was kept for it shows at once and the host is asked again in the background, so the list
    /// follows any change; with nothing kept the selects say they are reading until it answers. A new agent starts from its own values: what
    /// was chosen for the other is dropped. A host that cannot list them, or fails, leaves the kept list (or none) and the draft goes on.
    public func loadOptions() async {
        defer { takeRestoredOptions() }
        guard let name = agent, optionsAgent != name else { return }
        optionsAgent = name
        optionsRefusal = nil
        chosenOptions = [:]
        // what Settings > Sessions names: the model and reasoning go to the provider it names, the access to any provider that lists those options,
        // all as far as the provider lists them
        let wanted = startForNewSession()
        if restoredAgent == name {
            // the choices of a plan or a saved draft go with the message even if the agent cannot be asked what it lists
            chosenOptions = restoredOptions ?? [:]
        } else {
            let own = wanted.agent == name ? ["model": wanted.model, "effort": wanted.effort].filter { $0.value.isEmpty == false } : [:]
            (restoredOptions, restoredAgent) = (wanted.access.merging(own) { _, own in own }, nil)
        }
        let known = offers.offer(name, host: hostId)
        agentOptions = known?.options ?? []
        agentCommands = known?.commands ?? []
        loadingOptions = known == nil
        takeRestoredOptions()
        do {
            let listed = try await offers.refresh(name, host: hostId, client: host)
            guard optionsAgent == name else { return }
            agentOptions = listed.options
            agentCommands = listed.commands
        } catch {
            guard optionsAgent == name else { return }
            let why = ConversationModel.refusal(error).text
            log("new session: could not list the options of \(name): \(why)")
            if agentOptions.isEmpty { optionsRefusal = why }
            optionsAgent = nil  // asked again the next time
        }
        loadingOptions = false
    }

    /// The options of a restored plan, as far as the agent lists them. They wait while it lists none.
    private func takeRestoredOptions() {
        guard let wanted = restoredOptions, loadingOptions == false, agent == optionsAgent, agentOptions.isEmpty == false else { return }
        (restoredOptions, restoredAgent, chosenOptions) = (nil, nil, [:])
        // the model first: the reasoning levels are the chosen model's, so its effort is checked against them
        if let model = wanted["model"] { choose(option: "model", value: model) }
        for (option, value) in wanted where option != "model" { choose(option: option, value: value) }
        // an access the agent does not list becomes asking: with none the session would start free
        let lost = wanted.contains { ["model", "effort"].contains($0.key) == false && $0.value.isEmpty == false && chosenOptions[$0.key] != $0.value }
        if lost, chosenOptions["permissionMode"] == nil { choose(option: "permissionMode", value: "default") }
    }

    /// What goes with the message: the choices, and the access that still waits for the agent's list, which the host checks. Without it a session sent early, or whose list failed, would start free.
    var sentOptions: [String: String] {
        let waiting = (restoredOptions ?? [:]).filter { ["model", "effort"].contains($0.key) == false && $0.value.isEmpty == false }
        return waiting.merging(chosenOptions) { _, chosen in chosen }
    }

    /// What the selects list: the agent's options with the person's choices on top.
    public var shownOptions: [ChatOption] {
        let picked = chosenModel
        let levels = picked?.efforts ?? []
        // a model that lists no levels has no reasoning option, as in the host
        return agentOptions.filter { $0.id != "effort" || picked?.efforts?.isEmpty != true }.map { option in
            var values = option.values
            var current = option.current
            if option.id == "model", let picked, values.contains(where: { $0.id == picked.id }) == false { values.append(picked) }
            // the levels of the model chosen here, not those of the one the host opened its probe session with; a model other than that one
            // starts on its own default, and with none named the host's current stays (the host knows it, we do not guess one)
            if option.id == "effort", levels.isEmpty == false {
                values = levels.map { .init(id: $0, label: $0) }
                let probed = agentOptions.first { $0.id == "model" }?.current
                if picked?.id != probed, let fallback = picked?.defaultEffort { current = fallback }
            }
            return ChatOption(id: option.id, label: option.label, values: values, current: chosenOptions[option.id] ?? current)
        }
    }

    /// The model picked in this draft, as the agent lists it; nil while none is picked. A local one whose server is off is not listed and stays picked.
    private var chosenModel: ChatOption.Value? {
        guard let id = chosenOptions["model"] else { return nil }
        return agentOptions.first { $0.id == "model" }?.values.first { $0.id == id } ?? unlistedLocalModel(id)
    }

    /// Chooses a value of an option the agent lists; one it does not list is not taken, but for a local model: its server is off, and the host refuses the session in place of running it in the cloud.
    public func choose(option: String, value: String) {
        guard shownOptions.contains(where: { $0.id == option && $0.values.contains { $0.id == value } }) || (option == "model" && unlistedLocalModel(value) != nil) else { return }
        chosenOptions[option] = value
        // a level the new model does not take cannot stay chosen
        if option == "model", let kept = chosenOptions["effort"], shownOptions.first(where: { $0.id == "effort" })?.values.contains(where: { $0.id == kept }) == false {
            chosenOptions["effort"] = nil
        }
    }

    /// The sheet opens: where the host is (its projects folder and its home) is read again, so what the sheet says about each project is current. A host that does not answer leaves what was known.
    public func openPicker() async {
        await loadHostInfo()
    }

    /// Asks the host for its projects folder and its home. A host that does not answer (or is older) leaves what was known.
    func loadHostInfo() async {
        let asked = hostId
        guard let info = try? await host.hostInfo(), asked == hostId else { return }
        projectsPath = info.projectsFolder
        home = info.home
    }
}
