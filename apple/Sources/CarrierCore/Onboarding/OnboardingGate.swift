import Foundation

/// What the app does with the first-run flow when it opens.
public enum OnboardingLaunch: Equatable, Sendable {
    /// The window opens on the flow, and finishing it lands on New session.
    case show
    /// A person who has already seen it, or a scripted run: the window opens as it always did.
    case skip
    /// A person who used Carrier before the flow existed: nothing is shown, and it is marked as seen so it never opens by itself.
    case markSeen
}

/// Whether Carrier has been opened on this Mac before: the setup its first launch saves (`SetupStore.load`) is there, which every release since 0.1.0 writes during its first launch.
/// It has to be read before this launch's own first-launch detection saves it, or every clean install would look like one that was used.
public func onboardingUsedBefore(savedSetup: SetupSettings?) -> Bool { savedSetup != nil }

/// The rule at launch: the flow opens by itself for a person who has not finished it and either never used Carrier before it existed, or already saw it begin (`started`: a clean install saves its setup on the first launch, so quitting mid-flow would otherwise look like an existing install).
/// An install that used Carrier before the flow existed and never started it is marked as seen and sees nothing.
/// `forced` is `--onboarding`, which shows it whatever else is true; `scripted` is a `--fixture`, `--selftest` or `--smoke-window` run, which never shows it unless it is forced, so the checks that script the window keep passing.
public func onboardingLaunch(completed: Bool, started: Bool, usedBefore: Bool, forced: Bool, scripted: Bool) -> OnboardingLaunch {
    if forced { return .show }
    if scripted || completed { return .skip }
    return usedBefore && started == false ? .markSeen : .show
}
