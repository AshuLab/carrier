import Foundation
import Observation

/// What the summary of an `events` reply says of its session, the part of a row of `list` a conversation reads: its agent, whether it is in the archive,
/// whether its agent process runs and what the agent waits for in the background.
public struct SessionFacts: Equatable {
    public let agent: String?
    public let archived: Bool
    public let live: Bool
    public let background: [BackgroundTask]
    /// The folder the session works from: its worktree's base folder, else its own folder; nil from a host that does not say.
    public let baseFolder: String?
    /// The folder the session's agent runs in (the worktree's own, for a worktree session): where the files it names are; nil from a host that does not say.
    public let folder: String?
    /// The session that started this one, for a provider run (a child session, which the list leaves out and which takes no message from the person); nil for any other.
    public let parentSessionId: String?
    /// The session's title, which for a provider run is the first line of its task; nil when it has none.
    public let title: String?
    /// How many ids Clear hid from the session's lists: `endedWork` is read again when it changes; nil from a host that does not keep them.
    public let clearedWork: Int?

    public init(agent: String? = nil, archived: Bool = false, live: Bool, background: [BackgroundTask] = [], baseFolder: String? = nil, folder: String? = nil, parentSessionId: String? = nil, title: String? = nil, clearedWork: Int? = nil) {
        (self.agent, self.archived, self.live, self.background, self.baseFolder, self.folder, self.parentSessionId, self.title, self.clearedWork) = (agent, archived, live, background, baseFolder, folder, parentSessionId, title, clearedWork)
    }
}

/// The reply of `events`: the page after the cursor, the cursor to ask from next and the text of the message being written.
/// The session's state (from its summary) comes with it, as the model needs to know whether the agent is answering; so do the ids
/// of the approvals still pending (the ones the person can answer) and the options, which the slice that draws them reads.
public struct ChatEvents: Decodable, Equatable {
    public let events: [ChatEvent]
    public let cursor: Int
    /// The message being written, whole: the host answers only its new end (`streamFrom` characters of it are held), and `SessionsClient` puts the end on what it holds before the model reads it.
    public internal(set) var streaming: String
    /// Names the message `streaming` is of, and where in it the text of the reply begins (0 when it is the whole message), as the host answered; only `EventsMemory` reads them.
    let streamId: Int
    let streamFrom: Int
    public internal(set) var state: SessionRecord.State?
    /// Whether a turn is open (the model thinking or answering), from the summary's `turn`; false while only subagents run; nil from a host that does not say.
    public internal(set) var turn: Bool?
    public let pending: Set<String>
    /// What the provider offers for this session, with the current values; empty for a closed session.
    public internal(set) var options: [ChatOption]
    /// What the provider lets the person invoke; empty for a closed session.
    public internal(set) var commands: [ChatCommand]
    /// How the session's preparation stands (from its summary), nil when it is not being prepared or the host does not say.
    public internal(set) var preparation: SessionRecord.Preparation?
    /// What the session's summary says of the session itself, so the model asks for no list; nil from a host that does not say whether it runs.
    public internal(set) var facts: SessionFacts?
    /// The host's name for this version of the summary; nil from a host that does not say. Sent back in the next request, it makes the host leave the summary out while it stays as it is.
    let summaryRev: String?
    /// The host left the summary out because it is the one of `summaryRev`, which the caller sent: `state`, `turn`, `preparation` and `facts` are nil here, not gone.
    let summaryUnchanged: Bool
    /// The latest line of git's own progress while a clone runs; nil when there is none or the host leaves it out.
    public let progress: String?
    /// The host's name for this version of `options` and `commands`; nil from a host that does not say. Sent back in the next request, it makes
    /// the host leave both out while they stay as they are.
    public let listsRev: String?
    /// The host left `options` and `commands` out because they are the ones of `listsRev`, which the caller sent: they are empty here, not gone.
    public internal(set) var listsUnchanged: Bool
    /// The session has events older than the first one of `events`, of the kinds the host answers.
    public let more: Bool
    /// The host's database, written once when `sessions.db` is created: a cache kept from another one is not this host's.
    public let dbId: String

    public init(
        events: [ChatEvent], cursor: Int, streaming: String = "", state: SessionRecord.State? = nil, turn: Bool? = nil, pending: Set<String> = [], options: [ChatOption] = [],
        commands: [ChatCommand] = [], preparation: SessionRecord.Preparation? = nil, facts: SessionFacts? = nil, progress: String? = nil, listsRev: String? = nil, listsUnchanged: Bool = false, more: Bool = false, dbId: String = ""
    ) {
        self.events = events
        self.cursor = cursor
        self.streaming = streaming
        streamId = 0
        streamFrom = 0
        summaryRev = nil
        summaryUnchanged = false
        self.state = state
        self.turn = turn
        self.pending = pending
        self.options = options
        self.commands = commands
        self.preparation = preparation
        self.facts = facts
        self.progress = progress
        self.listsRev = listsRev
        self.listsUnchanged = listsUnchanged
        self.more = more
        self.dbId = dbId
    }

