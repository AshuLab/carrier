import Foundation
import Synchronization

/// The sessions as of one read of the host.
public struct SessionsUpdate: Equatable, Sendable {
    public let active: [SessionRecord]
    public let archived: [SessionRecord]
    /// The host's unsent New session drafts (ADR 0110), newest first.
    public let newDrafts: [NewSessionDraftRecord]
    /// The host did not answer this time: the lists are the last good ones (empty when none was ever read), never an empty list the host did not say.
    public let stale: Bool
    /// Both lists were read in this cycle and the host answered: what the terminals' pruning needs to see a session gone for good.
    public let authoritative: Bool
    /// The last update, given again to someone who just began to listen: not a read made for them, so it is not authoritative.
    public let replayed: Bool
    /// When the read began: a list read before something happened cannot say how it came out.
    public let readAt: Date
    /// What the miss of a stale update was (the host did not answer, refused the token, has no sessions service running); nil for an update the host answered.
    public let miss: HostReach?
    /// The lists are the ones kept on disk (`HostListsCache`): the host has not answered one in this run. They are stale, and `miss` says whether it was asked and did not.
    public let kept: Bool

    public init(
        active: [SessionRecord], archived: [SessionRecord], newDrafts: [NewSessionDraftRecord] = [], stale: Bool = false, authoritative: Bool = false, replayed: Bool = false, readAt: Date = Date(), miss: HostReach? = nil, kept: Bool = false
    ) {
        (self.active, self.archived, self.newDrafts, self.stale, self.authoritative, self.replayed, self.readAt, self.miss) = (active, archived, newDrafts, stale, authoritative, replayed, readAt, miss)
        self.kept = kept
    }

    /// This update given again to someone who just began to listen: not a read made for them, so it is not authoritative.
    public var replayedCopy: SessionsUpdate { SessionsUpdate(active: active, archived: archived, newDrafts: newDrafts, stale: stale, replayed: true, readAt: readAt, miss: miss, kept: kept) }
}

/// The wait before the next read of the sessions: the pace while the host answers, and once for each read in a row that failed, double the last wait
/// (the first miss waits twice the pace: 4 seconds at a pace of 2), up to 10 seconds while someone can see the window (a host restarted by hand shows
/// within that, as the window's own poll did) and up to 30 when nobody can.
func sessionsPollWait(pace: TimeInterval, failures: Int, looking: Bool) -> TimeInterval {
    failures == 0 ? pace : min(pace * Double(1 << min(failures, 5)), looking ? 10 : 30)
}

/// The rules for reading the sessions. The active list is read every time. The archived one every `archivedEvery` seconds (the host builds all of
/// it each time), at once after an archive, a restore or a delete of the app's own (`invalidateArchived`), and when a session leaves the active list
/// without being in the archived one (something other than the app archived or deleted it: the terminals of a session are pruned only once the
/// archived list has answered for it). A host that does not answer changes nothing: the lists stay as they were, and the archived one is read
/// again when it answers; one that fails only on the archived list keeps the archived rows it had.
final class SessionsReader: Sendable {
    private struct State {
        var active: [SessionRecord] = []
        var archived: [SessionRecord] = []
        var newDrafts: [NewSessionDraftRecord] = []
        var archivedAt: Date?
        /// The ids the last active list had: one that is gone from it and is not in the archived list was archived or deleted by something other than the app.
        var activeIds: Set<String> = []
        var invalidated = false
    }

    private let archivedEvery: TimeInterval
    private let now: @Sendable () -> Date
    private let state = Mutex(State())

    init(archivedEvery: TimeInterval = 60, now: @escaping @Sendable () -> Date = { Date() }) {
        self.archivedEvery = archivedEvery
        self.now = now
    }

    /// The archived list is read again at the next `read`, whatever its age. Callable from any thread.
    func invalidateArchived() { state.withLock { $0.invalidated = true } }

    /// One cycle through `list`; the failure is what the host's miss was, for whoever tells it.
    func read(_ list: (Bool) async throws -> [SessionRecord]) async -> (update: SessionsUpdate, failure: Error?) {
        await readWithDrafts { archived in (try await list(archived), []) }
    }

    func readWithDrafts(_ list: (Bool) async throws -> (sessions: [SessionRecord], newDrafts: [NewSessionDraftRecord])) async -> (update: SessionsUpdate, failure: Error?) {
        let signpost = Signposts.poll.beginInterval("sessions poll", id: Signposts.poll.makeSignpostID())
        var outcome = "failed"
        defer { Signposts.poll.endInterval("sessions poll", signpost, "\(outcome, privacy: .public)") }
        let started = now()
        let active: [SessionRecord]
        let newDrafts: [NewSessionDraftRecord]
        do {
            let page = try await list(false)
            active = page.sessions
            newDrafts = page.newDrafts
        } catch {
            let last = state.withLock { state in
                state.archivedAt = nil
                return state
            }
            return (SessionsUpdate(active: last.active, archived: last.archived, newDrafts: last.newDrafts, stale: true, readAt: started), error)
        }
        let (due, invalidated, gone) = state.withLock { state in
            let invalidated = state.invalidated
            state.invalidated = false
            let gone = state.activeIds.subtracting(active.map(\.id)).subtracting(state.archived.map(\.id))
            let aged = state.archivedAt.map { now().timeIntervalSince($0) >= archivedEvery } ?? true
            return (invalidated || !gone.isEmpty || aged, invalidated, gone)
        }
        var refreshed = false
        if due {
            if let listed = try? await list(true) {
                state.withLock {
                    $0.archived = listed.sessions
                    $0.archivedAt = now()
                }
                refreshed = true
            } else if invalidated {
                invalidateArchived() // the app asked for a read and it failed: asked again at the next cycle
            }
        }
        let archived = state.withLock { state in
            state.active = active
            state.newDrafts = newDrafts
            // what left the active list is remembered until the archived list has answered for it
            if refreshed || gone.isEmpty { state.activeIds = Set(active.map(\.id)) }
            return state.archived
        }
        outcome = "ok"
        return (SessionsUpdate(active: active, archived: archived, newDrafts: newDrafts, authoritative: refreshed, readAt: started), nil)
    }
}
