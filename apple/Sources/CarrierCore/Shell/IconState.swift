import Foundation

/// What the menu bar icon draws, derived from the connection and the snapshot.
public struct IconState: Equatable {
    public var connected: Bool   // false when Carrier is stopped or an incompatible version
    public var working: Int      // epics with status running, written beside the logo when there are any
    public var attention: Int    // epics needing a person, plus 1 when the snapshot has a problem
    /// Chat sessions that need a person on a host that answers and is not muted (`sessionsNeedingYou`, the Dock badge's rule). They light the same orange dot; the count stays the epics'.
    public var sessionsWaiting = 0
    public var animates: Bool    // whether the logo's trail may move
    public var awake = false     // the Mac is being kept awake (Keep awake), drawn as a small cup after the rest
    public var call: CallIcon?   // the voice call under way, drawn as a dark pill

    public init(connected: Bool = false, working: Int = 0, attention: Int = 0, sessionsWaiting: Int = 0, animates: Bool = true) {
        self.connected = connected
        self.working = working
        self.attention = attention
        self.sessionsWaiting = sessionsWaiting
        self.animates = animates
    }

    public init(_ state: ConnectionState, animates: Bool = true) {
        guard case .running(let snapshot) = state else {
            self.init(animates: animates)
            return
        }
        self.init(
            connected: true,
            working: snapshot.epics.filter { $0.status == .running }.count,
            attention: snapshot.epics.filter { $0.status == .needsHuman }.count + (snapshot.problem == nil ? 0 : 1),
            animates: animates
        )
    }

    /// The orange dot. A call that asks for permission does not light it: its pill turns orange.
    public var dot: Bool { attention > 0 || sessionsWaiting > 0 }

    /// The two stripes of the logo's trail blink one after the other while epics run.
    public var trailMoves: Bool { animates && working > 0 }
}
