import Foundation

// The feed of an open conversation (docs/research/where-the-feed-can-be-cut.md): the stretches of events before the newest cut are made once (`sealed`), the newest
// stretch on each change, and the pass runs off the main thread: the main thread takes the events at the start and assigns what came out (`apply`).

extension ConversationModel {
    /// Makes everything of the events again off the main thread, and assigns it. One at a time, in the order asked: a change that comes while one is made waits for it.
    func remake() async {
        let previous = making
        let mine = Task { @MainActor in
            await previous?.value
            await makeUntilCurrent()
        }
        making = mine
        await mine.value
    }

    /// The same on the calling thread, for what the view asks as it appears (`show(firstMessage:)`); what is being made off the main thread meanwhile is made again.
    func remakeNow() {
        feedEpoch += 1
        apply(makeFeed(feedJob()))
    }

    /// What the events held up to here no longer start the same (older ones came in front, or none are held): the sealed part is made again.
    func resetSealed() {
        sealed = FeedPiece()
        sealedCount = 0
        feedEpoch += 1
    }

    private func makeUntilCurrent() async {
        while true {
            let epoch = feedEpoch
            let job = feedJob()
            let made = await Task.detached(priority: .userInitiated) { makeFeed(job) }.value
            // the events or what is sealed changed while it was made: this one is out of date
            guard epoch == feedEpoch else { continue }
            apply(made)
            return
        }
    }

    func feedJob() -> FeedJob {
        var held = FeedPiece()
        (held.rows, held.forkPoints, held.ended, held.taskIds, held.times, held.mentions) = (rows, forkPoints, ended, subagentTasks, times, mentions)
        return FeedJob(
            events: events, earlier: earlierWork, sealed: sealed, sealedCount: sealedCount, streaming: streaming, pending: pending, working: working,
            outgoing: outgoing, firstMessage: firstMessage, openCall: openCall, held: held
        )
    }

    /// The main thread's part of a change: assigns what the pass made.
    func apply(_ made: FeedMade) {
        let signpost = Signposts.feed.beginInterval("feed apply")
        defer { Signposts.feed.endInterval("feed apply", signpost, "\(made.rows.count) rows") }
        feedWork += made.work
        // What this replaces is freed by another thread, and not by this one: freeing the rows and tables of a long history is work that grows with it (the value is built
        // in the capture so no local holds it, and this thread never frees it last).
        Task.detached(priority: .utility) { [replaced = (rows, forkPoints, ended, subagentTasks, launched, times, mentions, sealed)] in withExtendedLifetime(replaced) {} }
        sealed = made.sealed
        sealedCount = made.sealedCount
        if made.quotaError { onQuotaError?() }
        // only what differs is assigned (the pass compared it off the main thread): a streamed update changes the text of `streamed` and nothing here
        if made.changes.contains(.rows) { rows = made.rows }
        if made.openCall == openCall { assign(\.openSubagent, made.openSubagent) }
        if made.changes.contains(.forkPoints) { forkPoints = made.piece.forkPoints }
        if made.changes.contains(.ended) { ended = made.piece.ended }
        if made.changes.contains(.taskIds) { subagentTasks = made.piece.taskIds }
        launched = made.piece.launched
        if made.changes.contains(.times) { times = made.piece.times }
        assign(\.turnStart, made.piece.turnStart)
        if made.changes.contains(.mentions) { mentions = made.piece.mentions }
        if streamed.text != made.streamed { streamed.text = made.streamed }
        rebuildSubagents()
    }

    /// What the row keeps for itself (`FeedRowState`): it is here and not in the row's view, so it is there when the row comes back.
    public func state(ofRow id: String) -> FeedRowState {
        if let held = rowStates[id] { return held }
        let made = FeedRowState()
        rowStates[id] = made
        return made
    }

    /// Writes an observed property only when the value differs: one written with what it holds wakes every view that reads it all the same.
    func assign<Value: Equatable>(_ path: ReferenceWritableKeyPath<ConversationModel, Value>, _ value: Value) {
        if self[keyPath: path] != value { self[keyPath: path] = value }
    }
}