    /// The same reply with the lists the caller kept for `listsRev`, when the host left them out.
    func with(options: [ChatOption], commands: [ChatCommand]) -> ChatEvents {
        var copy = self
        copy.options = options
        copy.commands = commands
        copy.listsUnchanged = false
        return copy
    }

    private struct Streaming: Decodable { let id: Int; let from: Int; let text: String }

    private enum CodingKeys: String, CodingKey { case events, cursor, streaming, session, summaryRev, approvals, options, commands, progress, listsRev, listsUnchanged, more, dbId }
    private struct Summary: Decodable {
        let state: SessionRecord.State
        let turn: Bool?
        let preparation: SessionRecord.Preparation?
        /// Only a host that says whether the session runs (`live`) gives these: with an older one the model reads the lists.
        let facts: SessionFacts?
        private struct Placed: Decodable {
            let kind: String
            let base: String?
        }

        init(from decoder: Decoder) throws {
            let values = try decoder.container(keyedBy: CodingKeys.self)
            state = try values.decode(SessionRecord.State.self, forKey: .state)
            turn = (try? values.decodeIfPresent(Bool.self, forKey: .turn)) ?? nil
            preparation = (try? values.decodeIfPresent(SessionRecord.Preparation.self, forKey: .preparation)) ?? nil
            if let live = try? values.decodeIfPresent(Bool.self, forKey: .live) {
                facts = SessionFacts(
                    agent: try? values.decodeIfPresent(String.self, forKey: .agent), archived: (try? values.decodeIfPresent(Bool.self, forKey: .archived)) ?? false,
                    live: live, background: (try? values.decodeIfPresent([BackgroundTask].self, forKey: .background)) ?? [],
                    baseFolder: Self.base(values), folder: (try? values.decodeIfPresent(String.self, forKey: .folder)) ?? nil,
                    parentSessionId: (try? values.decodeIfPresent(String.self, forKey: .parentSessionId)) ?? nil,
                    title: (try? values.decodeIfPresent(String.self, forKey: .title)) ?? nil,
                    clearedWork: (try? values.decodeIfPresent(Int.self, forKey: .clearedWork)) ?? nil
                )
            } else {
                facts = nil
            }
        }

        /// A worktree session works from its base folder, any other from its own folder.
        private static func base(_ values: KeyedDecodingContainer<CodingKeys>) -> String? {
            if let placed = (try? values.decodeIfPresent(Placed.self, forKey: .workspace)) ?? nil, placed.kind == "worktree", let base = placed.base { return base }
            return (try? values.decodeIfPresent(String.self, forKey: .folder)) ?? nil
        }

        private enum CodingKeys: String, CodingKey { case state, turn, preparation, agent, archived, live, background, folder, workspace, parentSessionId, title, clearedWork }
    }
    private struct Approval: Decodable { let approvalId: String }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        events = try values.decode([ChatEvent].self, forKey: .events)
        cursor = try values.decode(Int.self, forKey: .cursor)
        let streamed = try values.decode(Streaming.self, forKey: .streaming)
        streaming = streamed.text
        streamId = streamed.id
        streamFrom = streamed.from
        let summary = try values.decodeIfPresent(Summary.self, forKey: .session)
        summaryRev = try values.decodeIfPresent(String.self, forKey: .summaryRev)
        summaryUnchanged = summary == nil && summaryRev != nil
        state = summary?.state
        turn = summary?.turn
        preparation = summary?.preparation
        facts = summary?.facts
        progress = try values.decodeIfPresent(String.self, forKey: .progress)
        pending = Set(try values.decodeIfPresent([Approval].self, forKey: .approvals)?.map(\.approvalId) ?? [])
        options = try values.decodeIfPresent([ChatOption].self, forKey: .options) ?? []
        commands = try values.decodeIfPresent([ChatCommand].self, forKey: .commands) ?? []
        listsRev = try values.decodeIfPresent(String.self, forKey: .listsRev)
        listsUnchanged = try values.decodeIfPresent(Bool.self, forKey: .listsUnchanged) ?? false
        more = try values.decodeIfPresent(Bool.self, forKey: .more) ?? false
        dbId = try values.decodeIfPresent(String.self, forKey: .dbId) ?? ""
    }
}
