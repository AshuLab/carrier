import Foundation

// The last snapshot the engine sent, kept in the Carrier folder so Fleet stopped still shows its epics, also after the app opens again.

struct KeptSnapshot: VersionedState {
    static let currentSchemaVersion = 1
    var schemaVersion = currentSchemaVersion
    /// The Carrier folder it was read in: a file copied from another one is not shown.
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

    public init(places: CarrierPlaces) {
        folder = places.folder
        file = StateFile(fileURL: URL(fileURLWithPath: places.fleetSnapshot), label: "fleet-snapshot")
        if case .loaded(let read) = file.loadResult(), read.folder == places.folder { kept = read.snapshot }
    }

    public mutating func hear(_ state: ConnectionState) {
        guard case .running(let snapshot) = state else { return }
        kept = snapshot
        // every poll moves the clock: that alone is written once a minute
        if let saved, snapshot.now - saved.now < 60_000, still(saved) == still(snapshot) { return }
        if file.save(KeptSnapshot(folder: folder, snapshot: snapshot)) { saved = snapshot }
    }

    private func still(_ snapshot: PanelSnapshot) -> PanelSnapshot {
        var snapshot = snapshot
        (snapshot.now, snapshot.nextCheckAt, snapshot.engine, snapshot.watched) = (0, nil, nil, nil)
        return snapshot
    }

    /// A live snapshot wins; an engine that is off, or not heard from yet, shows the kept one without what only a running engine knows.
    public func shown(_ state: ConnectionState?) -> ShownSnapshot? {
        switch state {
        case .running(let snapshot)?: return ShownSnapshot(snapshot: snapshot, off: false)
        case .incompatible?: return nil
        case .stopped?, nil:
            guard var snapshot = kept else { return nil }
            (snapshot.problem, snapshot.nextCheckAt, snapshot.sessions) = (nil, nil, nil)
            return ShownSnapshot(snapshot: snapshot, off: true)
        }
    }
}
