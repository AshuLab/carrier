import Foundation

/// Keeps the system's activity in step with what this Mac's engine says: one while an epic is under way, told of a change only when what it shows differs (docs/macos/fleet.md#the-fleet-activity).
/// It lives as long as the app, with its window closed too.
@MainActor public final class FleetActivityKeeper {
    private let system: any FleetActivitySystem
    private let now: () -> Date
    private let words: (bundle: Bundle?, locale: Locale)
    private let log: (String) -> Void
    /// What should be on show; nil with nothing under way.
    private var wanted: FleetActivity?
    /// What the system shows; nil while it has no activity of ours.
    private var shown: FleetActivityContent?
    private var windowOnScreen = false
    /// The person took the activity away: it stays away until nothing is under way.
    private var dismissed = false

    public init(
        system: any FleetActivitySystem, now: @escaping () -> Date = Date.init, bundle: Bundle? = nil, locale: Locale = .current,
        log: @escaping (String) -> Void = { FileHandle.standardError.write(Data("carrier: \($0)\n".utf8)) }
    ) {
        (self.system, self.now, self.log) = (system, now, log)
        words = (bundle, locale)
        system.endLeftovers()
        system.onLoss = { [weak self] in self?.lost($0) }
    }

    public func hear(_ state: ConnectionState) {
        let before = wanted?.content
        wanted = if case .running(let snapshot) = state { fleetActivity(snapshot, now: now(), bundle: words.bundle, locale: words.locale) } else { nil }
        guard let wanted else {
            dismissed = false
            return end()
        }
        guard shown != nil else {
            // a start that was refused is not tried again for the same news: the window coming on screen is what tries it
            if wanted.content != before { start() }
            return
        }
        guard shown != wanted.content else { return }
        shown = wanted.content
        system.update(wanted)
    }

    /// Whether a window of the app is on screen, covered by others or not; told each time something of the windows changes.
    public func windows(onScreen: Bool) {
        windowOnScreen = onScreen
        start()
    }

    /// The app is quitting.
    public func quit() {
        wanted = nil
        end()
        system.finish()
    }

    private func start() {
        guard let wanted, shown == nil, windowOnScreen, dismissed == false else { return }
        switch system.start(wanted) {
        case .started: shown = wanted.content
        case .needsWindow: break
        case .refused(let reason): log("the Fleet activity did not start: \(reason)")
        }
    }

    private func end() {
        guard shown != nil else { return }
        shown = nil
        system.end()
    }

    private func lost(_ loss: FleetActivityLoss) {
        shown = nil
        switch loss {
        case .ended: start()
        case .dismissed: dismissed = wanted != nil
        }
    }
}
