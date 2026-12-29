import Foundation

/// A session as the host's `list` carries it: times are milliseconds since the epoch.
public struct SessionRecord: Decodable, Equatable, Sendable {
    public enum State: String, Decodable, Sendable { case working, waitingApproval = "waiting_approval", idle, preparing }
    /// Whether the host is preparing the session from its plan, or a step failed; nil for a session that is not (or a host that does not say).
    public enum Preparation: String, Decodable, Sendable { case running, failed }

    public let id: String
    public let agent: String
    public let harness: String
    public let folder: String
    public let title: String?
    public let state: State
    public let createdAt: Int
    public let lastActiveAt: Int
    public let archived: Bool
    /// What the person marked on the session, one set per server (ADR 0103): whether it is pinned, until when it is snoozed and when it was last seen, in milliseconds since the epoch.
    /// Not pinned, not snoozed and never seen from a host that does not say.
    public let pinned: Bool
    public let snoozedUntil: Int?
    public let seenAt: Int?
    /// Unsent composer draft kept on the session's host (ADR 0110); nil when empty or from an older host.
    public let draft: SessionDraftRecord?
    /// Set for a session in a worktree: `base` is the repository's folder, which is where the session is grouped. The host says
    /// `{kind: "folder"}` for a session in the base folder itself, which is nil here.
    public let workspace: Workspace?
    /// Whether the session's agent process runs: a closed one is resumed before a message is sent to it.
    public let live: Bool
    /// Whether a turn runs now; nil from a host that does not say.
    public let turn: Bool?
    public let preparation: Preparation?
    /// How the last turn ended; nil before any, from a host that does not say, and for a value this app does not know.
    public enum Outcome: String, Decodable, Sendable { case ok, interrupted, error }
    public let lastOutcome: Outcome?
    /// True while the clock spares the session because its worktree holds unsaved work. A host that leaves it out is not keeping it.
    public let kept: Bool
    /// When the clock deletes the session, in milliseconds since the epoch; nil when it will not, and from a host that leaves it out.
    public let deleteAt: Int?
    /// What the agent last wrote, on one line and cut; nil before it answered, and from a host or a reply that leaves it out.
    public let lastMessage: String?
    /// The turns that finished, and the model of the last; zero and nil from a host or a reply that leaves them out.
    public let turns: Int
    public let model: String?
    /// Whether the host said anything of how the session went: an older one does not, and then no message is not "no reply yet".
    public let reportsActivity: Bool
    /// The lines it changed and its pull request: nil from a host that does not say, while none is known, or for a value this app does not know.
    public let diff: SessionDiff?
    public let pullRequest: SessionPullRequest?
    /// What the agent waits for after its turn ended; empty from a host that does not say.
    public let background: [BackgroundTask]
    /// The session that started this one by delegating, for a child session; nil for any other, and from a host that does not say.
    public let parentSessionId: String?
    /// The session that created this one with `session_create`; nil for any other, and from a host that does not say.
    public let createdBySessionId: String?
    /// The sessions this one created on other hosts that have not finished (docs/adr/server/0126); empty from a host that does not say.
    public var createdElsewhere: [CreatedElsewhere] = []

    public struct CreatedElsewhere: Codable, Equatable, Sendable {
        public let serverId: String
        public let host: String
        public let sessionId: String
        public let title: String
        /// Its host watches for its answer, so it is sure to stop being listed.
        public let awaited: Bool

        public init(serverId: String, host: String, sessionId: String, title: String, awaited: Bool) {
            (self.serverId, self.host, self.sessionId, self.title, self.awaited) = (serverId, host, sessionId, title, awaited)
        }
    }
    /// The child sessions this one started, oldest first; empty from a host that does not say. The list of sessions leaves the children themselves out.
    public let children: [Child]
    /// The harnesses the session has run turns on, in the order it first used them; a session that changed agent has more than one. Just its own
    /// harness from a host that does not say.
    public let providers: [String]
    /// The session this one was forked from; nil for any other, and from a host that does not say.
    public let forkedFrom: ForkedFrom?
    /// A scratch session: its folder is its own, made when the first message was sent, and never a project (ADR 0105). False for any other, and from a host that does not say.
    /// Its `workspace` stays a plain folder.
    public let scratch: Bool
    /// The session of a voice call.
    public let call: Bool
    /// How long that call lasted; nil for any other session, and for a call whose app has not said.
    public let callSeconds: Int?

    /// `title` is the source's as it is now, nil once the source is deleted.
    public struct ForkedFrom: Decodable, Equatable, Sendable {
        public let id: String
        public let title: String?
    }

    /// A child session as its parent lists it. `level` is the permission level it runs at (0 reads only, 1 asks before each change, 2 edits without asking), nil when the host does not say.
    public struct Child: Decodable, Equatable, Sendable {
        public let id: String
        public let agent: String
        public let harness: String
        public let state: State
        /// The first line of its task; nil from a host that does not say.
        public let title: String?
        public let level: Int?
        /// True while the child waits for an approval or a question.
        public let needsPerson: Bool
        /// How its last turn ended; nil before any, from a host that does not say, and for a value this app does not know.
        public let lastOutcome: Outcome?
    }

