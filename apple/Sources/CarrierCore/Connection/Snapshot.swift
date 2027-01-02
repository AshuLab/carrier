import Foundation

// The engine's `PanelSnapshot` (src/status/types.ts), field for field. Times are ms since epoch.
// apple/Tests/Fixtures/snapshot.json, written by the engine's test, is what the tests decode.
// Every field the redesign added is optional: an engine that predates it sends none of them (snapshot-old-engine.json).

public struct PanelSnapshot: Codable, Equatable, Sendable {
    public struct Slots: Codable, Equatable, Sendable {
        public var busy: Int
        public var total: Int
    }

    public struct QueuedEpic: Codable, Equatable, Sendable {
        public var repo: String
        public var issue: Int
        public var title: String?
        public var queuedAt: Int?
        /// Built without tickets; absent when not, and from an engine that predates it.
        public var single: Bool?
    }

    public struct Agent: Codable, Equatable, Sendable {
        public var harness: String
        public var model: String
        public var provider: String?
    }

    public struct Agents: Codable, Equatable, Sendable {
        public var author: Agent
        public var reviewer: Agent
        /// Absent when no lead reviewer looks at the epic.
        public var lead: Agent?
    }

    public struct Engine: Codable, Equatable, Sendable {
        public struct RateLimit: Codable, Equatable, Sendable {
            public var remaining: Int
            public var limit: Int
            public var resetAt: Int
            public var profile: String
        }

        public var version: String
        public var pollIntervalMs: Int
        public var maxConcurrentEpics: Int
        public var rateLimit: RateLimit?
    }

    public struct Watched: Codable, Equatable, Sendable {
        public var repo: String
        public var lastCheckedAt: Int?
        public var ok: Bool
        public var error: String?
        public var agents: Agents
    }

    public struct Session: Codable, Equatable, Sendable {
        public struct Last: Codable, Equatable, Sendable {
            public var kind: String
            public var text: String
            public var at: Int
        }

        public var executionId: String
        public var repo: String
        public var issue: Int
        public var stage: PanelEpic.Stage
        /// `triage` or `refine`, and the lead reviewer: the engine's `stage` says `ship` and `review` for them.
        public var preparing: String?
        public var lead: Bool?
        public var round: Int?
        public var harness: String
        public var model: String
        public var startedAt: Int
        public var last: Last?
    }

    /// The observations an epic went to ready for test with because no pass would answer them; `reason` is `already_taken` or `last_round`.
    public struct UnansweredObservations: Codable, Equatable, Sendable {
        public var count: Int
        public var reason: String
    }

    public struct DoneEpic: Codable, Equatable, Sendable {
        public var repo: String
        public var issue: Int
        public var prNumber: Int?
        public var finishedAt: Int?
        public var executionId: String?
        /// The issue's title; an engine that does not send it for finished epics leaves nil and the header says "Epic #N".
        public var title: String?
        /// Absent when none were left, and from an engine that predates the field.
        public var unansweredObservations: UnansweredObservations?
        public var single: Bool?
    }

    /// A merged or cancelled epic that ended inside the engine's finished window.
    public struct FinishedEpic: Codable, Equatable, Sendable {
        public enum Status: String, Codable, Sendable {
            case merged, cancelled
        }

        public var repo: String
        public var issue: Int
        public var title: String?
        public var labels: [String]
        public var prNumber: Int?
        public var finishedAt: Int
        public var status: Status
        /// The stored reason; nil when merged.
        public var cancelReason: String?
        /// Why it was cancelled, as the engine names it ("taken": another host has the issue); nil when merged, from an older engine and on an epic cancelled before kinds existed. A string, so a kind this app does not know still decodes.
        public var cancelKind: String?
        public var executionId: String?
        public var single: Bool?

        /// The same epic as a ready-for-test one, for what is drawn from a `DoneEpic` (links, the details tab).
        public var asDone: DoneEpic {
            DoneEpic(repo: repo, issue: issue, prNumber: prNumber, finishedAt: finishedAt, executionId: executionId, title: title, single: single)
        }
    }

