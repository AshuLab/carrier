import Foundation

/// What a `ProjectsModel` keeps to follow its host (docs/adr/server/0081): the revision the last read of the list had, whether the host says when its projects change, the task that listens and the
/// one that reads, and the waits of the loops that `follow` runs.
struct ProjectsFollow {
    /// The revision the host gave the list last read; nil for a host that gives none, and until it was read.
    var listRev: String?
    /// Whether the host pushes its projects: nil until it was asked, false for an older host and for one that could not be asked.
    var pushes: Bool?
    var starting: Task<Void, Never>?
    var listener: Task<Void, Never>?
    var reader: Task<Void, Never>?
    /// What a read in the making still owes: the newest revision a notice named, and a safety read that does not look at the revision.
    var wantedRev: String?
    var forced = false
    var naps: [Int: PollNap] = [:]
    var tokens = 0
}

// How the model follows its host. A host that lists `projectsNotices` is read when it says its projects changed (the revision of the notice is not the one held), when the connection is subscribed to them (a reconnect) and on a slow safety read,
// and nothing else asks it for the list. Any other host is read at a pace, as before. Either way `follow` also asks for the clones and the figures of the disk while one is running or measuring, which no notice covers.
extension ProjectsModel {
    /// How long to wait between two readings of a host that does not say when its projects change: `local` for a host on this Mac, and never less than 15 seconds for a remote one, which is not asked every second.
    public nonisolated static func interval(local: Duration, hostIsLocal: Bool) -> Duration { hostIsLocal ? local : max(local, .seconds(15)) }

    /// The wait between two safety reads of a host that says when its projects change: a notice is at most once and may be lost, and a file edited by hand says nothing.
    public nonisolated static let safetyWait: Duration = .seconds(60)

    /// Whether the host says when its projects change; nil until `followNotices` asked it.
    public var pushesNotices: Bool? { follows.pushes }

    /// Reads now, listens for the host's notices and reads again at each pace, until the task is cancelled. `interval` is the pace for a host on this Mac that does not push, and a remote one is asked less often (`interval(local:hostIsLocal:)`);
    /// a host that pushes is read on its notices and every `safety`, and its loop here only follows the clones and the figures while any runs. The host is asked for its clones once, and again at each turn only while one is running,
    /// so a page with none open does not talk to it.
    public func follow(every interval: Duration = .seconds(1), safety: Duration = ProjectsModel.safetyWait) async {
        // the projects first: the figures are asked of their folders, and the revision they came with is what a notice is compared to
        await refresh()
        await followNotices(safety: safety)
        await refreshClones()
        // the figures the host has, and the projects it has not measured for a day are measured again, one at a time, in the background
        await refreshDisk(.stale)
        let nap = PollNap()
        follows.tokens += 1
        let token = follows.tokens
        follows.naps[token] = nap
        defer { follows.naps[token] = nil }
        while Task.isCancelled == false {
            let idle = follows.pushes == true && isBusy == false
            await nap.sleep(seconds: seconds(idle ? safety : Self.interval(local: interval, hostIsLocal: isLocal())))
            if Task.isCancelled { return }
            if follows.pushes != true {
                await refresh()
                await followNotices(safety: safety)
            }
            if clones.contains(where: { $0.state == .cloning }) { await refreshClones() }
            if measuring.isEmpty == false { await refreshDisk(.read, of: Array(measuring)) }
        }
    }

    /// Starts listening for the host's notices, once: the host's `projectNotices` says whether it pushes (`pushesNotices`). From then on the list is read when the host says it changed, when the connection is subscribed again
    /// and every `safety`. A host that cannot say is read by the caller at a pace, and asked again the next time.
    public func followNotices(safety: Duration = ProjectsModel.safetyWait) async {
        if let starting = follows.starting {
            await starting.value
            return
        }
        guard follows.listener == nil else { return }
        let start = Task { @MainActor [weak self] in
            guard let self else { return }
            guard let notices = await host.projectNotices() else {
                follows.pushes = false
                return
            }
            follows.pushes = true
            follows.listener = Task { @MainActor [weak self] in
                await withTaskGroup(of: Void.self) { group in
                    group.addTask { @MainActor [weak self] in
                        for await rev in notices { self?.readOnNotice(rev) }
                    }
                    group.addTask { @MainActor [weak self] in
                        while Task.isCancelled == false {
                            try? await Task.sleep(for: safety)
                            guard let self else { return }
                            readOnNotice(nil)
                        }
                    }
                    await group.next()
                    group.cancelAll()
                }
                // the host stopped pushing (or the model stopped listening): the followers read at a pace until it is asked again
                self?.follows.listener = nil
                self?.follows.pushes = nil
                self?.wakeFollowers()
            }
        }
        follows.starting = start
        await start.value
        follows.starting = nil
    }

    /// Stops listening for the host's notices: the host is no longer told on the connection that this model wants them.
    public func stopFollowing() {
        follows.listener?.cancel()
        follows.reader?.cancel()
    }

    /// The host said its projects have the revision `rev` (a notice, or the answer to the subscribe of a new connection), or, with nil, the safety read is due. The list is read when the revision is not the held one, and one read follows
    /// a burst: a notice that comes while a read is under way makes exactly one more read after it, and none when that read had the revision already.
    func readOnNotice(_ rev: String?) {
        if let rev {
            if rev == follows.listRev { return }
            follows.wantedRev = rev
        } else {
            follows.forced = true
        }
        guard follows.reader == nil else { return }
        follows.reader = Task { @MainActor [weak self] in
            while let self, Task.isCancelled == false {
                let (wanted, forced) = (follows.wantedRev, follows.forced)
                follows.wantedRev = nil
                follows.forced = false
                guard forced || (wanted != nil && wanted != follows.listRev) else { break }
                if reachable() { await refresh() }
            }
            self?.follows.reader = nil
        }
    }

    /// A clone is running or the host is measuring a folder: the loops of `follow` ask for them at their pace.
    var isBusy: Bool { clones.contains(where: { $0.state == .cloning }) || measuring.isEmpty == false }

    /// Cuts the wait of every loop of `follow` short: something that is not a list began (a clone, a measuring), or the host stopped pushing.
    func wakeFollowers() { follows.naps.values.forEach { $0.wake() } }

    private func seconds(_ duration: Duration) -> TimeInterval {
        Double(duration.components.seconds) + Double(duration.components.attoseconds) / 1e18
    }
}
