import Foundation

/// What the pieces of a fold card (`FoldCard` in CarrierUI) say without drawing: the state a line shows at its start, the times at its right, and
/// what a run that ends leaves behind. Kept here so it is tested, and so a view only draws.

/// The colour of a mark or a word that is a state, as the card's views map it to the theme.
public enum FoldTone: Equatable, Sendable { case good, warning, bad, quiet }

/// What the lead of a card's line says. `thinking` and `running` are a live run's; the others are how it ended, or what a card that never ran is.
public enum FoldStatus: Equatable, Sendable {
    case none, thinking, running, waiting, done, failed, stopped
    /// An icon of its own in a tone, for a card whose state is not one of the above (a result that is ready, or that needs the person).
    case mark(AppIcon, FoldTone)
}

/// A card that is live: the agent works in it, so its edge glows and its words roll. `waiting` is a card that waits for the person (the edge is
/// lit in amber and breathes), `erred` a run that is failing (the edge is red).
public struct FoldLive: Equatable, Sendable {
    public var waiting: Bool
    public var erred: Bool

    public init(waiting: Bool = false, erred: Bool = false) { (self.waiting, self.erred) = (waiting, erred) }

    /// The lead while live: waiting for the person wins over what the caller says it is doing.
    public func lead(_ status: FoldStatus) -> FoldStatus { waiting ? .waiting : status }
}

/// The times at the right of a line: one that stands (`fixed`), or the ones of a run that goes, read at each tick of a clock.
public enum FoldTime {
    case fixed(ms: Int)
    case live((_ now: Int) -> LiveTimer)

    /// The turn's time with the one of what it waits on beside it while that is shorter, or the turn's alone when `since` is nil. A call that has run for
    /// more than `slowAfterMs` is slow (exactly that is not), and a card says it in amber. Every time is in milliseconds since the epoch.
    public static func running(since: Int?, turnSince: Int, slowAfterMs: Int? = nil) -> FoldTime {
        .live { now in
            let turn = max(0, now - turnSince)
            guard let since else { return LiveTimer(primaryMs: turn, turnMs: nil, slow: false) }
            let own = max(0, now - since)
            return LiveTimer(primaryMs: own, turnMs: turn > own ? turn : nil, slow: slowAfterMs.map { own > $0 } ?? false)
        }
    }
}

/// What the lead of a line shows when a live run has just ended, and for how long what it leaves stays.
public enum FoldFinish {
    /// The edge's glow is kept this long after the run ends, so it fades out and does not vanish.
    public static let glowFade: TimeInterval = 0.55
    /// A tick that a run leaves stays this long after the glow is gone, then gives its place back.
    public static let tickHold: TimeInterval = 0.7

    /// `status` is what the caller says the card is once the run is over. A status of its own stays. With none, a run that was live leaves a tick that gives
    /// its place back (`fades`), a red mark if it failed, and a card that never ran leaves nothing.
    public static func lead(wasLive: Bool, status: FoldStatus, erred: Bool) -> (shown: FoldStatus, fades: Bool) {
        if status != .none { return (status, false) }
        guard wasLive else { return (.none, false) }
        return erred ? (.failed, false) : (.done, true)
    }
}