    public var now: Int
    public var slots: Slots
    public var queue: [QueuedEpic]
    public var epics: [PanelEpic]
    public var startedAt: Int
    public var repos: Int
    public var nextCheckAt: Int?
    public var problem: String?
    public var paused: Bool
    public var done: [DoneEpic]
    public var engine: Engine?
    public var watched: [Watched]?
    public var sessions: [Session]?
    /// Newest first. An engine that predates the field sends none: decoded as empty.
    public var finished: [FinishedEpic] = []
    /// Stopping when the agents finish; absent when not.
    public var stopping: Bool?
    /// Not the engine's: `ControlClient.snapshot()` says here that this engine can be asked to stop when finished.
    public var canStopWhenFinished: Bool?

    /// Not the engine's: what its hello listed, which `ControlClient.snapshot()` says here for who has no connection of its own.
    public var capabilities: Set<Capability>?

    public var isStopping: Bool { stopping == true }
}

extension PanelSnapshot {
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        now = try c.decode(Int.self, forKey: .now)
        slots = try c.decode(Slots.self, forKey: .slots)
        queue = try c.decode([QueuedEpic].self, forKey: .queue)
        epics = try c.decode([PanelEpic].self, forKey: .epics)
        startedAt = try c.decode(Int.self, forKey: .startedAt)
        repos = try c.decode(Int.self, forKey: .repos)
        nextCheckAt = try c.decodeIfPresent(Int.self, forKey: .nextCheckAt)
        problem = try c.decodeIfPresent(String.self, forKey: .problem)
        paused = try c.decode(Bool.self, forKey: .paused)
        stopping = try c.decodeIfPresent(Bool.self, forKey: .stopping)
        done = try c.decode([DoneEpic].self, forKey: .done)
        engine = try c.decodeIfPresent(Engine.self, forKey: .engine)
        watched = try c.decodeIfPresent([Watched].self, forKey: .watched)
        sessions = try c.decodeIfPresent([Session].self, forKey: .sessions)
        finished = try c.decodeIfPresent([FinishedEpic].self, forKey: .finished) ?? []
        if paused || isStopping { for index in epics.indices { epics[index].held = true } }
    }
}

public struct PanelEpic: Codable, Equatable, Sendable {
    public enum Status: String, Codable, Sendable {
        case running
        case needsHuman = "needs_human"
    }

    public enum Stage: String, Codable, Sendable {
        case ship, review, fix
    }

    /// A way out the agent that asked offers.
    public struct Option: Codable, Equatable, Sendable {
        public var title: String
        public var detail: String?
    }

    /// Who defends what on a disagreement (`review_limit`, `lead_limit`).
    public struct Positions: Codable, Equatable, Sendable {
        public struct Reviewer: Codable, Equatable, Sendable {
            /// `reviewer`, `lead` or the key of an extra reviewer, which has a `name`.
            public var slot: String
            public var name: String?
            public var blockers: [String]
        }

        public struct Author: Codable, Equatable, Sendable {
            public var summary: String
        }

        public var reviewer: Reviewer
        public var author: Author?
        /// Reviews a decision grants, on the review limit; absent on the lead's and on an engine that predates it.
        public var more: Int?
    }

    public struct Slices: Codable, Equatable, Sendable {
        public var done: Int
        public var total: Int
    }

    /// The accounts the epic can restart on, by the names the engine knows them by.
    public struct Options: Codable, Equatable, Sendable {
        public var names: [String]
        /// The one each role runs on; nil when the engine does not say.
        public var author: String?
        public var reviewer: String?
        public var lead: String?
        public var extraReviewers: [String: String?]?
        /// The role of the session that stopped it (`author`, `reviewer`, `lead` or an extra reviewer's key), in an epic with several reviewers.
        public var failed: String?
    }

