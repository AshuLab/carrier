import Foundation

// The last snapshot the engine sent, kept in the Carrier folder so Fleet stopped still shows its epics, also after the app opens again.

struct KeptSnapshot: VersionedState {
    static let currentSchemaVersion = 1
    var schemaVersion = currentSchemaVersion
    /// The Carrier folder it was read in, or on the iPhone the host it is of: a file of another one is not shown.
    var folder: String
    var snapshot: PanelSnapshot
}

/// What a front-end draws: the engine's live snapshot, or the kept one while it is off.
public struct ShownSnapshot: Equatable, Sendable {
    public var snapshot: PanelSnapshot
    public var off: Bool
}

public struct SnapshotKeeper {
    private let file: StateFile<KeptSnapshot>
    private let folder: String
    private var saved: PanelSnapshot?
    /// The last snapshot heard, else the one on disk.
    public private(set) var kept: PanelSnapshot?

    public init(places: CarrierPlaces) { self.init(file: URL(fileURLWithPath: places.fleetSnapshot), of: places.folder) }

    /// The snapshot of `owner` in `file`; nil keeps it in memory only.
    init(file url: URL?, of owner: String) {
        folder = owner
        file = StateFile(fileURL: url, label: "fleet-snapshot")
        if case .loaded(let read) = file.loadResult(), read.folder == owner { kept = read.snapshot }
    }

    public mutating func hear(_ state: ConnectionState) {
        guard case .running(let snapshot) = state else { return }
        kept = snapshot
        let copy = stored(snapshot)
        // every poll moves the clock: that alone is written once a minute
        if let saved, copy.now - saved.now < 60_000, still(saved) == still(copy) { return }
        if file.save(KeptSnapshot(folder: folder, snapshot: copy)) { saved = copy }
    }

    /// Only what is read back while the engine is off: no agent's text (it may hold a token) and nothing that moves on every poll.
    private func stored(_ snapshot: PanelSnapshot) -> PanelSnapshot {
        var snapshot = snapshot
        (snapshot.sessions, snapshot.engine, snapshot.watched, snapshot.problem, snapshot.nextCheckAt) = (nil, nil, nil, nil, nil)
        (snapshot.stopping, snapshot.canStopWhenFinished, snapshot.capabilities) = (nil, nil, nil)
        for index in snapshot.epics.indices {
            (snapshot.epics[index].lastError, snapshot.epics[index].blockerTitles) = (nil, nil)
            (snapshot.epics[index].positions, snapshot.epics[index].needsHumanOptions) = (nil, nil)
            withoutFreeText(&snapshot.epics[index])
            // Your turn orders the ones that wait by their last activity; a running one's moves all the time
            if snapshot.epics[index].status == .running { snapshot.epics[index].lastActivityAt = nil }
        }
        return snapshot
    }

    /// What the words of a stop are made of that the engine wrote itself; the others hold what an agent or its tool said.
    private static let ownParams: Set<String> = [
        "attempts", "branch", "cap", "cause", "flag", "folder", "found", "harness", "idle", "issue", "key", "label", "limit", "option", "outOptions", "pr", "profile", "ranOut", "repo", "reported", "role",
        "roles", "round", "runs", "skill", "stage", "times",
    ]

    /// Takes away why the epic stopped when an agent or its tool said it, and keeps the kind and the cause.
    private func withoutFreeText(_ epic: inout PanelEpic) {
        let params = epic.needsHumanParams ?? [:], own = params.filter { Self.ownParams.contains($0.key) }
        guard epic.needsHumanCode == nil || own.count < params.count else { return }
        let refused = epic.stopParam("detail") != nil
        (epic.needsHumanReason, epic.needsHumanParams) = (nil, epic.needsHumanCode == nil ? nil : own)
        // that there was a detail tells whose account was refused (`errorWords`)
        if refused, epic.needsHumanCode != nil { epic.needsHumanParams?["detail"] = "-" }
    }

    private func still(_ snapshot: PanelSnapshot) -> PanelSnapshot {
        var snapshot = snapshot
        snapshot.now = 0
        return snapshot
    }

    /// A live snapshot wins; a stopped engine shows the kept one without what only a running engine knows, and one not heard from yet shows nothing.
    public func shown(_ state: ConnectionState?) -> ShownSnapshot? {
        switch state {
        case .running(let snapshot)?: return ShownSnapshot(snapshot: snapshot, off: false)
        case .incompatible?, nil: return nil
        case .stopped?, .unreachable?:
            guard var snapshot = kept else { return nil }
            (snapshot.problem, snapshot.nextCheckAt, snapshot.sessions) = (nil, nil, nil)
            (snapshot.stopping, snapshot.canStopWhenFinished, snapshot.capabilities) = (nil, nil, nil)
            return ShownSnapshot(snapshot: snapshot, off: true)
        }
    }
}