    public struct Workspace: Decodable, Equatable, Sendable {
        public let base: String
        public let branch: String?
        /// The branch the worktree was cut from.
        public let from: String?
    }

    private enum CodingKeys: String, CodingKey { case id, agent, harness, folder, title, state, createdAt, lastActiveAt, archived, turn, pinned, snoozedUntil, seenAt, draft, workspace, live, preparation, kept, deleteAt, lastMessage, turns, model, lastOutcome, parentSessionId, createdBySessionId, createdElsewhere, children, diff, pr, background, providers, forkedFrom, scratch, call, callSeconds }
    private struct Kind: Decodable {
        let kind: String
        let base: String?
        let branch: String?
        let from: String?
    }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(String.self, forKey: .id)
        agent = try values.decode(String.self, forKey: .agent)
        harness = try values.decode(String.self, forKey: .harness)
        folder = try values.decode(String.self, forKey: .folder)
        title = try values.decodeIfPresent(String.self, forKey: .title)
        state = try values.decode(State.self, forKey: .state)
        createdAt = try values.decode(Int.self, forKey: .createdAt)
        lastActiveAt = try values.decode(Int.self, forKey: .lastActiveAt)
        archived = try values.decode(Bool.self, forKey: .archived)
        pinned = try values.decodeIfPresent(Bool.self, forKey: .pinned) ?? false
        snoozedUntil = try values.decodeIfPresent(Int.self, forKey: .snoozedUntil)
        seenAt = try values.decodeIfPresent(Int.self, forKey: .seenAt)
        draft = (try? values.decodeIfPresent(SessionDraftRecord.self, forKey: .draft)) ?? nil
        live = try values.decode(Bool.self, forKey: .live)
        turn = (try? values.decodeIfPresent(Bool.self, forKey: .turn)) ?? nil
        // a value this app does not know is no preparation, as a host that leaves the field out
        preparation = (try? values.decodeIfPresent(Preparation.self, forKey: .preparation)) ?? nil
        kept = try values.decodeIfPresent(Bool.self, forKey: .kept) ?? false
        deleteAt = try values.decodeIfPresent(Int.self, forKey: .deleteAt)
        lastMessage = try values.decodeIfPresent(String.self, forKey: .lastMessage)
        turns = try values.decodeIfPresent(Int.self, forKey: .turns) ?? 0
        reportsActivity = values.contains(.turns)
        model = try values.decodeIfPresent(String.self, forKey: .model)
        lastOutcome = (try? values.decodeIfPresent(Outcome.self, forKey: .lastOutcome)) ?? nil
        // a shape this app does not know is no data, never a list it cannot read
        diff = (try? values.decodeIfPresent(SessionDiff.self, forKey: .diff)) ?? nil
        pullRequest = (try? values.decodeIfPresent(SessionPullRequest.self, forKey: .pr)) ?? nil
        background = (try? values.decodeIfPresent([BackgroundTask].self, forKey: .background)) ?? []
        parentSessionId = try values.decodeIfPresent(String.self, forKey: .parentSessionId)
        createdBySessionId = try values.decodeIfPresent(String.self, forKey: .createdBySessionId)
        createdElsewhere = try values.decodeIfPresent([CreatedElsewhere].self, forKey: .createdElsewhere) ?? []
        children = try values.decodeIfPresent([Child].self, forKey: .children) ?? []
        let used = try values.decodeIfPresent([String].self, forKey: .providers) ?? []
        providers = used.isEmpty ? [harness] : used
        forkedFrom = try values.decodeIfPresent(ForkedFrom.self, forKey: .forkedFrom)
        scratch = try values.decodeIfPresent(Bool.self, forKey: .scratch) ?? false
        call = try values.decodeIfPresent(Bool.self, forKey: .call) ?? false
        callSeconds = try values.decodeIfPresent(Int.self, forKey: .callSeconds)
        let placed = try values.decodeIfPresent(Kind.self, forKey: .workspace)
        guard let placed, placed.kind == "worktree" else { workspace = nil; return }
        guard let base = placed.base else { throw DecodingError.keyNotFound(CodingKeys.workspace, .init(codingPath: decoder.codingPath, debugDescription: "a worktree without its base folder")) }
        workspace = Workspace(base: base, branch: placed.branch, from: placed.from)
    }
}

extension SessionRecord.Child {
    private enum CodingKeys: String, CodingKey { case id, agent, harness, state, title, level, needsPerson, lastOutcome }

    /// A value of `lastOutcome` this app does not know is none, never a list it cannot read.
    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(String.self, forKey: .id)
        agent = try values.decode(String.self, forKey: .agent)
        harness = try values.decode(String.self, forKey: .harness)
        state = try values.decode(SessionRecord.State.self, forKey: .state)
        title = try values.decodeIfPresent(String.self, forKey: .title)
        level = try values.decodeIfPresent(Int.self, forKey: .level)
        needsPerson = try values.decode(Bool.self, forKey: .needsPerson)
        lastOutcome = (try? values.decodeIfPresent(SessionRecord.Outcome.self, forKey: .lastOutcome)) ?? nil
    }
}
