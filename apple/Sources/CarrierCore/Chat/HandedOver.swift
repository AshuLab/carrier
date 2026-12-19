import Foundation

// The work a chat handed to other sessions, for the window header: its provider runs (the child sessions it started, `parentSessionId`) and the sessions it created
// (`createdBySessionId`), each read from the host's list as it stands now, so what the person sees is what the host says (docs/macos/chat.md).

/// One provider run or created session, as a row of its header list.
public struct HandedOver: Equatable, Identifiable {
    public let id: String
    /// The account it runs on.
    public let agent: String
    /// Its title, which for a provider run is the first line of its task; empty when the host has none.
    public let title: String
    public let state: DelegationState
}

/// What a header segment draws and its popover lists: the running ones (working, preparing, or asking for the person) and the finished ones, each in the order they were handed over.
/// The segment is there only while one runs: once all finished, they live on in the conversation, not in the header.
public struct HandedOverList: Equatable {
    public static let empty = HandedOverList(items: [])

    public let items: [HandedOver]
    public let running: [HandedOver]
    public let finished: [HandedOver]
    public let counts: BackgroundCounts

    public init(items: [HandedOver]) {
        self.items = items
        running = items.filter { $0.state.running }
        finished = items.filter { $0.state.running == false }
        counts = BackgroundCounts(running: running.count, finished: finished.count, failed: finished.filter { $0.state == .failed }.count)
    }

    /// Whether the segment is drawn: while any runs.
    public var isVisible: Bool { counts.isRunning }

    /// Whether any waits for an approval or an answer.
    public var needsPerson: Bool { items.contains { $0.state == .needsYou } }

    /// The ones that wait for an approval or an answer, in the order they were handed over.
    public var waiting: [HandedOver] { items.filter { $0.state == .needsYou } }

    /// What VoiceOver and the tooltip say of a segment: "Provider runs, 2 running, 1 finished".
    func spoken(_ words: (Int, Int) -> String, bundle: Bundle?, locale: Locale) -> String {
        counts.spoken(words, bundle: bundle, locale: locale)
    }

    public func runsSpoken(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        spoken({ Copy.chatProviderRunsCountsSpoken(running: $0, finished: $1, bundle: bundle, locale: locale) }, bundle: bundle, locale: locale)
    }

    public func sessionsSpoken(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        spoken({ Copy.chatCreatedSessionsCountsSpoken(running: $0, finished: $1, bundle: bundle, locale: locale) }, bundle: bundle, locale: locale)
    }
}

/// The provider runs and the created sessions of one session.
public struct HandedOverLists: Equatable {
    public static let empty = HandedOverLists(runs: .empty, sessions: .empty)

    public let runs: HandedOverList
    public let sessions: HandedOverList

    /// Reads them from the host's sessions: the runs are the children `session` lists, the created sessions those of `sessions` whose creator is `sessionId`.
    public init(of sessionId: String, in sessions: [SessionRecord]) {
        func state(_ state: SessionRecord.State, outcome: SessionRecord.Outcome?, preparation: SessionRecord.Preparation? = nil) -> DelegationState {
            // a session whose preparation failed is idle, with its task never begun; one that is being prepared (or restored) has not ended
            if preparation == .failed { return .failed }
            if preparation == .running { return .working }
            return switch state {
            case .waitingApproval: .needsYou
            case .working, .preparing: .working
            case .idle: outcome == .error ? .failed : outcome == .interrupted ? .interrupted : .done
            }
        }
        let runs = sessions.first { $0.id == sessionId }?.children.map {
            HandedOver(id: $0.id, agent: $0.agent, title: $0.title ?? "", state: state($0.state, outcome: $0.lastOutcome))
        } ?? []
        let created = sessions.filter { $0.createdBySessionId == sessionId }.sorted { $0.createdAt < $1.createdAt }.map {
            HandedOver(id: $0.id, agent: $0.agent, title: $0.title ?? "", state: state($0.state, outcome: $0.lastOutcome, preparation: $0.preparation))
        }
        self.init(runs: HandedOverList(items: runs), sessions: HandedOverList(items: created))
    }

    init(runs: HandedOverList, sessions: HandedOverList) {
        (self.runs, self.sessions) = (runs, sessions)
    }

    public var isVisible: Bool { runs.isVisible || sessions.isVisible }
}
