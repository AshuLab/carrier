import Foundation

// The feed of an open conversation (ADR 0095, docs/research/where-the-feed-can-be-cut.md): the stretches of events before the newest cut are made once (`sealed`), the newest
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
        FeedJob(
            events: events, sealed: sealed, sealedCount: sealedCount, streaming: streaming, pending: pending, working: working,
            outgoing: outgoing, firstMessage: firstMessage, openCall: openCall, shown: rows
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
        rows = made.rows
        if made.openCall == openCall { openSubagent = made.openSubagent }
        forkPoints = made.piece.forkPoints
        ended = made.piece.ended
        subagentTasks = made.piece.taskIds
        launched = made.piece.launched
        times = made.piece.times
        mentions = made.piece.mentions
        rebuildSubagents()
    }
}
