import CryptoKit
import Foundation

// The reads the Settings pages make of This Mac's server, as the real sessions service answers them (src/sessions/engine-requests.ts, providers.ts, doctor-requests.ts), from the files of the scratch Carrier folder: `getEngineConfig`
// (the engine's defaults under `engine.json`, `orchestratorProfile` filled in), `listForgeAgents` (the registry the fixture home holds), `listDoctorChecks` (the golden `doctor.json` the home holds) and, in `providersReply`, the fields
// and `uses` of each account. The fixture is the only Swift code that reads these files: the app asks.

extension FixtureServer {
    /// A raw value of a scratch file as the typed one the pages read; nil when it does not fit.
    static func typed<Value: Decodable>(_ value: Any?, _ type: Value.Type = Value.self) -> Value? {
        guard let value, JSONSerialization.isValidJSONObject(value), let data = try? JSONSerialization.data(withJSONObject: value) else { return nil }
        let decoder = JSONDecoder()
        decoder.userInfo[.rawReply] = data
        return try? decoder.decode(Value.self, from: data)
    }

    /// The scratch `engine.json` as the pages read it.
    static func engineSettings(_ file: [String: Any]) -> EngineSettings { typed(file) ?? EngineSettings() }

    func fileObject(_ path: String) -> [String: Any]? {
        (try? Data(contentsOf: URL(fileURLWithPath: path))).flatMap { (try? JSONSerialization.jsonObject(with: $0)) as? [String: Any] }
    }

    /// The names of the accounts of the scratch `providers.json`, the three default accounts when it is not there.
    var declaredAccountNames: [String] {
        (fileObject(CarrierPlaces(folder: home).providers)?["providers"] as? [String: Any])?.keys.sorted() ?? ["claude", "codex", "agy"]
    }

    /// The bots of the scratch Agent Forge registry.
    var forgeBotNames: [String] { ((fileObject(home + "/agent-forge.json")?["agents"] as? [[String: Any]]) ?? []).compactMap { $0["name"] as? String } }

    func getEngineConfig(_ id: Int) -> Data {
        let path = CarrierPlaces(folder: home).engineConfig
        let defaults: [String: Any] = [
            "pollIntervalMinutes": 5, "finishedWindowDays": 15, "logLevel": "info",
            "labels": ["epic": "solve:epic", "ready": "solve:epic:ready", "running": "carrier:status:running", "readyForTest": "carrier:status:ready-for-test", "needsHuman": "carrier:status:needs-human"],
            "skills": ["ship": "ship", "review": ["review": "code-review", "publish": "code-post"], "fix": "code-resolve"] as [String: Any],
            "limits": ["maxConcurrentEpics": 3, "maxReviews": 5, "maxLeadRounds": 3, "maxExecutionRetries": 3, "maxExecutionHours": 4, "githubCallTimeoutSeconds": 30, "autoResume": false, "autoResumeMaxHours": 12] as [String: Any],
        ]
        guard let data = try? Data(contentsOf: URL(fileURLWithPath: path)) else {
            return Self.answer(id, ["rev": Self.digest(defaults), "exists": false, "config": defaults.merging(["repos": [Any](), "profiles": [String: Any]()]) { $1 }])
        }
        guard let file = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            return Self.refused(id, "config.problem", "\(path) is not a JSON object", ["path": "(file)", "problem": "notAnObject"])
        }
        var config = defaults.merging(file) { _, own in own }
        for key in ["limits", "skills"] { config[key] = (defaults[key] as? [String: Any] ?? [:]).merging(file[key] as? [String: Any] ?? [:]) { _, own in own } }
        config["providers"] = nil
        if config["orchestratorProfile"] == nil, let author = (config["agents"] as? [String: Any])?["author"] as? [String: Any] { config["orchestratorProfile"] = author["profile"] }
        return Self.answer(id, ["rev": Self.digest(config), "exists": true, "config": config])
    }

    private static func digest(_ value: Any) -> String {
        let body = (try? JSONSerialization.data(withJSONObject: value, options: .sortedKeys)) ?? Data()
        return SHA256.hash(data: body).prefix(8).map { String(format: "%02x", $0) }.joined()
    }

    func listForgeAgents(_ id: Int) -> Data {
        guard let data = try? Data(contentsOf: URL(fileURLWithPath: home + "/agent-forge.json")) else { return Self.answer(id, ["agents": [Any](), "registry": "none"]) }
        guard let file = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return Self.answer(id, ["agents": [Any](), "registry": "unreadable"]) }
        let agents = (file["agents"] as? [[String: Any]] ?? []).compactMap { entry -> [String: Any]? in
            guard let name = entry["name"] as? String else { return nil }
            var kept: [String: Any] = ["name": name]
            if let label = entry["label"] as? String { kept["label"] = label }
            if let appId = entry["appId"] as? String, isGitHubAppId(appId) { kept["appId"] = appId }
            return kept
        }
        return Self.answer(id, ["agents": agents, "registry": "found"])
    }

    /// The golden doctor output of the fixture home; with no `engine.json` the host refuses as it does.
    func listDoctorChecks(_ id: Int) -> Data {
        guard FileManager.default.fileExists(atPath: CarrierPlaces(folder: home).engineConfig) else {
            return Self.refused(id, "doctor.notSetUp", "Carrier is not set up on this host, so there is nothing to check")
        }
        guard let data = try? Data(contentsOf: URL(fileURLWithPath: home + "/doctor.json")), let checks = try? JSONSerialization.jsonObject(with: data) else { return Self.answer(id, ["checks": [Any]()]) }
        return Self.answer(id, ["checks": checks])
    }

    /// Who names each account of the scratch files, in the words of `removeAccount` (`accountUses` of src/config/providers-edit.ts).
    func accountUses() -> [String: [String]] { fixtureAccountUses(home: home) }
}

