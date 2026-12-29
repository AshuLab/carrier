import Foundation

/// What a fixture host answers for the settings of the calls of phones, as `carrier call-host` does. Its voices say nothing.
struct FixtureCallSettings {
    private var chosen: [String: Any] = ["agent": "Claude Work", "model": "", "language": "", "voice": "f1", "messageBox": false]

    mutating func reply(_ command: String, id: Int, request: [String: Any]) -> String {
        if command == "sample" { return FixtureNewSession.line(id, ["sound": AudioSound.encode([Float](repeating: 0, count: 24_000)), "rate": 24_000]) }
        if request["agent"] != nil { chosen["model"] = "" }
        for (name, value) in request where chosen[name] != nil { chosen[name] = value }
        let language = chosen["language"] as? String ?? ""
        let more: [String: Any] = [
            "agents": ["Claude Work", "Codex"], "models": [["id": "opus", "label": "Opus 5.6"], ["id": "haiku", "label": "Haiku 5.5"]],
            "languages": ["es", "en", "fr", "de", "it", "pt", "ru"], "spoken": language.isEmpty ? "en" : language, "canSample": true,
            "voices": AudioCatalog.voices.map { ["id": $0.id, "name": $0.name, "female": $0.female, "trait": $0.trait] as [String: Any] },
        ]
        return FixtureNewSession.line(id, chosen.merging(more) { kept, _ in kept })
    }
}
