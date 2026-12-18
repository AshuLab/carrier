import Foundation

// The steps of Fleet's setup wizard and where the person is in them (docs/adr/0088): the same shape as `OnboardingProgress`, with a step that is only there in Bots mode.

public enum FleetStep: Equatable, Sendable {
    /// Me or Bots.
    case who
    /// The identity of each role: only in Bots mode, where there is a choice.
    case ids
    case providers
    case repos
    case summary
}

public struct FleetSetupFlow: Equatable, Sendable {
    public private(set) var step: FleetStep
    public private(set) var direction: OnboardingDirection
    /// The steps depend on it: choosing Bots on the first step adds one.
    public private(set) var mode: FleetMode

    public init(mode: FleetMode = .me, step: FleetStep = .who, direction: OnboardingDirection = .forward) {
        (self.mode, self.step, self.direction) = (mode, step, direction)
    }

    /// The steps for a mode, in the order the person sees them.
    public static func steps(_ mode: FleetMode) -> [FleetStep] {
        mode == .bots ? [.who, .ids, .providers, .repos, .summary] : [.who, .providers, .repos, .summary]
    }

    public var steps: [FleetStep] { Self.steps(mode) }

    /// Where the step stands, counting from 1.
    public var position: Int { (steps.firstIndex(of: step) ?? 0) + 1 }
    public var total: Int { steps.count }
    public var isFirst: Bool { position == 1 }
    public var isLast: Bool { position == total }

    /// Skip the rest (save with the defaults) is offered from the second step until the last, where Finish says the same.
    public var skipAvailable: Bool { position >= 2 && isLast == false }

    /// "Step 2 of 5", for VoiceOver and the line under the step.
    public func positionText(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        Copy.onboardingStepPosition(step: position, total: total, bundle: bundle, locale: locale)
    }

    /// Changes the mode, which only the first step does: from another step the steps already passed would not be the new mode's.
    public mutating func choose(_ mode: FleetMode) {
        guard step == .who else { return }
        self.mode = mode
    }

    /// Moves to the next step; false, and nothing changes, on the last (where Finish ends the flow).
    @discardableResult
    public mutating func advance() -> Bool {
        guard isLast == false else { return false }
        step = steps[position]
        direction = .forward
        return true
    }

    /// Moves to the previous step; false, and nothing changes, on the first.
    @discardableResult
    public mutating func goBack() -> Bool {
        guard isFirst == false else { return false }
        step = steps[position - 2]
        direction = .back
        return true
    }
}