/// `accountUses` of a scratch Carrier folder.
func fixtureAccountUses(home: String) -> [String: [String]] {
    func fileObject(_ path: String) -> [String: Any]? {
        (try? Data(contentsOf: URL(fileURLWithPath: path))).flatMap { (try? JSONSerialization.jsonObject(with: $0)) as? [String: Any] }
    }
    let places = CarrierPlaces(folder: home)
    var uses: [String: [String]] = [:]
    func add(_ account: Any?, _ use: String) { if let name = account as? String { uses[name, default: []].append(use) } }
    let engine = fileObject(places.engineConfig) ?? [:]
    let titles = [("author", "Author"), ("reviewer", "Reviewer"), ("leadReviewer", "Lead reviewer")]
    let roles = engine["agents"] as? [String: Any] ?? [:]
    for (role, title) in titles { add((roles[role] as? [String: Any])?["provider"], title) }
    func extras(_ map: Any?, _ place: String) {
        for key in (map as? [String: Any] ?? [:]).keys.sorted() {
            guard let extra = (map as? [String: Any])?[key] as? [String: Any] else { continue }
            add(extra["provider"], "Extra reviewer \(key)\(place)")
            for step in extra["failover"] as? [[String: Any]] ?? [] { add(step["provider"], "Failover of extra reviewer \(key)\(place)") }
        }
    }
    extras(roles["extraReviewers"], "")
    for repo in engine["repos"] as? [[String: Any]] ?? [] {
        guard let name = repo["name"] as? String, let agents = repo["agents"] as? [String: Any] else { continue }
        for (role, title) in titles { add((agents[role] as? [String: Any])?["provider"], "\(title) in \(name)") }
        extras(agents["extraReviewers"], " in \(name)")
    }
    let lists = (engine["failover"] as? [String: Any])?["roles"] as? [String: Any] ?? [:]
    for (role, title) in titles { for step in lists[role] as? [[String: Any]] ?? [] { add(step["provider"], "Failover of \(title)") } }
    let agents = fileObject(places.sessionsConfig)?["agents"] as? [String: Any] ?? ["claude": ["account": "claude"], "codex": ["account": "codex"]]
    for agent in agents.keys.sorted() { add((agents[agent] as? [String: Any])?["account"], "Chat agent \(agent)") }
    return uses
}
