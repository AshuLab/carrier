import Foundation

/// What a `ProjectsModel` keeps to follow its host (docs/adr/server/0081): the revision the last read of the list had, the task that listens to the host's notices and the
/// one that reads, and the waits of the loops that `follow` runs.
struct ProjectsFollow {
    /// The revision the host gave the list last read; nil until it was read.
    var listRev: String?
    var starting: Task<Void, Never>?
    var listener: Task<Void, Never>?
    var reader: Task<Void, Never>?
    /// What a read in the making still owes: the newest revision a notice named, and a safety read that does not look at the revision.
    var wantedRev: String?
    var forced = false
    var naps: [Int: PollNap] = [:]
    var tokens = 0
}

// How the model follows its host. The host is read when it says its projects changed (the revision of the notice is not the one held), when the connection is subscribed to them (a reconnect) and on a slow safety read,
// and nothing else asks it for the list. While the model is not listening (the host did not answer, or the connection dropped) it asks again at a pace, which is how it reconnects. `follow` also asks for the clones and the figures of the disk
// while one is running or measuring, which no notice covers.
extension ProjectsModel {
    /// How long to wait between two asks while the model is not listening, or a clone or a measuring runs: `local` for a host on this Mac, and never less than 15 seconds for a remote one, which is not asked every second.
    public nonisolated static func interval(local: Duration, hostIsLocal: Bool) -> Duration { hostIsLocal ? local : max(local, .seconds(15)) }

    /// The wait between two safety reads of the host: a notice is at most once and may be lost, and a file edited by hand says nothing.
    public nonisolated static let safetyWait: Duration = .seconds(60)

    /// Whether the model listens to the host's notices now: it asked and the host answered, and the connection holds.
    public var isListening: Bool { follows.listener != nil }

    /// Reads now, listens for the host's notices and reads again at each pace, until the task is cancelled. `interval` is the pace for a host on this Mac while the model is not listening or something runs, and a remote one is asked less often (`interval(local:hostIsLocal:)`);
    /// a host that is listened to is read on its notices and every `safety`, and its loop here only follows the clones and the figures while any runs. The host is asked for its clones once, and again at each turn only while one is running,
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
            let idle = isListening && isBusy == false
            await nap.sleep(seconds: seconds(idle ? safety : Self.interval(local: interval, hostIsLocal: isLocal())))
            if Task.isCancelled { return }
            if isListening == false {
                await refresh()
                await followNotices(safety: safety)
            }
            if clones.contains(where: { $0.state == .cloning }) { await refreshClones() }
            if measuring.isEmpty == false { await refreshDisk(.read, of: Array(measuring)) }
        }
    }

    /// Starts listening for the host's notices, once. From then on the list is read when the host says it changed, when the connection is subscribed again
    /// and every `safety`. A host that cannot be asked now is asked again by the caller at its pace.
    public func followNotices(safety: Duration = ProjectsModel.safetyWait) async {
        if let starting = follows.starting {
            await starting.value
            return
        }
        guard follows.listener == nil else { return }
        let start = Task { @MainActor [weak self] in
            guard let self else { return }
            guard let notices = await host.projectNotices() else { return }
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
                // the host stopped pushing (or the model stopped listening): the followers ask again at a pace until it is listened to again
                self?.follows.listener = nil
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
