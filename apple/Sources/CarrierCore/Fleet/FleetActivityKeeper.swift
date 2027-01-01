import Foundation

/// Keeps the system's activity in step with what this Mac's engine says: one while an epic is under way, told of a change only when what it shows differs (docs/macos/fleet.md#the-fleet-activity).
/// It lives as long as the app, with its window closed too.
@MainActor public final class FleetActivityKeeper {
    /// How long the activity outlives the engine's silence: a lost connection or an engine that restarts comes back in seconds, and macOS would not let another start with the window closed.
    static let grace: TimeInterval = 60
    private let system: any FleetActivitySystem
    private let now: () -> Date
    private let words: (bundle: Bundle?, locale: Locale)
    private let log: (String) -> Void
    private let after: (TimeInterval, @escaping @MainActor () -> Void) -> Void
    /// What should be on show; nil with nothing under way, and while the engine says nothing.
    private var wanted: FleetActivity?
    /// What the system shows; nil while it has no activity of ours.
    private var shown: FleetActivityContent?
    private var windowOnScreen = false
    /// The switch of Settings › Notifications.
    private var isOn = true
    /// Whether the person allows it in the system's settings; while they do not, nothing is asked of the system.
    private var isAllowed = true
    /// The person took the activity away: it stays away until nothing is under way.
    private var dismissed = false
    /// Which silence of the engine is being waited out; nil while it answers or the wait is over.
    private var silence: Int?
    private var silences = 0
    /// Until when a stop of Fleet is the person's own, asked for in this app; nil when none was.
    private var stopAskedUntil: Date?

    public init(
        system: any FleetActivitySystem, now: @escaping () -> Date = Date.init, bundle: Bundle? = nil, locale: Locale = .current,
        log: @escaping (String) -> Void = { FileHandle.standardError.write(Data("carrier: \($0)\n".utf8)) },
        after: @escaping (TimeInterval, @escaping @MainActor () -> Void) -> Void = { seconds, work in DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { work() } }
    ) {
        (self.system, self.now, self.log, self.after) = (system, now, log, after)
        words = (bundle, locale)
        system.endLeftovers()
        system.onLoss = { [weak self] in self?.lost($0) }
        system.onAllowance = { [weak self] in self?.allow($0) }
    }

    public func hear(_ state: ConnectionState) {
        guard case .running(let snapshot) = state else { return fellSilent() }
        silence = nil
        if stopAskedUntil != nil {
            // a stop that waits for the agents is the person's for as long as it waits
            if snapshot.isStopping { stopAskedUntil = .distantFuture } else if stopAskedUntil == .distantFuture { stopAskedUntil = nil }
        }
        let before = wanted?.content
        wanted = fleetActivity(snapshot, now: now(), bundle: words.bundle, locale: words.locale)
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

    /// The person's switch in Settings: off ends it at once, and on shows what is under way, also when they had taken the activity away.
    public func turn(on: Bool) {
        guard on != isOn else { return }
        isOn = on
        guard on else { return end() }
        dismissed = false
        start()
    }

    /// The person stops Fleet from this app: the silence that follows is its end. It lapses after half a minute, so a stop that never happens does not make the next lost connection an end.
    public func expectStop() { stopAskedUntil = now().addingTimeInterval(30) }

    /// The person asked Fleet to go on after all.
    public func expectRunning() { stopAskedUntil = nil }

    /// The app is quitting.
    public func quit() {
        wanted = nil
        end()
        system.finish()
    }

    /// The engine says nothing, or nothing this app can read: what was under way may well go on, so what is shown stays for the grace.
    private func fellSilent() {
        wanted = nil
        let asked = stopAskedUntil.map { now() < $0 } == true
        stopAskedUntil = nil
        if asked {
            silence = nil
            return end()
        }
        // each failed try to reach the engine is told too: the grace counts from the first
        guard shown != nil, silence == nil else { return }
        silences += 1
        let this = silences
        silence = this
        after(Self.grace) { [weak self] in
            guard let self, silence == this else { return }
            silence = nil
            end()
        }
    }

    private func start() {
        guard let wanted, shown == nil, isOn, isAllowed, windowOnScreen, dismissed == false else { return }
        switch system.start(wanted) {
        case .started: shown = wanted.content
        case .needsWindow: break
        case .notAllowed: allow(false)
        case .refused(let reason): log("the Fleet activity did not start: \(reason)")
        }
    }

    /// Said in the log once, when it stops being allowed. Allowed again, it shows what is under way: the system may have told its end as a dismissal.
    private func allow(_ allowed: Bool) {
        guard allowed != isAllowed else { return }
        isAllowed = allowed
        guard allowed else { return log("the Fleet activity is not shown: macOS does not allow Carrier's Live Activities") }
        dismissed = false
        start()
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
        case .dismissed: dismissed = true
        }
    }
}
