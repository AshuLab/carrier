import Foundation

// Where Fleet stands, for the sidebar row, the Fleet home and the Start Carrier item (docs/adr/0088): one answer from what the app knows of `engine.json` and of the engine.
// The words of the badge are the Carrier card's (`carrierCardState`), so the row and the card never say two things.

public enum FleetState: Equatable, Sendable {
    /// The host answered that there is no `engine.json`: the setup wizard is the detail pane.
    case notSet
    /// There is a file the engine would not load.
    case invalid
    /// The engine is stopped and something is in the way of starting it.
    case stoppedMissing([FleetMissing])
    case stoppedReady
    /// The engine answers and has no problem, idle, working or paused.
    case running
    /// The engine answers with a problem, or the app cannot read what it says.
    case attention

    /// `facts.config` says whether there is a file; `configExisted`: the host had one the last time it answered, for when it does not answer now. `missingTools` is what `startMissing` says.
    public init(connection: ConnectionState?, facts: FleetFacts, configExisted: Bool = false, missingTools: [String] = []) {
        let config = facts.config
        switch (config, connection) {
        case (.invalid, _): self = .invalid
        case (.notSet, _): self = .notSet
        case (_, .running(let snapshot)?): self = snapshot.problem == nil ? .running : .attention
        case (_, .incompatible?): self = .attention
        default:
            var reasons: [FleetMissing] = []
            if facts.identityMissing { reasons.append(.identity) }
            if case .set(let file) = config, file.repos.isEmpty { reasons.append(.repos) }
            reasons += missingTools.map(FleetMissing.tool)
            if case .unknown = config, configExisted == false {
                self = .notSet
            } else {
                self = reasons.isEmpty ? .stoppedReady : .stoppedMissing(reasons)
            }
        }
    }

    /// The Start Carrier item can start the engine: it is stopped and nothing is missing.
    public var canStart: Bool { self == .stoppedReady }

    /// The row's capsule and slots: the Carrier card's for how the engine runs (Running, Idle, Paused), Stopped, Problem, or Connecting while the app has not heard from the engine.
    /// A Fleet with no file or one that cannot be read has no slots to show; a stopped one has those it last reported (`lastTotal`).
    public func card(_ connection: ConnectionState?, lastTotal: Int? = nil) -> CarrierCardState {
        switch self {
        case .running, .attention: carrierCardState(connection)
        case .invalid: CarrierCardState(kind: .problem, slots: nil)
        case .notSet: CarrierCardState(kind: connection == nil ? .connecting : .stopped, slots: nil)
        case .stoppedMissing, .stoppedReady: carrierCardState(connection == nil ? nil : .stopped, lastTotal: lastTotal)
        }
    }

    /// The word of the capsule badge.
    public func badge(_ connection: ConnectionState?, lastTotal: Int? = nil, bundle: Bundle? = nil, locale: Locale = .current) -> String {
        card(connection, lastTotal: lastTotal).title(bundle: bundle, locale: locale)
    }
}
