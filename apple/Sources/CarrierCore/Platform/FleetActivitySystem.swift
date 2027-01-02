import Foundation

/// What came of asking the system for an activity.
public enum FleetActivityStart: Equatable, Sendable {
    case started
    /// macOS starts one only while a window of the app is on screen: no error, and the window coming back is what tries again.
    case needsWindow
    /// The person does not allow Carrier's activities in the system's settings: `onAllowance` says when they do.
    case notAllowed
    case refused(String)
}

/// Why an activity is gone that Carrier did not end.
public enum FleetActivityLoss: Sendable {
    /// The system ended it: it reached the longest life it gives one.
    case ended
    /// The person took it away.
    case dismissed
}

/// The one activity the system keeps for Carrier. The app's is ActivityKit (`Carrier/Platform/SystemFleetActivity.swift`), the tests of `FleetActivityKeeper` take a fake.
/// What is asked is done in the order it was asked.
@MainActor public protocol FleetActivitySystem: AnyObject {
    /// Called when the activity is gone and nobody here ended it; never for one that `end` was asked of, however late the system tells it.
    var onLoss: @MainActor (FleetActivityLoss) -> Void { get set }
    /// Called when the system says whether the person allows Carrier's activities in its settings; it may say the same twice.
    var onAllowance: @MainActor (Bool) -> Void { get set }
    /// Ends the ones an earlier run left, which died without ending them.
    func endLeftovers()
    func start(_ activity: FleetActivity) -> FleetActivityStart
    /// Never one that opens it: macOS sounds with each, and it would show the epic on a shared screen (docs/specs/fleet-live-activity.md).
    func update(_ activity: FleetActivity)
    func end()
    /// Waits until what was asked is done, for a process that is about to end.
    func finish()
}
