import Foundation

// What a fixture host answers to `saveNewDraft` and `deleteNewDraft`: the unsent New session drafts it keeps and lists beside its sessions, as the real service does (ADR 0110). In memory: they go with the host.

enum FixtureDrafts {
    /// Saves the draft of a request over the one it names (`draftId`), else as a new one, newest first; nil for a request with no plan.
    static func save(_ request: [String: Any], in drafts: inout [[String: Any]]) -> [String: Any]? {
        guard let plan = request["plan"] as? [String: Any] else { return nil }
        let id = request["draftId"] as? String ?? UUID().uuidString.lowercased()
        let record: [String: Any] = [
            "id": id, "plan": plan, "text": request["text"] as? String ?? "", "files": request["files"] ?? [Any](), "references": request["references"] ?? [Any](),
            "updatedAt": request["updatedAt"] ?? Int(Date().timeIntervalSince1970 * 1000),
        ]
        drafts.removeAll { $0["id"] as? String == id }
        drafts.insert(record, at: 0)
        return record
    }
}
