import Foundation
import Observation

// The skills the harness of a role's account lists, which the sessions service answers to `listSkills` (src/sessions/skill-list.ts, announced as `skillList`), and the line the Skills group
// shows from it: whose list it is, how many skills it holds and when it was read (docs/macos/settings-carrier.md, "Skills"). What picks from the list is the next section's.

/// One skill the harness lists.
public struct ListedSkill: Decodable, Equatable, Sendable {
    /// Where it comes from: Solve's plugin, the person's own, any other plugin, or claude.ai. An origin this app does not know reads as a plugin's.
    public enum Origin: String, Equatable, Sendable {
        case solve, own, plugin
        case claudeAI = "claude.ai"
    }

    public let name: String
    public let description: String
    public let origin: Origin
    /// false for a skill the harness lists and has turned off
    public let on: Bool

    public init(name: String, description: String, origin: Origin, on: Bool) {
        (self.name, self.description, self.origin, self.on) = (name, description, origin, on)
    }

    private enum Keys: String, CodingKey { case name, description, origin, on }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: Keys.self)
        name = try values.decode(String.self, forKey: .name)
        description = try values.decode(String.self, forKey: .description)
        origin = Origin(rawValue: try values.decode(String.self, forKey: .origin)) ?? .plugin
        on = try values.decode(Bool.self, forKey: .on)
    }
}

/// What `listSkills` answers: the skills of the account a role runs on, by its harness. `approximate` is a list read from folders because the harness did not answer: a name that is not on it may still exist.
public struct SkillListReply: Decodable, Equatable, Sendable {
    /// `claude`, `codex` or `agy`
    public let harness: String
    /// the account as the app shows it (its display name, else its key)
    public let account: String
    public let skills: [ListedSkill]
    public let approximate: Bool
    /// when the engine read it, ms since epoch
    public let at: Int

    public init(harness: String, account: String, skills: [ListedSkill], approximate: Bool, at: Int) {
        (self.harness, self.account, self.skills, self.approximate, self.at) = (harness, account, skills, approximate, at)
    }
}

extension ControlClient {
    /// The skills of the account `role` runs on; `fresh` skips the 60 seconds the sessions service keeps an answer. nil, with nothing sent, when the host does not announce `skillList` (a host older than the app).
    /// A refusal (a role the file does not hold, a provider that is not an account) throws `.remote` and says nothing about the engine.
    public func listSkills(role: RoleSlot, fresh: Bool = false) throws -> SkillListReply? {
        // the reviewer being added is not in the file yet: there is no list to ask for
        guard role != .draft else { throw ControlError.remote(.rangeInvalid) }
        let target = role.agentRole.map { jsonString($0.rawValue) } ?? "{\"extraReviewer\":\(jsonString(role.name))}"
        return try request("listSkills", requires: .skillList, fields: ",\"role\":\(target)" + (fresh ? ",\"fresh\":true" : ""), as: SkillListReply.self)
    }
}

/// Where one role's skill list is: being read, read, not readable (refused, or the host did not answer) or not offered by a host older than the app.
public enum SkillListState: Equatable {
    case reading
    case read(SkillListReply)
    case failed
    /// the host that answers is older than the app and does not list `skillList`: it is said in the words that say to restart it
    case needsNewerHost
}

/// What the Skills group's line says. Never blank: reading, failed and read each have words.
public struct SkillListLine: Equatable {
    public enum Kind: Equatable { case reading, failed, needsNewerHost, read, approximate }

    public let kind: Kind
    /// the words of the line (the whole sentence for a list that was read)
    public let text: String
    /// what an approximate list adds, for the tip and the spoken line
    public let help: String?
    /// the button that asks again is on while nothing is being read
    public var canAskAgain: Bool { kind != .reading }

