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
            // the words of a stop may be the agent's or its tool's: its kind says enough
            (snapshot.epics[index].needsHumanReason, snapshot.epics[index].needsHumanCode, snapshot.epics[index].needsHumanParams) = (nil, nil, nil)
            // Your turn orders the ones that wait by their last activity; a running one's moves all the time
            if snapshot.epics[index].status == .running { snapshot.epics[index].lastActivityAt = nil }
        }
        return snapshot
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
