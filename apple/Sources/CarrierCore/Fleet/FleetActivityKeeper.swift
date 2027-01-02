import Foundation

/// Keeps the system's activity in step with what this Mac's engine says: one while an epic is under way, told of a change only when what it shows differs (docs/macos/fleet-activity.md).
/// It lives as long as the app, with its window closed too.
@MainActor public final class FleetActivityKeeper {
    /// How long the activity outlives the engine's silence: a lost connection or an engine that restarts comes back in seconds, and macOS would not let another start with the window closed.
    static let grace: TimeInterval = 60
    private let system: any FleetActivitySystem
    private let now: () -> Date
    private let words: (bundle: Bundle?, locale: Locale)
    private let log: (String) -> Void
    /// Runs the work once so much time has passed. What it waits may leave out the time the Mac sleeps: `wake` sets every one of them again.
    private let after: (TimeInterval, @escaping @MainActor () -> Void) -> Void
    /// The engine's last news, looked at again when time alone changes what it shows; nil once its silence is over the grace.
    private var snapshot: PanelSnapshot?
    /// When it is to be looked at again; nil while no timer waits.
    private var looksAt: Date?
    /// Kept through a silence of the engine, however long: what changed in it is seen when it is back.
    private var past = FleetActivityPast()
    /// What should be on show; nil with nothing under way, and while the engine says nothing.
    private var wanted: FleetActivity?
    /// What the system shows; nil while it has no activity of ours.
    private var shown: FleetActivityContent?
    /// Until when the system believes it, as it was last told.
    private var shownUntil = Date.distantPast
    private var windowOnScreen = false
    /// The switch of Settings › Notifications.
    private var isOn = true
    /// Whether the person allows it in the system's settings; while they do not, nothing is asked of the system.
    private var isAllowed = true
    /// Why the system refused the last one, as the log said it; nil once one started.
    private var refusal: String?
    /// The person took the activity away: it stays away until nothing is under way.
    private var dismissed = false
    /// When the silence of the engine has lasted its grace; nil while it answers or the wait is over.
    private var graceEnds: Date?
    /// Until when a stop of Fleet is the person's own, asked for in this app; nil when none was.
    private var stopAskedUntil: Date?
    /// That stop waits for the agents, for as long as they take.
    private var stopWaits = false

    public init(
        system: any FleetActivitySystem, now: @escaping () -> Date = Date.init, bundle: Bundle? = nil, locale: Locale = .current,
        log: @escaping (String) -> Void = { FileHandle.standardError.write(Data("carrier: \($0)\n".utf8)) },
        after: @escaping (TimeInterval, @escaping @MainActor () -> Void) -> Void = { seconds, work in DispatchQueue.main.asyncAfter(wallDeadline: .now() + seconds) { work() } }
    ) {
        (self.system, self.now, self.log, self.after) = (system, now, log, after)
        words = (bundle, locale)
        system.endLeftovers()
        system.onLoss = { [weak self] in self?.lost($0) }
        system.onAllowance = { [weak self] in self?.allow($0) }
    }

    public func hear(_ state: ConnectionState) {
        guard case .running(let snapshot) = state else { return fellSilent() }
        graceEnds = nil
        if snapshot.isStopping == false {
            stopWaits = false
        } else if stopAskedUntil != nil, stopWaits == false {
            (stopWaits, stopAskedUntil) = (true, nil)
        }
        self.snapshot = snapshot
        past.hear(snapshot, now: now())
        look()
    }

    /// The Mac woke: what was due while it slept is done now, and the timers are set again, since they may have stood still.
    public func wake() {
        waitOut()
        looksAt = nil
        look()
    }

