import Foundation

// `getEngineConfig`'s `config` (ADR 0080, docs/specs/server-front-door.md item 24): `engine.json` as the server's engine loads it, with the defaults in, as typed values with the reply's own field names.
// The Settings pages (Behavior, Roles, Watching, Identities, the Engine identity) are built from it and read no file. Every field has a default, so a golden, a fixture and a reply with no
// `engine.json` (only what has a built-in default) decode alike; the server never sends a value its schema refuses, so the app checks none of it here.

extension CodingUserInfoKey {
    /// The bytes of the reply being decoded: a dictionary has no order, and a map the file orders (`agents.extraReviewers`, ADR 0057) is read from the bytes (`OrderedMap`).
    static let rawReply = CodingUserInfoKey(rawValue: "carrier.rawReply")!
}

/// A JSON object whose members keep the order the server wrote them in: JSON decoding gives a dictionary, so the keys are read from the bytes of the reply (`CodingUserInfoKey.rawReply`).
/// Decoded with none, the keys are sorted.
public struct OrderedMap<Value: Decodable & Equatable & Sendable>: Decodable, Equatable, Sendable {
    public var keys: [String]
    public var values: [String: Value]

    public init(keys: [String] = [], values: [String: Value] = [:]) { (self.keys, self.values) = (keys, values) }

    public init(from decoder: Decoder) throws {
        let all = try [String: Value](from: decoder)
        let written = (decoder.userInfo[.rawReply] as? Data).flatMap { raw in jsonKeys(in: raw, at: decoder.codingPath.map { $0.intValue.map(String.init) ?? $0.stringValue }) } ?? []
        values = all
        keys = written.filter { all[$0] != nil } + all.keys.sorted().filter { written.contains($0) == false }
    }

    public var isEmpty: Bool { keys.isEmpty }
    /// The entries in the order of the file.
    public var entries: [(key: String, value: Value)] { keys.compactMap { key in values[key].map { (key, $0) } } }
}

/// `engine.json` as the engine loads it.
public struct EngineSettings: Decodable, Equatable, Sendable {
    public struct Limits: Decodable, Equatable, Sendable {
        public var maxConcurrentEpics = 3
        public var maxReviews = 5
        public var maxLeadRounds = 3
        public var maxExecutionRetries = 3
        /// nil is `"unlimited"`
        public var maxExecutionHours: Int? = 4
        public var githubCallTimeoutSeconds = 30

        public init() {}

        private enum Key: String, CodingKey { case maxConcurrentEpics, maxReviews, maxLeadRounds, maxExecutionRetries, maxExecutionHours, githubCallTimeoutSeconds }

