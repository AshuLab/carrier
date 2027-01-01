import Foundation

/// One epic as its page shows it: which host has it now, what is known of it, and what is wrong with that host.
public struct FleetEpic {
    public enum Page {
        case epic(FleetEpic)
        /// Its host has not answered yet.
        case reading
        /// No host has it any more.
        case gone
    }

    /// Of the host that has it now, which another may have taken from the queue while the page was open.
    public var ref: EpicRef
    public var host: FleetHost
    public var subject: EpicSubject
    public var snapshot: PanelSnapshot

    /// The epic `asked` was opened from: its host's while that one has it, else the one of whoever took it.
    public static func page(_ asked: EpicRef, in hosts: [FleetHost]) -> Page {
        let own = hosts.first { $0.id == asked.host }
        let mine = own.flatMap(FleetEntry.entries)?.first { $0.key == FleetEntry.key(asked) }
        let entry = mine.flatMap { $0.section == .queued ? nil : $0 } ?? FleetEntry.joined(hosts).first { $0.key == FleetEntry.key(asked) }
        if let entry, let snapshot = entry.host.snapshot {
            return .epic(FleetEpic(ref: EpicRef(host: entry.host.id, repo: entry.subject.repo, issue: entry.subject.issue), host: entry.host, subject: entry.subject, snapshot: snapshot))
        }
        return own?.mode == .connecting ? .reading : .gone
    }

    public var active: PanelEpic? { if case .active(let epic) = subject { epic } else { nil } }
    public var isQueued: Bool { if case .queued = subject { true } else { false } }
    /// Its host answers and runs Fleet: what is shown is what is happening, and something can be asked of it.
    public var live: Bool { host.mode == .running }
    public var stopping: Bool { snapshot.isStopping }
    /// The title of the page: "carrier #412".
    public var place: String { "\(shortName(subject.repo)) #\(subject.issue)" }

    public func header(_ reply: EpicReply?, now: Date = Date(), bundle: Bundle? = nil, locale: Locale = .current) -> EpicHeader {
        var header = epicHeader(subject, reply: reply, off: host.mode == .off, now: snapshot.now, bundle: bundle, locale: locale)
        // nobody knows whether it still works there
        if host.mode == .away, header.state == .running { (header.state, header.status) = (.waiting, Copy.phoneFleetStatusFrom(ago: ago(now, bundle, locale), bundle: bundle, locale: locale)) }
        return header
    }

    /// What is wrong with the host of an epic that is not over.
    public func notice(now: Date = Date(), bundle: Bundle? = nil, locale: Locale = .current) -> (title: String, line: String)? {
        switch subject {
        case .finished, .ended: return nil
        case .active, .queued: break
        }
        switch host.mode {
        case .running, .connecting: return nil
        case .off: return (Copy.phoneFleetStoppedTitle(name: host.name, bundle: bundle, locale: locale), Copy.phoneFleetStoppedLine(bundle: bundle, locale: locale))
        case .away where host.isIncompatible: return (Copy.phoneFleetUnreadableTitle(name: host.name, bundle: bundle, locale: locale), Copy.phoneFleetUnreadableLine(bundle: bundle, locale: locale))
        case .away:
            let from = Copy.phoneFleetAwayLine(ago: ago(now, bundle, locale), bundle: bundle, locale: locale)
            return (
                // nobody has taken one in the queue
                isQueued ? Copy.hostStrip(name: host.name, bundle: bundle, locale: locale) : Copy.phoneFleetAwayTitle(name: host.name, bundle: bundle, locale: locale),
                active == nil ? from : from + " " + Copy.phoneFleetAwayGoesOn(bundle: bundle, locale: locale)
            )
        }
    }

    /// What the person can do about an epic that stopped.
    public struct Stop {
        /// The question it asks, or the disagreement to decide.
        public var answer: AnswerPiece?
        /// The choices of one with no quota.
        public var quota: QuotaPiece?
        public var resume: ResumeCard
        /// The other accounts of its host it can be resumed on.
        public var accounts: [ResumeAccount]
    }

    /// nil for an epic that is not stopped, and for one whose host cannot be asked now. `store`: what its engine says it takes; `name`: what the person calls an account of that host.
    public func stop(_ store: EpicStore?, data: EpicData?, name: (String) -> String, bundle: Bundle? = nil, locale: Locale = .current) -> Stop? {
        guard live, let store, let active, let resume = resumeCard(active, canResume: store.canResume, stopping: stopping, bundle: bundle, locale: locale) else { return nil }
        return Stop(
            answer: answerPiece(active, sessions: data?.sessions, canAnswer: store.canAnswer, running: true, bundle: bundle, locale: locale),
            quota: quotaPiece(active, can: store.quota, running: stopping == false, now: snapshot.now, name: name, bundle: bundle, locale: locale),
            resume: resume, accounts: resume.showsButton ? resumeAccounts(active, can: store.quota, name: name) : []
        )
    }

    /// The answers of the epic, with what was sent from here and its host does not list yet.
    public struct Answered {
        public var answers: [EpicReply.Answer] = []
        /// This stop has its answer, although its host still says it is stopped.
        public var done = false
        public var note: String?

        public init() {}
    }

    @MainActor public func answered(_ data: EpicData?, in answers: EpicAnswers) -> Answered {
        var answered = Answered()
        answered.answers = answers.answers(ref, reply: data?.epic)
        if let active, active.status == .needsHuman {
            let stop = answerStop(active)
            (answered.done, answered.note) = (answers.answered(ref, stop: stop), answers.note(ref, stop: stop))
        }
        return answered
    }

    public func steps(_ data: EpicData?, roles: RoleIdentities = .none, stop: Stop? = nil, answered: Answered = Answered(), bundle: Bundle? = nil, locale: Locale = .current) -> [TimelineStep] {
        let known = live
        var steps = epicTimeline(
            subject, sessions: data?.sessions, reply: data?.epic, live: known ? snapshot.sessions?.filter { $0.repo == ref.repo && $0.issue == ref.issue } ?? [] : [],
            slots: known && stopping == false ? snapshot.slots : nil, roles: roles, answers: answered.answers,
            answering: stop?.answer != nil && answered.done == false, choosing: stop?.quota != nil, answered: answered.done, note: answered.note, off: known == false, stopping: stopping, now: snapshot.now, bundle: bundle, locale: locale
        )
        guard host.mode == .away else { return steps }
        // it was not stopped, only out of sight
        for index in steps.indices {
            if steps[index].state == .halfway { steps[index].state = .waiting }
            if steps[index].line == Copy.fleetOffNeedsYou(bundle: bundle, locale: locale) { steps[index].line = nil }
            for agent in steps[index].agents.indices where steps[index].agents[agent].says == Copy.fleetOffGoesOn(bundle: bundle, locale: locale) {
                (steps[index].agents[agent].says, steps[index].agents[agent].badge) = (nil, nil)
            }
        }
        return steps
    }

    /// What to read of it, with the session of `agent` when its page is open.
    public func focus(_ data: EpicData?, agent: String?) -> EpicFocus { epicFocus(ref, running: active?.status == .running, data: data, agent: agent) }

    private func ago(_ now: Date, _ bundle: Bundle?, _ locale: Locale) -> String { agoWords(since: snapshot.now, now: now.epochMilliseconds + host.ahead, bundle: bundle, locale: locale) }
}