    public var repo: String
    public var issue: Int
    public var status: Status
    public var stage: Stage?
    public var preparing: String?
    public var lead: Bool?
    /// The author is fixing what the lead reviewer asked for.
    public var leadFix: Bool?
    public var single: Bool?
    public var round: Int?
    public var maxReviews: Int
    public var blockers: Int
    public var stageSince: Int
    public var lastActivityAt: Int?
    public var issueUrl: String
    public var prUrl: String?
    public var lastError: String?
    public var needsHumanReason: String?
    public var slices: Slices?
    public var executionId: String?
    public var title: String?
    public var labels: [String]?
    public var queuedAt: Int?
    public var startedAt: Int?
    public var finishedAt: Int?
    public var branch: String?
    public var workspace: String?
    /// One of review_limit, agent_needs_human, retries_exhausted, timeout, auth, workspace, pr_invalid; a string so a kind added later does not break the panel.
    public var needsHumanKind: String?
    public var blockerTitles: [String]?
    public var agents: PanelSnapshot.Agents?
    /// ms since epoch: when an epic stopped on its quota resumes by itself; absent when it does not (or on an engine that predates it).
    public var resumeAt: Int?
    /// ms since epoch: when the provider says the quota of an epic stopped on it comes back; absent when unknown or on an older engine.
    public var quotaBackAt: Int?
    /// Absent from an epic reserved before options existed.
    public var options: Options?
    /// ms since epoch: when the retry of a running epic's `api_error` starts; absent when none waits (or on an engine that predates it).
    public var retryAt: Int?
    /// Not the engine's: set from the snapshot when Fleet is paused or stopping, which wakes no epic.
    public var held: Bool?
    /// The text code of `needsHumanReason` and its parameters; absent on an engine that predates the codes, which has the words only.
    public var needsHumanCode: String?
    public var needsHumanParams: [String: TextParam]?
    public var needsHumanOptions: [Option]?
    /// Absent on an engine that predates it, and when no blocker is open.
    public var positions: Positions?

    /// Stopped on its quota with a time to go on by itself: nothing is asked of the person.
    public var isWaiting: Bool { status == .needsHuman && needsHumanKind == "usage_limit" && resumeAt != nil }
    public var needsYou: Bool { status == .needsHuman && isWaiting == false }

    /// A word of the stop's `needsHumanParams`.
    func stopParam(_ name: String) -> String? {
        if case .string(let value)? = needsHumanParams?[name], value.isEmpty == false { value } else { nil }
    }

    /// `needsHumanReason` in the person's language: the copy of its code, else the engine's words.
    public func shownNeedsHumanReason(bundle: Bundle? = nil, locale: Locale = .current) -> String? {
        // the engine's words for this one send the person to GitHub
        if needsHumanKind == "triage_human" { return Copy.epicsAnswerTriageWords(bundle: bundle, locale: locale) }
        var params = needsHumanParams
        // the engine sends its own stage names: a person reads the timeline's
        if case .string(let stage)? = params?["stage"], let word = stageNoun(stage, bundle: bundle, locale: locale) { params?["stage"] = .string(word) }
        return needsHumanReason.map { shownText($0, code: needsHumanCode, params: params, bundle: bundle, locale: locale) }
    }

    private func stageNoun(_ stage: String, bundle: Bundle?, locale: Locale) -> String? {
        let kind: Copy.EpicsTimelineNoun
        switch stage {
        case "triage": kind = .triage
        case "refine": kind = .refine
        case "ship": kind = .build
        case "review": kind = .review
        case "lead": kind = .final
        case "fix": return Copy.sessionPlaceFix(bundle: bundle, locale: locale).lowercased()
        default: return nil
        }
        return Copy.epicsTimelineNoun(kind: kind, bundle: bundle, locale: locale).lowercased()
    }
}

/// Why a snapshot did not decode; `field` is the path of the offending value, like `epics.0.slices.total`.
public enum SnapshotError: Error, Equatable {
    case missingField(String)
    case wrongType(String)
    case malformed
}

public func decodeSnapshot(_ data: Data) throws -> PanelSnapshot {
    func path(_ context: DecodingError.Context, _ key: CodingKey? = nil) -> String {
        (context.codingPath + (key.map { [$0] } ?? [])).map { $0.intValue.map(String.init) ?? $0.stringValue }.joined(separator: ".")
    }
    do {
        return try JSONDecoder().decode(PanelSnapshot.self, from: data)
    } catch DecodingError.keyNotFound(let key, let context) {
        throw SnapshotError.missingField(path(context, key))
    } catch DecodingError.valueNotFound(_, let context) {
        throw SnapshotError.missingField(path(context))
    } catch DecodingError.typeMismatch(_, let context) {
        throw SnapshotError.wrongType(path(context))
    } catch DecodingError.dataCorrupted(let context) where context.codingPath.isEmpty == false {
        throw SnapshotError.wrongType(path(context))
    } catch is DecodingError {
        throw SnapshotError.malformed
    }
}
