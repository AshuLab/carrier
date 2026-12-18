import Foundation

/// What a sessions service says on its own over a connection that asked it to (`subscribe`, capability `liveUpdates`): one JSON line with an `event` and no `id`, like the hello, that
/// only says something changed. It carries no state: the app asks for the state ("notification, then pull"), and a notice may be lost, so the app also reads on a slow timer.
enum HostNotice: Equatable, Sendable {
    /// Anything `list` shows changed; `rev` is the list's revision.
    case sessions(rev: Int)
    /// A session the connection subscribed to has new events; `cursor` is its latest event cursor, the number `events` answers as `cursor`.
    case session(id: String, cursor: Int)
    /// The host's agents or accounts changed (capability `offers`); `rev` is the revision of its offers now, so a client that holds it has nothing to read.
    case offers(rev: String)
    /// The host's projects list changed (capability `projectsNotices`); `rev` is the revision `listProjects` answers now, so a client that holds it has nothing to read.
    case projects(rev: String)
    /// The host's `engine.json` changed; `rev` is the revision `getEngineConfig` answers now, so a client that holds it has nothing to read.
    case engineConfig(rev: String)
    /// Something under the folder of a session the connection subscribed to the files of (`fileSessionIds`) changed, or its turn ended: the file explorer reads again what it shows.
    case files(sessionId: String)

    /// The notice a line says; nil for an event this app does not know (a newer service may say more), and for a line that does not say what it should.
    init?(line: Data) {
        guard let object = (try? JSONSerialization.jsonObject(with: line)) as? [String: Any], object["event"] as? String == "changed" else { return nil }
        switch object["topic"] as? String {
        case "sessions":
            guard let rev = object["rev"] as? Int else { return nil }
            self = .sessions(rev: rev)
        case "session":
            guard let id = object["sessionId"] as? String, let cursor = object["cursor"] as? Int else { return nil }
            self = .session(id: id, cursor: cursor)
        case "offers":
            guard let rev = object["rev"] as? String else { return nil }
            self = .offers(rev: rev)
        case "projects":
            guard let rev = object["rev"] as? String else { return nil }
            self = .projects(rev: rev)
        case "engineConfig":
            guard let rev = object["rev"] as? String else { return nil }
            self = .engineConfig(rev: rev)
        case "files":
            guard let id = object["sessionId"] as? String else { return nil }
            self = .files(sessionId: id)
        default:
            return nil
        }
    }
}

/// What `subscribe` answers: the list's revision and the current event cursor of each subscribed session that exists (an unknown id is left out).
struct SubscribeReply: Decodable, Sendable {
    let rev: Int
    let cursors: [String: Int]
    /// The revision `listProjects` answers now, for a connection subscribed to the projects.
    let projectsRev: String?
    /// The revision `getEngineConfig` answers now, for a connection subscribed to the engine config.
    let engineConfigRev: String?
}

/// The most sessions one connection subscribes to, which the service enforces too.
let maxSubscribedSessions = 50
