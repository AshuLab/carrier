import Foundation

// The requests of the `config` capability that change `projects.json` and `projectsFolder` of `sessions.json` (docs/specs/macos-app-as-the-base-for-a-web-front-end.md,
// section 6; ADR 0053): the app asks, Node's code writes. Each takes what the Swift function it replaced took. Sent like `editSessionsSettings` (ConfigRequests.swift).

/// What a request sets a key of `defaults` to: text or a map of text, or `remove` (`null`, which takes the key out).
public enum ConfigValue: Equatable, Sendable {
    case text(String), map([String: String]), remove

    var json: Any {
        switch self {
        case .text(let text): text
        case .map(let map): map
        case .remove: NSNull()
        }
    }

    init(_ text: String?) { self = text.map(ConfigValue.text) ?? .remove }
}

/// What a typed request does to one field of a project: leaves it out of the request, sets it, or clears it (`null`).
public enum FieldChange<Value: Equatable & Sendable>: Equatable, Sendable {
    case keep, set(Value), clear

    init(_ value: Value?) { self = value.map(FieldChange.set) ?? .clear }

    /// The member the request carries, nil when the field is left out.
    var json: Any? {
        switch self {
        case .keep: nil
        case .set(let value): value
        case .clear: NSNull()
        }
    }
}

/// One change to the person's projects, as the request that asks for it.
public enum ProjectsChange: Equatable {
    case add(folder: String)
    case remove(path: String)
    /// `updateProject`: at least one field. `pinned` and `hidden` false take the key out of the entry; a `name` that is cleared goes back to the folder's.
    case update(path: String, name: FieldChange<String> = .keep, pinned: Bool? = nil, hidden: Bool? = nil)
    case move(path: String, folder: String)
    /// `updateProjectIcon`: the colour and the mark as set or cleared; the image can only be taken out here (`clearImage`), it is put by `setProjectIconImage`.
    case updateIcon(path: String, color: FieldChange<String> = .keep, mark: FieldChange<String> = .keep, clearImage: Bool = false)
    case updateDefaults(path: String, changes: [String: ConfigValue])
    case updateTags(path: String, add: [String], remove: [String])
    case updateActions(path: String, actions: [ProjectAction])
    case setFolder(String)

    /// The request's name on the socket.
    public var cmd: String {
        switch self {
        case .add: "addProject"
        case .remove: "removeProject"
        case .update: "updateProject"
        case .move: "moveProject"
        case .updateIcon: "updateProjectIcon"
        case .updateDefaults: "updateProjectDefaults"
        case .updateTags: "updateProjectTags"
        case .updateActions: "updateProjectActions"
        case .setFolder: "setProjectsFolder"
        }
    }

    /// The request's fields (everything but `cmd` and `id`).
    var body: [String: Any] {
        switch self {
        case .add(let folder), .setFolder(let folder): ["folder": folder]
        case .remove(let path): ["path": path]
        case .update(let path, let name, let pinned, let hidden):
            ["path": path].merging(["name": name.json, "pinned": pinned, "hidden": hidden].compactMapValues { $0 }) { $1 }
        case .move(let path, let folder): ["path": path, "folder": folder]
        case .updateIcon(let path, let color, let mark, let clearImage):
            ["path": path, "changes": ["color": color.json, "mark": mark.json, "image": clearImage ? NSNull() : nil].compactMapValues { $0 }]
        case .updateDefaults(let path, let changes): ["path": path, "changes": changes.mapValues(\.json)]
        case .updateTags(let path, let add, let remove): ["path": path, "add": add, "remove": remove]
        case .updateActions(let path, let actions): ["path": path, "actions": actions.map { encodedProjectAction($0) ?? [:] }]
        }
    }

    private func data(_ object: [String: Any]) -> Data {
        (try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys, .withoutEscapingSlashes])) ?? Data("{}".utf8)
    }

    /// The fields as `sessionsRequest` appends them to the request: the members of the object, after a comma.
    var fields: String { "," + String(decoding: data(body).dropFirst().dropLast(), as: UTF8.self) }

    /// The request as `carrier config` reads it: the socket's request without its `id`, one line.
    var request: Data { data(body.merging(["cmd": cmd]) { $1 }) + Data("\n".utf8) }
}

/// The reply of a project request: `added` and the entry as the file has it (`addProject`), the path that went (`removeProject`), or the entry (the others);
/// `setProjectsFolder` answers its `projectsFolder`.
public struct ProjectsChanged: Decodable, Equatable {
    public struct Saved: Decodable, Equatable {
        public let path: String?
        public let projectsFolder: String?
    }

    public let added: Bool?
    public let removed: String?
    public let saved: Saved?
}
