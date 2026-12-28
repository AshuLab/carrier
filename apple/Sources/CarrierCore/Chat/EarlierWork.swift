import Foundation

// What ended in a session before the events a conversation holds: the host gives it whole (`endedWork`), as the Subagents and Processes lists count all of the session
// and the feed holds only its end. The feed itself never draws it.

/// What `endedWork` answers: the processes that ended and the start and end of each subagent of the whole session, oldest first, and the ids Clear hid.
public struct EndedWork: Decodable, Equatable, Sendable {
    public let events: [ChatEvent]
    public let cleared: [String]

    public init(events: [ChatEvent], cleared: [String]) {
        (self.events, self.cleared) = (events, cleared)
    }
}

extension FeedPiece {
    /// Puts in the lists what the `earlier` events say; a subagent that began in them and went on in `events` is made of both.
    mutating func join(earlier: [ChatEvent], events: [ChatEvent], working: Bool) {
        let held = Set(ended.map(\.id))
        ended += endedProcesses(in: earlier).filter { held.contains($0.id) == false }
        taskIds.formUnion(earlier.compactMap { $0.kind == "task" ? $0.taskId : nil })
        let began = Set(earlier.compactMap { $0.kind == "task" ? $0.callId : nil })
        let all = earlier + events.filter { $0.kind == "task" && began.contains($0.callId ?? "") }
        launched = launchedSubagents(in: all, rows: chatFeed(all, working: working), working: working) + launched.filter { began.contains($0.subagent.id) == false }
    }
}

extension ConversationModel {
    /// The work that ended before the first event held.
    var earlierWork: [ChatEvent] {
        guard let first = events.first?.id else { return [] }
        return endedWork.events.filter { $0.id < first }
    }

    /// Reads it from a host that keeps it, once and each time what was cleared there changes; `revision` is nil from a host that does not.
    func readEndedWork(_ revision: Int?) async {
        guard let revision, revision != endedWork.revision else { return }
        do {
            let work = try await owner().endedWork(sessionId)
            endedWork = (work.events, revision)
            assign(\.cleared, cleared.union(work.cleared))
            await remake()
        } catch {
            // the next round asks again
            log("session \(sessionId): its ended work was not read: \(Self.words(error))")
        }
    }

    /// Hides what ended from the lists, here at once and in the host, which keeps it for every device; a host that does not keep it brings it back when the conversation is opened again.
    func clear(_ ids: [String]) {
        guard ids.isEmpty == false else { return }
        cleared.formUnion(ids)
        guard endedWork.revision != nil else { return }
        Task {
            do { try await owner().clearWork(sessionId, ids: ids) } catch { _ = report(error, "clear the ended work") }
        }
    }

    /// Reads older events until the start of a subagent is held, for its view to show all it did.
    func loadStart(of call: String) async {
        guard let start = endedWork.events.first(where: { $0.kind == "task" && $0.callId == call })?.id else { return }
        while let first = events.first?.id, first >= start, hasOlder {
            if let running = holds.olderRead { _ = await running.value } else { await loadOlder() }
            if events.first?.id == first { return }
        }
    }
}