    /// `now` is the clock; the words for the time of the reading go from "just now" to what a relative formatter says.
    public init(_ state: SkillListState, now: Date = Date(), bundle: Bundle? = nil, locale: Locale = .current) {
        switch state {
        case .reading:
            (kind, text, help) = (.reading, Copy.rolesSkillListReading(bundle: bundle, locale: locale), nil)
        case .failed:
            (kind, text, help) = (.failed, Copy.rolesSkillListFailed(bundle: bundle, locale: locale), nil)
        case .needsNewerHost:
            (kind, text, help) = (.needsNewerHost, Copy.rolesSkillListNeedsNewerHost(bundle: bundle, locale: locale), nil)
        case .read(let list):
            let harness = harnessTitle(list.harness)
            let when = Self.when(Date(timeIntervalSince1970: Double(list.at) / 1000), now: now, bundle: bundle, locale: locale)
            if list.approximate {
                kind = .approximate
                text = Copy.rolesSkillListLineApproximate(harness: harness, account: list.account, count: list.skills.count, when: when, bundle: bundle, locale: locale)
                help = Copy.rolesSkillListApproximateHelp(harness: harness, bundle: bundle, locale: locale)
            } else {
                kind = .read
                text = Copy.rolesSkillListLine(harness: harness, account: list.account, count: list.skills.count, when: when, bundle: bundle, locale: locale)
                help = nil
            }
        }
    }

    static func when(_ at: Date, now: Date, bundle: Bundle?, locale: Locale) -> String {
        guard now.timeIntervalSince(at) >= 60 else { return Copy.rolesSkillListNow(bundle: bundle, locale: locale) }
        let formatter = RelativeDateTimeFormatter()
        formatter.locale = locale
        formatter.unitsStyle = .full
        return formatter.localizedString(for: at, relativeTo: now)
    }
}

/// The tool's name as the app writes it; a harness it does not know is shown as the engine named it.
func harnessTitle(_ harness: String) -> String { harnesses.first { $0.id == harness }?.title ?? harness }

/// The skill list of each role of the Roles page, asked when the page opens and again when the person asks. A role is asked again when the account it runs on changed (its provider).
@MainActor @Observable public final class SkillLists {
    public typealias Fetch = @Sendable (RoleSlot, Bool) async throws -> SkillListReply?

    public private(set) var states: [RoleSlot: SkillListState] = [:]
    @ObservationIgnored private var providers: [RoleSlot: String?] = [:]
    @ObservationIgnored private let fetch: Fetch

    public init(fetch: @escaping Fetch) { self.fetch = fetch }

    public func state(for slot: RoleSlot) -> SkillListState? { states[slot] }

    /// Reads the lists of the roles that have none yet, or whose provider changed; the others are left as they are. With `refresh` it reads every one that is not being read, as the page does when it opens.
    public func ensure(_ roles: [(slot: RoleSlot, provider: String?)], refresh: Bool = false) async {
        let missing = roles.filter { role in
            if states[role.slot] == .reading { return false }
            return refresh || states[role.slot] == nil || providers[role.slot] != .some(role.provider)
        }
        for role in missing {
            providers[role.slot] = role.provider
            states[role.slot] = .reading
        }
        await withTaskGroup(of: Void.self) { group in
            for role in missing { group.addTask { await self.read(role.slot, fresh: false) } }
        }
    }

    /// Reads one role's list again from the harness, not from what the engine kept.
    public func askAgain(_ slot: RoleSlot) async { await read(slot, fresh: true) }

    private func read(_ slot: RoleSlot, fresh: Bool) async {
        states[slot] = .reading
        do {
            if let reply = try await fetch(slot, fresh) { states[slot] = .read(reply) } else { states[slot] = .failed }
        } catch ControlError.remote(let refusal) where refusal.code == Refusal.configNeedsNewerHost.code {
            states[slot] = .needsNewerHost
        } catch {
            states[slot] = .failed
        }
    }

    /// The app's fetch: the sessions service's socket, one connection for each request, off the cooperative pool. The host waits for the harness up to 20 seconds, so this waits for 30.
    public static func socketFetch(socketPath: @escaping @Sendable () -> String = { sessionsSocketPath() }) -> Fetch {
        { slot, fresh in
            try await withCheckedThrowingContinuation { answer in
                skillListQueue.async {
                    answer.resume(with: Result {
                        guard let client = ControlClient.connect(path: socketPath(), timeout: 30) else { return nil }
                        defer { client.close() }
                        _ = try client.supportedHello()
                        // a host that does not list `skillList` is older than the app: it is sent nothing and the person is told to restart it
                        guard let reply = try client.listSkills(role: slot, fresh: fresh) else { throw ControlError.remote(.configNeedsNewerHost) }
                        return reply
                    })
                }
            }
        }
    }
}

private let skillListQueue = DispatchQueue(label: "carrier.skill-list", qos: .userInitiated, attributes: .concurrent)
