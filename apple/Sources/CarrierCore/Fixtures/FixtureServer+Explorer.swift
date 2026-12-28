import Foundation

// What the fixture host answers for the file explorer (`sessionRoot`, `sessionFolder`, `sessionFile`, `sessionDiff`, `sessionLinks`, `sessionSearch`): `chat-explorer.json`, one made-up tree for every session, and for a few sessions the
// state their entry names (macos/README.md lists them), so each state of the panel can be looked at.

extension FixtureServer {
    private static let explorerRefusals = [
        "request.invalid": "invalid request",
        "folder.missing": "That folder does not exist",
        "folder.unreadable": "That folder cannot be read",
        "files.outside": "That link leads out of the session's folder and is not followed",
        "files.changesFailed": "What changed could not be read",
        "files.unreadable": "That file cannot be read",
        "files.diffFailed": "The changes of that file could not be read",
        "app.sessionsService.notAnswering": "The sessions service is not answering",
    ]

    /// Empty data is no answer at all, so the app waits until it gives up.
    func explorerReply(_ id: Int, _ request: [String: Any]) -> Data {
        guard let session = request["sessionId"] as? String, locked({ chatSessions.contains { $0["id"] as? String == session } }) else {
            return Self.refused(id, "session.unknown", "There is no such session")
        }
        if request["cmd"] as? String == "sessionPage" { return Self.pageReply(id, request["page"] as? String ?? "", in: locked { chatConversations[session]?.0 ?? [] }) }
        let own = (chatExplorer["sessions"] as? [String: [String: Any]])?[session] ?? [:]
        if let unanswered = explorerNoAnswer(id, own) { return unanswered }
        if request["cmd"] as? String == "sessionRoot" {
            var root = chatExplorer["root"] as? [String: Any] ?? [:]
            if own["tracked"] as? Bool == false { root["tracked"] = false }
            return Self.answer(id, root)
        }
        if request["cmd"] as? String == "sessionChanges" {
            let changes = own["changes"] as? [String: Any] ?? chatExplorer["changes"] as? [String: Any] ?? [:]
            return explorerNoAnswer(id, changes) ?? Self.answer(id, changes)
        }
        if request["cmd"] as? String == "sessionLinks" {
            // the names the tree has, as the host answers them; the others are not there
            let known = chatExplorer["links"] as? [String: [String: Any]] ?? [:]
            return Self.answer(id, ["links": (request["names"] as? [String] ?? []).compactMap { known[$0] }])
        }
        if request["cmd"] as? String == "sessionSearch" {
            // the words typed have an answer of their own, or nothing matches: the host ranks, so the golden has the order
            let found = chatExplorer["search"] as? [String: [String: Any]] ?? [:]
            let answer = found[(request["query"] as? String ?? "").lowercased()] ?? found["*"] ?? [:]
            return explorerNoAnswer(id, answer) ?? Self.answer(id, answer)
        }
        let path = request["path"] as? String ?? ""
        if request["cmd"] as? String == "sessionDiff" {
            // a changed file with no entry of its own has nothing that differs
            let diffs = chatExplorer["diffs"] as? [String: [String: Any]] ?? [:]
            var diff = diffs[path] ?? diffs["*"] ?? [:]
            if let unanswered = explorerNoAnswer(id, diff) { return unanswered }
            if request["secret"] as? Bool == true, let shown = diff["shown"] as? [String: Any] { diff = shown }
            diff["shown"] = nil
            return Self.answer(id, diff)
        }
        if request["cmd"] as? String == "sessionFile" {
            // a file with no entry of its own is the sample text
            let files = chatExplorer["files"] as? [String: [String: Any]] ?? [:]
            var content = locked { explorerFileEdits[session + "\0" + path] } ?? files[path] ?? files["*"] ?? [:]
            if let unanswered = explorerNoAnswer(id, content) { return unanswered }
            if request["secret"] as? Bool == true, let shown = content["shown"] as? [String: Any] { content = shown }
            content["shown"] = nil
            return Self.answer(id, content)
        }
        let generated = request["generated"] as? Bool ?? false
        let left = chatExplorer["generated"] as? [String: Any] ?? [:]
        switch own["state"] as? String {
        case "empty": return Self.answer(id, ["entries": [], "truncated": false, "hidden": 0])
        case "allGenerated": return Self.answer(id, generated ? left : ["entries": [], "truncated": false, "hidden": 2])
        default: break
        }
        guard var listing = (chatExplorer["folders"] as? [String: [String: Any]])?[path] else {
            // inside a generated folder there is nothing made up
            return generated ? Self.answer(id, ["entries": [], "truncated": false, "hidden": 0]) : Self.refused(id, "folder.missing", "That folder does not exist")
        }
        if let unanswered = explorerNoAnswer(id, listing) { return unanswered }
        if generated, path.isEmpty {
            listing["entries"] = (left["entries"] as? [Any] ?? []) + (listing["entries"] as? [Any] ?? [])
            listing["hidden"] = 0
        }
        return Self.answer(id, listing)
    }

    /// A file of the made-up tree now holds `text` in `session` (a new `rev`, as a digest of the content is), and the connections subscribed to the files of that session are told something changed, as the host does.
    func changeExplorerFile(_ path: String, text: String, rev: String, in session: String) {
        locked { explorerFileEdits[session + "\0" + path] = ["state": "text", "text": text, "cut": false, "rev": rev] }
        announceFilesChanged(of: session)
    }

    /// A session that names `editsFile` in `chat-explorer.json` has its host change that file a few seconds after the panel subscribes to the session's files, once, as an agent writing to it would: "this file changed" can be seen under `--fixture`.
    func editFilesOfExplorer(in sessions: [String]) {
        for session in sessions {
            guard let edit = (chatExplorer["sessions"] as? [String: [String: Any]])?[session]?["editsFile"] as? [String: Any], let path = edit["path"] as? String else { continue }
            guard locked({ explorerFileEdits[session + "\0" + path] == nil }) else { continue }
            DispatchQueue.global().asyncAfter(deadline: .now() + (edit["after"] as? Double ?? 4)) { [self] in
                guard locked({ explorerFileEdits[session + "\0" + path] == nil }) else { return }
                let text = ((chatExplorer["files"] as? [String: [String: Any]])?[path]?["text"] as? String ?? "") + "This line was added while the file was open.\n"
                changeExplorerFile(path, text: text, rev: "edited", in: session)
            }
        }
    }

    private func explorerNoAnswer(_ id: Int, _ entry: [String: Any]) -> Data? {
        if entry["silent"] as? Bool == true { return Data() }
        guard let code = entry["refusal"] as? String else { return nil }
        return Self.refused(id, code, Self.explorerRefusals[code] ?? code)
    }
}
