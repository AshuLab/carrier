import Foundation

/// The five steps of the first-run flow, in the order the person sees them.
public enum OnboardingStep: Int, CaseIterable, Sendable {
    case welcome, look, tools, permissions, done

    public static var first: OnboardingStep { allCases[0] }
    public static var last: OnboardingStep { allCases[allCases.count - 1] }

    /// The step after this one; nil on the last.
    public var next: OnboardingStep? { OnboardingStep(rawValue: rawValue + 1) }
    /// The step before this one; nil on the first.
    public var previous: OnboardingStep? { OnboardingStep(rawValue: rawValue - 1) }

    /// Where the step stands, counting from 1: the welcome is 1 and the last is `count`.
    public var position: Int { rawValue + 1 }
    public static var count: Int { allCases.count }

    /// "Step 2 of 5", for VoiceOver.
    public func positionText(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        Copy.onboardingStepPosition(step: position, total: Self.count, bundle: bundle, locale: locale)
    }
}

/// Which way the last move went, so the view slides the new step in from the side it came from.
public enum OnboardingDirection: Sendable { case forward, back }

/// How the flow ended; both mean the person has seen it, so it does not open by itself again.
public enum OnboardingExit: Sendable { case finished, skipped }

/// The step the person is on and the way the last move went.
public struct OnboardingProgress: Equatable, Sendable {
    public private(set) var step: OnboardingStep
    public private(set) var direction: OnboardingDirection

    public init(step: OnboardingStep = .first, direction: OnboardingDirection = .forward) {
        self.step = step
        self.direction = direction
    }

    /// Moves to the next step; false, and nothing changes, on the last (where Start using Carrier ends the flow).
    @discardableResult
    public mutating func advance() -> Bool {
        guard let next = step.next else { return false }
        step = next
        direction = .forward
        return true
    }

    /// Moves to the previous step; false, and nothing changes, on the first.
    @discardableResult
    public mutating func goBack() -> Bool {
        guard let previous = step.previous else { return false }
        step = previous
        direction = .back
        return true
    }
}

/// What Carrier cannot start a session without: Node.js (the engine runs under the person's own), git, and at least one agent.
public enum OnboardingMissing: Sendable { case node, git, agent }

/// What is missing for a session to start, in the order the step lists it (Node.js, git, an agent), from whether each is ready.
/// Empty means all set; the GitHub CLI is optional and is not asked.
public func onboardingMissing(nodeReady: Bool, gitReady: Bool, agentReady: Bool) -> [OnboardingMissing] {
    var missing: [OnboardingMissing] = []
    if nodeReady == false { missing.append(.node) }
    if gitReady == false { missing.append(.git) }
    if agentReady == false { missing.append(.agent) }
    return missing
}

/// The title of the last step: "You're all set", or "Almost there" while something is missing.
public func onboardingDoneTitle(missing: [OnboardingMissing], bundle: Bundle? = nil, locale: Locale = .current) -> String {
    missing.isEmpty
        ? Copy.onboardingDoneTitle(bundle: bundle, locale: locale)
        : Copy.onboardingAlmostTitle(bundle: bundle, locale: locale)
}

/// The line under that title: how it fits together, or what to install, named in the language's own list ("git and an agent").
public func onboardingDoneLead(missing: [OnboardingMissing], bundle: Bundle? = nil, locale: Locale = .current) -> String {
    guard missing.isEmpty == false else { return Copy.onboardingDoneLead(bundle: bundle, locale: locale) }
    let names = missing.map { item in
        let which: Copy.OnboardingMissingName = switch item {
        case .node: .node
        case .git: .git
        case .agent: .agent
        }
        return Copy.onboardingMissingName(which: which, minimum: nodeMinimumMajor, bundle: bundle, locale: locale)
    }
    return Copy.onboardingAlmostLead(names: names.formatted(.list(type: .and).locale(locale)), bundle: bundle, locale: locale)
}
