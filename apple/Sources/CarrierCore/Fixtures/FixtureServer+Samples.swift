import Foundation

extension FixtureServer {
    /// What a chat agent offers: two models, one with no reasoning levels, so a tag's panel shows both.
    static func agentOffer(_ agent: String) -> [String: Any] {
        let codex = agent.hasPrefix("codex")
        let models: [[String: Any]] = codex
            ? [["id": "gpt-5.5", "label": "GPT-5.5", "efforts": ["low", "medium", "high"], "defaultEffort": "medium"], ["id": "gpt-5.5-mini", "label": "GPT-5.5 mini", "efforts": [String]()]]
            : [["id": "sonnet", "label": "Sonnet", "efforts": ["low", "medium", "high"], "defaultEffort": "medium"], ["id": "haiku", "label": "Haiku", "efforts": [String]()]]
        return ["options": [
            ["id": "model", "label": "Model", "values": models, "current": models[0]["id"] as Any],
            ["id": "effort", "label": "Effort", "values": [["id": "low", "label": "Low"], ["id": "medium", "label": "Medium"], ["id": "high", "label": "High"]], "current": "medium"],
        ], "commands": sampleCommands]
    }

    static var sampleCommands: [[String: Any]] {
        [("code-review", "Review a change adversarially", "skill"), ("tdd", "Write the test first", "skill"), ("diagnose", "Find the cause of a hard bug", "skill"),
         ("solve:land", "Merge a finished epic once a person has reviewed it, then clean up every worktree and branch it left behind", "skill"),
         ("solve:ship", "Take a ticket and carry it to done", "skill"), ("clear", "Start the context over", "command"), ("compact", "Summarize the conversation", "command")]
            .map { ["id": $0.0, "name": $0.0, "description": $0.1, "kind": $0.2] }
    }
}

extension FixtureServer {
    /// The sample for the last 24 hours: the sample's last day spread over the hours of a working day, with quiet ones, the bars keyed `YYYY-MM-DDTHH`
    /// as the host keys an hour.
    static func hourly(_ sample: [String: Any]) -> [String: Any] {
        guard let days = sample["daily"] as? [[String: Any]], let last = days.last, let date = last["date"] as? String else { return sample }
        let weights: [Double] = [0, 0, 0, 0, 0, 0, 0, 1, 3, 4, 2, 0, 0, 3, 5, 4, 2, 1, 0, 2, 3, 1, 0, 0]
        let total = weights.reduce(0, +)
        func scaled(_ value: Any?, by share: Double) -> Any {
            // a count is whole, a cost keeps its cents
            if let number = value as? Int { return Int((Double(number) * share).rounded()) }
            if let number = value as? Double { return (number * share * 100).rounded() / 100 }
            return 0
        }
        func row(_ source: [String: Any], by share: Double) -> [String: Any] {
            let tokens = (source["tokens"] as? [String: Any] ?? [:]).mapValues { scaled($0, by: share) }
            return ["tokens": tokens, "costUsd": scaled(source["costUsd"], by: share), "turns": scaled(source["turns"], by: share)]
        }
        let hours: [[String: Any]] = weights.enumerated().map { hour, weight in
            let share = weight / total
            guard weight > 0 else { return row(["tokens": [:] as [String: Any]], by: 0).merging(["date": "\(date)T\(String(format: "%02d", hour))", "providers": [:] as [String: Any]]) { $1 } }
            let providers = (last["providers"] as? [String: [String: Any]] ?? [:]).mapValues { row($0, by: share) }
            return row(last, by: share).merging(["date": "\(date)T\(String(format: "%02d", hour))", "providers": providers]) { $1 }
        }
        var made = sample
        made["daily"] = hours
        return made
    }
}
