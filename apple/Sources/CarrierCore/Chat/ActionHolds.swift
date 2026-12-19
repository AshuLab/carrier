import Foundation

/// What a conversation remembers so that a second tap, or the feed's next scroll tick, does not ask the host the same thing twice.
struct ActionHolds {
    /// The read of older events that is in progress (`loadOlder`): another asks wait for it.
    var olderRead: Task<Bool, Never>?
    /// When the last read of older events failed: it is not asked again for `olderPause`.
    var olderFailed: ContinuousClock.Instant?
    var olderPause: Duration = .seconds(5)
    /// The approvals whose answer was sent and not refused: one still among the pending ones (the round that reads the answer back may be running already) is answered, and takes no more (`ConversationModel.isAnswering`).
    var answered: Set<String> = []
    /// A retry of a refused message is on its way: a second tap on Try again sends nothing.
    var retrying = false
}
