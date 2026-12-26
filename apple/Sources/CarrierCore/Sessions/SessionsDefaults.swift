import Foundation
import Observation

// What a host's `sessions.json` says (ADR 0080, step 4): the ages of the session clock, where a new worktree is cut, when an idle session sleeps, and what a new session opens with
// and where it works (`newSession`). The host owns them, so a session started without this app (a CLI, a web client, another machine) has them too; the app reads them from the host
// (`getSessionsSettings`) and changes This Mac's through `editSessionsSettings` (ConfigRequests.swift). Nothing of it is kept in the app's preferences.

/// What a new session on a host opens with and where it works, and where a worktree is cut: the host's own, which a draft shows before the person changes it for that one session.
public struct SessionsDefaults: Equatable, Sendable {
    /// The provider (an agent of the host), its model and reasoning, and the access options; each empty when the host names none, and the session then takes
    /// the first provider that can work and that provider's own model and level.
    public var start: NewSessionStart
    public var workIn: WorkIn
    public var worktreeStart: WorktreeStart

    public init(start: NewSessionStart = NewSessionStart(), workIn: WorkIn = .baseFolder, worktreeStart: WorktreeStart = defaultWorktreeStart) {
        self.start = start
        self.workIn = workIn
        self.worktreeStart = worktreeStart
    }
}

/// The most the person's instructions can have, and their length as the host counts it (`instructionsLimit` of `src/sessions/config.ts`).
public let sessionInstructionsLimit = 2000
public func sessionInstructionsLength(_ text: String) -> Int { text.utf16.count }

/// `getSessionsSettings`: the settings of the host's `sessions.json` as the host reads them, with the defaults in. A value the host would not have sent reads as its default.
public struct SessionsSettingsRead: Decodable, Equatable, Sendable {
    public var ages = SessionAges()
    public var scratchAges = SessionAges.scratchDefaults
    public var callAge = SessionAge.days(defaultCallDeleteAfterDays)
    public var idleClose = defaultIdleClose
    public var defaults = SessionsDefaults()
    /// The person's own instructions, empty when there are none; nil from a host that has no such setting.
    public var instructions: String?

    public init() {}

    private enum Key: String, CodingKey {
        case settings, archiveAfterDays, deleteAfterDays, scratchArchiveAfterDays, scratchDeleteAfterDays, callDeleteAfterDays, worktreeStart, idleCloseMinutes, newSession, instructions, agent, model, effort, access, workIn
    }

    public init(from decoder: Decoder) throws {
        let settings = try decoder.container(keyedBy: Key.self).nestedContainer(keyedBy: Key.self, forKey: .settings)
        func age(_ key: Key, _ fallback: Int) -> SessionAge {
            if let days = try? settings.decode(Int.self, forKey: key), days > 0 { return .days(days) }
            return (try? settings.decode(String.self, forKey: key)) == "never" ? .never : .days(fallback)
        }
        ages = SessionAges(archive: age(.archiveAfterDays, defaultArchiveAfterDays), delete: age(.deleteAfterDays, defaultDeleteAfterDays))
        scratchAges = SessionAges(archive: age(.scratchArchiveAfterDays, defaultScratchArchiveAfterDays), delete: age(.scratchDeleteAfterDays, defaultScratchDeleteAfterDays))
        callAge = age(.callDeleteAfterDays, defaultCallDeleteAfterDays)
        idleClose = (try? settings.decode(Int.self, forKey: .idleCloseMinutes)).flatMap(IdleClose.init(rawValue:)) ?? defaultIdleClose
        defaults.worktreeStart = (try? settings.decode(String.self, forKey: .worktreeStart)).flatMap(WorktreeStart.init(rawValue:)) ?? defaultWorktreeStart
        instructions = try? settings.decode(String.self, forKey: .instructions)
        guard let new = try? settings.nestedContainer(keyedBy: Key.self, forKey: .newSession) else { return }
        func text(_ key: Key) -> String { (try? new.decode(String.self, forKey: key)) ?? "" }
        defaults.start = NewSessionStart(agent: text(.agent), model: text(.model), effort: text(.effort), access: (try? new.decode([String: String].self, forKey: .access)) ?? [:])
        defaults.workIn = WorkIn(rawValue: text(.workIn)) ?? .baseFolder
    }
}

/// What each host says its new sessions open with, by host id (`ServerChoice.id`): read from the host when a draft loads, when the palette opens and when the Sessions page does, and kept
/// for the views that draw from it. A host that does not answer leaves what was known, else the built-in defaults.
@MainActor @Observable public final class SessionsDefaultsStore {
    public static let shared = SessionsDefaultsStore()

    public private(set) var byHost: [String: SessionsDefaults] = [:]

    public init() {}

    public func defaults(host: String) -> SessionsDefaults { byHost[host] ?? SessionsDefaults() }

    /// Asks the host and keeps its answer; false, with what was known left as it was, when it does not answer.
    @discardableResult public func refresh(host: String, client: SessionsHost) async -> SessionsSettingsRead? {
        guard let read = try? await client.sessionsSettings() else { return nil }
        byHost[host] = read.defaults
        return read
    }

    /// What was just written to the host, so what draws from it follows at once.
    public func set(_ defaults: SessionsDefaults, host: String) { byHost[host] = defaults }
}