        public init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: Key.self)
            maxConcurrentEpics = try container.decodeIfPresent(Int.self, forKey: .maxConcurrentEpics) ?? maxConcurrentEpics
            maxReviews = try container.decodeIfPresent(Int.self, forKey: .maxReviews) ?? maxReviews
            maxLeadRounds = try container.decodeIfPresent(Int.self, forKey: .maxLeadRounds) ?? maxLeadRounds
            maxExecutionRetries = try container.decodeIfPresent(Int.self, forKey: .maxExecutionRetries) ?? maxExecutionRetries
            githubCallTimeoutSeconds = try container.decodeIfPresent(Int.self, forKey: .githubCallTimeoutSeconds) ?? githubCallTimeoutSeconds
            if (try? container.decode(String.self, forKey: .maxExecutionHours)) == "unlimited" {
                maxExecutionHours = nil
            } else {
                maxExecutionHours = try container.decodeIfPresent(Int.self, forKey: .maxExecutionHours) ?? maxExecutionHours
            }
        }
    }

    /// A GitHub identity a role can sign as: `forge` (a bot of Agent Forge, `agent`) or `gh` (the person's own login).
    public struct Profile: Decodable, Equatable, Sendable {
        public var kind: String
        public var agent: String?
    }

    /// What a skill level says of a review's publish skill: nothing, `null` (the review skill publishes by itself) or a name.
    public enum Publish: Equatable, Sendable {
        case unset, none
        case name(String)
    }

    /// The review and publish skill of a level.
    public struct ReviewSkills: Decodable, Equatable, Sendable {
        public var review: String?
        public var publish = Publish.unset

        private enum Key: String, CodingKey { case review, publish }

        public init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: Key.self)
            review = try container.decodeIfPresent(String.self, forKey: .review)
            if container.contains(.publish) == false { publish = .unset } else if try container.decodeNil(forKey: .publish) { publish = .none } else if let name = try container.decodeIfPresent(String.self, forKey: .publish) { publish = .name(name) }
        }
    }

    /// The skills a level names: the file's own (`ship`, `fix`, `review`, `lead`), a role's, or a repo's.
    public struct Skills: Decodable, Equatable, Sendable {
        public var ship: String?
        public var fix: String?
        public var review: ReviewSkills?
        public var lead: ReviewSkills?
    }

    /// A role as the file has it: a repo's holds only the fields it overrides. An extra reviewer also has `type`, `name` and its own `failover`.
    public struct Agent: Decodable, Equatable, Sendable {
        public var profile: String?
        public var provider: String?
        public var model: String?
        public var effort: String?
        public var persona: RolePersona?
        public var skills: Skills?
        public var type: String?
        public var name: String?
        public var failover: [FailoverStep]?
    }

    public struct Agents: Decodable, Equatable, Sendable {
        public var author: Agent?
        public var reviewer: Agent?
        public var leadReviewer: Agent?
        /// nil when the level has no `extraReviewers` key; `{}` is an empty map (a repo's: no extra reviewers there).
        public var extraReviewers: OrderedMap<Agent>?

        public init(author: Agent? = nil, reviewer: Agent? = nil, leadReviewer: Agent? = nil, extraReviewers: OrderedMap<Agent>? = nil) {
            (self.author, self.reviewer, self.leadReviewer, self.extraReviewers) = (author, reviewer, leadReviewer, extraReviewers)
        }

        func role(_ role: AgentRole) -> Agent? {
            switch role {
            case .author: author
            case .reviewer: reviewer
            case .leadReviewer: leadReviewer
            }
        }
    }

    public struct Failover: Decodable, Equatable, Sendable {
        public struct Roles: Decodable, Equatable, Sendable {
            public var author: [FailoverStep]?
            public var reviewer: [FailoverStep]?
            public var leadReviewer: [FailoverStep]?
        }

        public var roles = Roles()

        private enum Key: String, CodingKey { case roles }

        public init() {}

        /// A `failover` of only `triggers` has no lists of steps.
        public init(from decoder: Decoder) throws {
            roles = try decoder.container(keyedBy: Key.self).decodeIfPresent(Roles.self, forKey: .roles) ?? Roles()
        }
    }

    public struct Repo: Decodable, Equatable, Sendable {
        public var name: String
        public var agents: Agents?
        public var skills: Skills?
    }

    public var pollIntervalMinutes = 5.0
    public var logLevel = "info"
    public var finishedWindowDays = 15
    public var limits = Limits()
    public var skills = Skills()
    public var profiles: [String: Profile] = [:]
    /// Left out of the file it is the author's profile, which the server fills in.
    public var orchestratorProfile: String?
    public var agents = Agents()
    public var failover = Failover()
    public var repos: [Repo] = []

    public init() {}

    private enum Key: String, CodingKey { case pollIntervalMinutes, logLevel, finishedWindowDays, limits, skills, profiles, orchestratorProfile, agents, failover, repos }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: Key.self)
        pollIntervalMinutes = try container.decodeIfPresent(Double.self, forKey: .pollIntervalMinutes) ?? pollIntervalMinutes
        logLevel = try container.decodeIfPresent(String.self, forKey: .logLevel) ?? logLevel
        finishedWindowDays = try container.decodeIfPresent(Int.self, forKey: .finishedWindowDays) ?? finishedWindowDays
        limits = try container.decodeIfPresent(Limits.self, forKey: .limits) ?? limits
        skills = try container.decodeIfPresent(Skills.self, forKey: .skills) ?? skills
        profiles = try container.decodeIfPresent([String: Profile].self, forKey: .profiles) ?? [:]
        orchestratorProfile = try container.decodeIfPresent(String.self, forKey: .orchestratorProfile)
        agents = try container.decodeIfPresent(Agents.self, forKey: .agents) ?? agents
        failover = try container.decodeIfPresent(Failover.self, forKey: .failover) ?? failover
        repos = try container.decodeIfPresent([Repo].self, forKey: .repos) ?? []
    }

    /// Decodes the file's JSON, keeping the order of its maps: for a test, and for the fixture server, which reads its scratch `engine.json`.
    public init(json: Data) throws {
        let decoder = JSONDecoder()
        decoder.userInfo[.rawReply] = json
        self = try decoder.decode(EngineSettings.self, from: json)
    }

    /// The watched repos, in order.
    public var repoNames: [String] { repos.map(\.name) }

    /// The file has a lead reviewer (`agents.leadReviewer`); Lead rounds means nothing until it has one.
    public var hasLeadReviewer: Bool { agents.leadReviewer != nil }
}

/// The reply of `getEngineConfig`: `exists` is false when the server has no `engine.json` (Carrier is not set up there), and then `config` holds only what has a built-in default.
/// A file the engine would not load is refused with `config.problem`, not a reply.
public struct EngineConfigRead: Decodable, Equatable, Sendable {
    public var rev: String
    public var exists: Bool
    public var config: EngineSettings
}

extension EngineConfig {
    /// The nine values the Behavior page shows, from what the server runs on.
    public init(file: EngineSettings) {
        self.init()
        pollIntervalMinutes = file.pollIntervalMinutes
        logLevel = file.logLevel
        maxConcurrentEpics = file.limits.maxConcurrentEpics
        maxReviews = file.limits.maxReviews
        maxLeadRounds = file.limits.maxLeadRounds
        maxExecutionRetries = file.limits.maxExecutionRetries
        maxExecutionHours = file.limits.maxExecutionHours
        githubCallTimeoutSeconds = file.limits.githubCallTimeoutSeconds
        finishedWindowDays = file.finishedWindowDays
    }
}
