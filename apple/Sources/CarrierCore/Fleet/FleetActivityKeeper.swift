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
    /// Runs the work once so much time has passed. What it waits may leave out the time the Mac sleeps: `wake` sets every one of them again.
    private let after: (TimeInterval, @escaping @MainActor () -> Void) -> Void
    /// The engine's last news, looked at again when time alone changes what it shows; nil once its silence is over the grace.
    private var snapshot: PanelSnapshot?
    /// When it is to be looked at again; nil while no timer waits.
    private var looksAt: Date?
    /// The stops waiting for their quota in the last news, by `stopKey`, and since when each of those that no longer wait needs the person.
    private var waiting: Set<String> = []
    private var choices: [String: Date] = [:]
    /// The stops that open nothing any more: the ones announced, and those of the first news, which are from before this run; nil before it.
    private var knownStops: Set<String>?
    /// What should be on show; nil with nothing under way, and while the engine says nothing.
    private var wanted: FleetActivity?
    /// What the system shows; nil while it has no activity of ours.
    private var shown: FleetActivityContent?
    private var windowOnScreen = false
    /// The switch of Settings › Notifications.
    private var isOn = true
    /// Whether the person allows it in the system's settings; while they do not, nothing is asked of the system.
    private var isAllowed = true
    /// Why the system refused the last one, as the log said it; nil once one started.
    private var refusal: String?
    /// The person took the activity away: it stays away until nothing is under way.
    private var dismissed = false
    /// Which silence of the engine is being waited out; nil while it answers or the wait is over.
    private var silence: Int?
    private var silences = 0
    /// When the grace of that silence is over.
    private var graceEnds = Date.distantFuture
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
        silence = nil
        if snapshot.isStopping == false {
            stopWaits = false
        } else if stopAskedUntil != nil, stopWaits == false {
            (stopWaits, stopAskedUntil) = (true, nil)
        }
        self.snapshot = snapshot
        remember(snapshot)
        look()
    }

    /// The Mac woke: what was due while it slept is done now, and the timers are set again, since they may have stood still.
    public func wake() {
        if let silence { waitOut(silence) }
        looksAt = nil
        look()
    }

    /// The engine does not say when an epic that waited for its quota came to need the person, so it is the moment the change is heard.
    private func remember(_ snapshot: PanelSnapshot) {
        let asking = Set(snapshot.epics.filter(\.needsYou).map(stopKey))
        choices = choices.filter { asking.contains($0.key) }
        for key in asking.intersection(waiting) { choices[key] = now() }
        waiting = Set(snapshot.epics.filter(\.isWaiting).map(stopKey))
    }

    /// Decides with the time that is now: a stop leaves after its hour with no news from the engine.
    private func look() {
        guard let snapshot else { return }
        let next = fleetActivity(snapshot, now: now(), choices: choices, bundle: words.bundle, locale: words.locale)
        lookAgain(at: next?.changesAt)
        let before = wanted?.content
        // in a silence nothing starts, and a dismissal holds: only what is shown follows the time
        if silence == nil {
            wanted = next
            if next == nil { dismissed = false }
        }
        let opens = silence == nil && announces(next)
        guard let next else { return end() }
        if shown == nil {
            // a start that was refused is not tried again for the same news: the window coming on screen is what tries it
            if next.content != before { start() }
            // only an update opens it
            guard opens, shown != nil else { return }
        }
        guard opens || shown != next.content else { return }
        shown = next.content
        system.update(next, opens: opens)
    }

    /// Whether the stop shown first was not announced yet. One behind another is not: it waits until it is the first.
    private func announces(_ next: FleetActivity?) -> Bool {
        guard knownStops != nil else {
            knownStops = next?.stops ?? []
            return false
        }
        guard let stop = next?.leadStop else { return false }
        return knownStops?.insert(stop).inserted == true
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
        if asked { (silence, stopWaits) = (nil, false) }
        guard asked == false, shown != nil else {
            snapshot = nil
            return end()
        }
        // each failed try to reach the engine is told too: the grace counts from the first
        guard silence == nil else { return }
        silences += 1
        let this = silences
        silence = this
        graceEnds = now().addingTimeInterval(Self.grace)
        waitOut(this)
    }

    private func waitOut(_ this: Int) {
        let left = graceEnds.timeIntervalSince(now())
        guard left > 0 else {
            (silence, snapshot) = (nil, nil)
            return end()
        }
        after(left) { [weak self] in
            guard let self, silence == this else { return }
            waitOut(this)
        }
    }

    private func start() {
        guard let wanted, shown == nil, isOn, isAllowed, windowOnScreen, dismissed == false else { return }
        switch system.start(wanted) {
        case .started: (shown, refusal) = (wanted.content, nil)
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
