import Foundation

// Scratch as the draft's workspace (docs/adr/sessions/0105): a new empty folder the host makes when the first message is sent, which is no project and has no branch nor worktree.
// The draft shows it only for a host whose offers say it has scratch sessions, and sends the plan's `scratch` kind to no other.

extension NewSessionModel {
    /// Whether the draft's host says it has scratch sessions: what the chooser lists first and what a plan of the `scratch` kind needs.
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
}
