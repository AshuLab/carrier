import Foundation

/// The five steps of the first-run flow, in the order the person sees them.
public enum OnboardingStep: Int, CaseIterable, Sendable {
    case welcome, agents, access, look, permissions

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
