import Foundation

/// What the engine's snapshots say: an epic that needs a person, one ready for test, a problem the engine reports, a repo GitHub refuses and a stop
/// nobody asked for. It remembers the last snapshot; any state that is not a running Carrier forgets it, so the first snapshot after Carrier was
/// stopped and started again seeds like the first ever.
public final class EngineNotificationSource: NotificationSource {
    private let now: () -> Date
    private let bundle: Bundle?
    private let locale: Locale
    private var previous: PanelSnapshot?
    /// Until when a stop is the app's own (Stop in the menu, the start of the chat host); nil when none was asked for.
    private var expectedStopUntil: Date?
    /// The person asked Carrier to keep running and no snapshot has said it does: a stop now is news.
    private var keepRunningAsked = false

    public init(now: @escaping () -> Date = Date.init, bundle: Bundle? = nil, locale: Locale = .current) {
        self.now = now
        self.bundle = bundle
        self.locale = locale
    }

    /// The app is about to stop Carrier itself: the stop that follows is not a problem. It lapses after `seconds`, so a stop that never happens does
    /// not hide a crash later.
    public func expectStop(for seconds: TimeInterval = 30) {
        keepRunningAsked = false
        expectedStopUntil = now().addingTimeInterval(seconds)
    }

    public func expectRunning() {
        keepRunningAsked = true
        expectedStopUntil = nil
    }

    public func observe(_ state: ConnectionState) -> Reading {
        guard case .running(let snapshot) = state else {
            var events: [AppNotification] = []
            if case .stopped = state, previous != nil {
                // a stop when finished was asked for, maybe hours ago and by another front-end
                let asked = keepRunningAsked == false && (previous?.isStopping == true || expectedStopUntil.map { now() < $0 } == true)
                expectedStopUntil = nil
                if asked == false { events.append(stoppedNotification()) }
            }
            previous = nil
            return Reading(events: events)
        }
        let events = events(from: previous, to: snapshot)
        previous = snapshot
        if snapshot.isStopping == false { keepRunningAsked = false }
        return Reading(events: events, waiting: waiting(in: snapshot))
    }

    /// The notifications that `new` earns against `previous`: an epic that needs a person now and did not in `previous`, one that is in the
    /// ready-for-test list now and was not in `previous`'s, a problem text that appears or changes and a watched repo that GitHub refuses now and did
    /// not before. Each is said once, until it goes away and comes back. With no `previous` it only seeds.
    func events(from previous: PanelSnapshot?, to new: PanelSnapshot) -> [AppNotification] {
        guard let previous else { return [] }
        let neededAPerson = Set(previous.epics.filter { $0.status == .needsHuman }.map { EpicKey(repo: $0.repo, issue: $0.issue) })
        let wasReady = Set(previous.done.map { EpicKey(repo: $0.repo, issue: $0.issue) })
        var events = new.epics
            .filter { $0.status == .needsHuman && neededAPerson.contains(EpicKey(repo: $0.repo, issue: $0.issue)) == false }
            .map(needsYou)
        events += new.done.filter { wasReady.contains(EpicKey(repo: $0.repo, issue: $0.issue)) == false }.map(ready)
        if let text = new.problem, text != previous.problem {
            events.append(AppNotification(.problem, title: Copy.notificationProblemTitle(bundle: bundle, locale: locale), body: text))
        }
        let refused = Set((previous.watched ?? []).filter { $0.ok == false }.map(\.repo))
        for watched in new.watched ?? [] where watched.ok == false && refused.contains(watched.repo) == false {
            events.append(refusedNotification(watched))
        }
        return events
    }

    /// What waits for a person in `snapshot`: the epics that need one, which a reminder repeats, and the ones ready for test, which are only counted.
    private func waiting(in snapshot: PanelSnapshot) -> [WaitingItem] {
        snapshot.epics.filter { $0.status == .needsHuman }.map { WaitingItem(key: "epic \($0.repo)#\($0.issue)", notification: needsYou($0)) }
            + snapshot.done.map { WaitingItem(key: "ready \($0.repo)#\($0.issue)", notification: ready($0)) }
    }

    private func needsYou(_ epic: PanelEpic) -> AppNotification {
        AppNotification(
            .epicNeedsYou, title: Copy.notificationEpicNeedsAttentionTitle(repo: epic.repo, issue: String(epic.issue), bundle: bundle, locale: locale),
            body: errorWords(epic, bundle: bundle, locale: locale) ?? epic.shownNeedsHumanReason(bundle: bundle, locale: locale) ?? Copy.notificationEpicNeedsAttentionBody(bundle: bundle, locale: locale),
            subject: .epic(EpicRef(repo: epic.repo, issue: epic.issue)))
    }

    private func ready(_ epic: PanelSnapshot.DoneEpic) -> AppNotification {
        let body = epic.prNumber.map { Copy.notificationReadyBodyPullRequest(number: String($0), bundle: bundle, locale: locale) }
            ?? Copy.notificationReadyBodyDone(bundle: bundle, locale: locale)
        return AppNotification(
            .epicReady, title: Copy.notificationReadyTitle(repo: epic.repo, issue: String(epic.issue), bundle: bundle, locale: locale), body: body,
            subject: .epic(EpicRef(repo: epic.repo, issue: epic.issue)))
    }

    private func refusedNotification(_ watched: PanelSnapshot.Watched) -> AppNotification {
        AppNotification(
            .problem, title: Copy.notificationRefusedTitle(repo: watched.repo, bundle: bundle, locale: locale),
            body: watched.error ?? Copy.notificationRefusedBody(bundle: bundle, locale: locale))
    }

    private func stoppedNotification() -> AppNotification {
        AppNotification(.problem, title: Copy.notificationStoppedTitle(bundle: bundle, locale: locale), body: Copy.notificationStoppedBody(bundle: bundle, locale: locale))
    }

    private struct EpicKey: Hashable {
        var repo: String
        var issue: Int
    }
}