    /// Decides with the time that is now: a stop leaves after its hour with no news from the engine.
    private func look() {
        guard let snapshot else { return }
        let next = fleetActivity(snapshot, now: now(), past: past, bundle: words.bundle, locale: words.locale)
        lookAgain(at: next?.changesAt)
        let before = wanted?.content
        // in a silence nothing starts, and a dismissal holds: only what is shown follows the time
        if graceEnds == nil {
            wanted = next
            if next == nil { dismissed = false }
        }
        guard let next else { return end() }
        if shown == nil {
            // a start that was refused is not tried again for the same news: the window coming on screen is what tries it
            if next.content != before { start() }
            return
        }
        // while the engine answers, what has not changed is told again before the system takes it for old
        let fades = graceEnds == nil && shownUntil.timeIntervalSince(now()) < FleetActivity.believed / 2
        guard shown != next.content || fades else { return }
        (shown, shownUntil) = (next.content, next.staleAt)
        system.update(next)
    }

    private func lookAgain(at date: Date?) {
        // a timer for another time is left to fire: it finds nothing to change
        guard let date, date != looksAt else { return }
        looksAt = date
        after(max(0, date.timeIntervalSince(now()))) { [weak self] in
            guard let self else { return }
            if looksAt == date { looksAt = nil }
            look()
        }
    }

    /// Whether a window of the app is on screen, covered by others or not; told each time something of the windows changes.
    public func windows(onScreen: Bool) {
        windowOnScreen = onScreen
        start()
    }

    /// A setting that changes how it is drawn may be another.
    public func lookAtSettings() { look() }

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
    public func expectRunning() { (stopAskedUntil, stopWaits) = (nil, false) }

    /// The app is quitting.
    public func quit() {
        (wanted, snapshot) = (nil, nil)
        end()
        system.finish()
    }

    /// The engine says nothing, or nothing this app can read: what was under way may well go on, so what is shown stays for the grace.
    private func fellSilent() {
        wanted = nil
        // one that waits for the agents happens once none is at work: with one at work, this is a break like any other
        let asked = stopAskedUntil.map { now() < $0 } == true || (stopWaits && snapshot.map { $0.sessions?.isEmpty != false } == true)
        stopAskedUntil = nil
        if asked { (graceEnds, stopWaits) = (nil, false) }
        guard asked == false, shown != nil else {
            snapshot = nil
            return end()
        }
        // each failed try to reach the engine is told too: the grace counts from the first
        guard graceEnds == nil else { return }
        graceEnds = now().addingTimeInterval(Self.grace)
        waitOut()
    }

    private func waitOut() {
        guard let ends = graceEnds else { return }
        let left = ends.timeIntervalSince(now())
        guard left > 0 else {
            (graceEnds, snapshot) = (nil, nil)
            return end()
        }
        after(left) { [weak self] in
            // the timer of an earlier silence is left to fire: it has nothing to end
            guard let self, graceEnds == ends else { return }
            waitOut()
        }
    }

    private func start() {
        guard let wanted, shown == nil, isOn, isAllowed, windowOnScreen, dismissed == false else { return }
        switch system.start(wanted) {
        case .started: (shown, shownUntil, refusal) = (wanted.content, wanted.staleAt, nil)
        case .needsWindow: break
        case .notAllowed: allow(false)
        case .refused(let reason):
            // each change of the windows asks again: the same answer is said once
            if reason != refusal { log("the Fleet activity did not start: \(reason)") }
            refusal = reason
        }
    }

    /// Said in the log once, when it stops being allowed. The one on show is ended here too: the system takes it away, and may tell that late and as a dismissal.
    private func allow(_ allowed: Bool) {
        guard allowed != isAllowed else { return }
        isAllowed = allowed
        guard allowed else {
            log("the Fleet activity is not shown: macOS does not allow Carrier's Live Activities")
            return end()
        }
        dismissed = false
        start()
    }

    private func end() {
        guard shown != nil else { return }
        shown = nil
        system.end()
    }

    private func lost(_ loss: FleetActivityLoss) {
        guard shown != nil else { return }
        shown = nil
        switch loss {
        case .ended: start()
        case .dismissed: dismissed = true
        }
    }
}
