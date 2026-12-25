import Foundation

// The host of a draft (docs/adr/server/0080): chosen when New session opens, by `newSessionHost`, and changed for this draft alone by the person. Nothing here is global: another draft (the palette's) and
// the sessions already open keep their own host.

extension NewSessionModel {
    /// New session opens from `selection`, the place the window was at: the draft takes the host of the session selected, else the one a `+` or a project's page asked for (`start(in:host:branch:)`),
    /// else the host the last session started on, and falls back as `newSessionHost` says when that host does not answer. Opening it again from the draft itself, with nothing named, keeps its host.
    public func opened(from selection: Selection) {
        let asked = hostRequest
        hostRequest = nil
        if asked == nil, selection == .newSession { return }
        hostPicked = false
        selectedHostId = asked ?? selectedHost(selection)
        applyDefaultHost()
    }

    /// The hosts that answer changed: a draft whose host was not picked takes the rule's host again, and one whose picked host stopped answering gives it up.
    public func hostsChanged() {
        guard let hosts else { return }
        if hostPicked, hosts.options().contains(where: { $0.id == hostId && $0.answers }) { return }
        hostPicked = false
        applyDefaultHost()
    }

    private func applyDefaultHost() {
        guard let hosts else { return }
        guard let id = newSessionHost(selected: selectedHostId, lastUsed: hosts.lastUsed(), hosts: hosts.options()) else {
            noHostAnswers = true
            return
        }
        noHostAnswers = false
        switchHost(to: id)
    }

    /// The person picks another host for this draft (the sheet's host select): it is where this session starts, and the workspace, agents and options start over for it.
    public func choose(host id: String) {
        refusal = nil
        hostPicked = true
        noHostAnswers = false
        switchHost(to: id)
    }

    /// The person picks a project that is on another host: that host is where the draft starts, and the project is chosen there once the draft has loaded for it.
    public func choose(host id: String, folder path: String) {
        let allowed = canMove(to: id)
        choose(host: id)
        guard allowed else { return }
        startFolder = path
        startBranchName = nil
        startFolderHost = id
    }

    /// Whether the draft can go to the host `id`: a file with no original here (a saved draft's) is only on the host it is on, and stays with the draft there.
    public func canMove(to id: String) -> Bool { id == hostId || files.allSatisfy { $0.source != nil || $0.copy == nil } }

    /// Says why the draft stays on its host.
    func refuseMove() { refusal = .filesHeld(draftHost.name) }

    /// Makes `id` the draft's host, with everything that was read from the other dropped; the draft starting on `id` already, or a host the app does not hold, changes nothing.
    private func switchHost(to id: String) {
        guard id != hostId, let next = hosts?.resolve(id) else { return }
        guard canMove(to: id) else { return refuseMove() }
        let previous = host
        draftHost = next
        reset(folder: nil)
        refusal = nil
        listed = []
        agent = nil
        agentOptions = []
        agentCommands = []
        chosenOptions = [:]
        optionsAgent = nil
        loadingOptions = false
        optionsRefusal = nil
        projectsPath = ""
        home = ""
        // the sessions and agents a tag named are the other host's: the words stay as text
        pickedReferences = []
        // a folder is only a path of this Mac, no use to another host; the files go again to the new host, from where they were dropped
        if hostId != ServerChoice.thisMacID { files.removeAll { $0.kind == .folder } }
        uploads.moved(from: previous)
        starts += 1
    }

    /// What the draft says when no host answers.
    public var noHostNotice: String { Copy.newSessionNoHostAnswers(bundle: bundle, locale: locale) }

    /// The sentence that says why a folder cannot be attached to a draft on another host, nil when it can.
    public var folderAttachRefusal: String? { CarrierCore.folderAttachRefusal(host: hostId, hostName: draftHost.name, bundle: bundle, locale: locale) }
}

/// Why a folder cannot be attached to a session of `host`, in words naming it; nil for This Mac's own, whose paths they are. A folder is not uploaded, only named by its path, and a path of this Mac means nothing on another host.
/// A file has no such rule: it is uploaded to whichever host the session is on.
public func folderAttachRefusal(host: String, hostName: String, bundle: Bundle? = nil, locale: Locale = .current) -> String? {
    host == ServerChoice.thisMacID ? nil : Copy.attachFolderOnlyThisMac(host: hostName, bundle: bundle, locale: locale)
}
