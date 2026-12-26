import Foundation

// Scratch as the draft's workspace (docs/adr/sessions/0105): a new empty folder the host makes when the first message is sent, which is no project and has no branch nor worktree.
// The draft shows it only for a host whose offers say it has scratch sessions, and sends the plan's `scratch` kind to no other.

extension NewSessionModel {
    /// Whether the draft's host says it has scratch sessions: what the chooser offers and what a plan of the `scratch` kind needs.
    public var offersScratch: Bool { hosts?.scratch(hostId) ?? false }

    /// Whether Scratch is the workspace: chosen, and still on a host that offers it (the host may have changed what it says since).
    public var inScratch: Bool { scratch && offersScratch }

    /// Whether a workspace is chosen: a folder, a repository, a new project or Scratch.
    public var hasWorkspace: Bool { folder != nil || inScratch }

    /// Chooses Scratch as the workspace, starting over like any choice (a folder's branch, worktree and name are not Scratch's); a host that does not offer it leaves the draft as it was.
    public func chooseScratch() {
        guard offersScratch else { return }
        keepScratch()
    }

    /// Scratch as the choice, whether or not the host's offers are known yet: a restored plan keeps it, and `inScratch` still gates what the draft shows and sends.
    func keepScratch() {
        reset(folder: nil)
        scratch = true
    }

    /// The line under the sentence when Scratch is the workspace: the folder is new and empty, no project, and kept a few days.
    public var scratchNote: String? { inScratch ? Copy.newSessionScratchNote(bundle: bundle, locale: locale) : nil }

    // The ways in (the sidebar's row, the Sessions page's header, the Scratch group's +, ⌥⌘N and the menus): each opens New session with Scratch chosen, on a host that answers and offers it.

    /// Whether `id` answers and says it has scratch sessions.
    public func canStartScratch(on id: String) -> Bool {
        guard let hosts else { return id == hostId && offersScratch }
        return hosts.scratch(id) && hosts.options().contains { $0.id == id && $0.answers }
    }

    /// The host a way in starts on, nil when none can: the host the rule picks for a new session (`newSessionHost`, `selected` being the host of what is selected) when it offers Scratch, else the first host that answers and does.
    public func scratchHost(preferring selected: String?) -> String? {
        guard let hosts else { return canStartScratch(on: hostId) ? hostId : nil }
        let options = hosts.options()
        if let wanted = newSessionHost(selected: selected, lastUsed: hosts.lastUsed(), hosts: options), canStartScratch(on: wanted) { return wanted }
        return options.first { canStartScratch(on: $0.id) }?.id
    }

    /// Asks for Scratch on `id`: the draft opens on that host and chooses it when it loads (`opened(from:)` then `load()`), as a workspace's + asks for a folder. False, and nothing asked, when `id` cannot start one.
    @discardableResult
    public func startScratch(on id: String) -> Bool {
        guard canStartScratch(on: id) else { return false }
        startFolder = nil
        startBranchName = nil
        startsScratch = true
        hostRequest = id
        starts += 1
        return true
    }

    /// "Ask in a new session" from a session: the draft opens in its project (with a worktree from its branch when it works in one), or on Scratch for a scratch session or a call, whose folder is never a project's.
    /// False, and nothing asked, for one of those whose host cannot start a scratch session.
    @discardableResult
    public func start(askingAbout row: SessionRow) -> Bool {
        guard row.scratch || row.call else {
            start(in: row.base, host: row.host, branch: row.branch)
            return true
        }
        return startScratch(on: row.host)
    }
}
