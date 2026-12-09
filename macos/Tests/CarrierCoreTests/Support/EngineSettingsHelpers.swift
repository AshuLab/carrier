import Foundation

@testable import CarrierCore

/// `getEngineConfig`'s `config` for a test: the JSON of an `engine.json` (or of the reply's `config`, which has the same keys) as the typed value the pages are built from, its maps in the order written.
func settings(_ json: String) -> EngineSettings { settings(Data(json.utf8)) }

func settings(_ json: Data) -> EngineSettings {
    do { return try EngineSettings(json: json) } catch { fatalError("not an engine config: \(error)") }
}

func settings(contentsOf url: URL) throws -> EngineSettings { settings(try Data(contentsOf: url)) }

/// The accounts a host that has no `providers.json` lists.
let defaultAccounts = ["claude", "codex", "agy"]

/// The bots `listForgeAgents` gives for a host: `agents` is the reply's list as JSON; nil is a host with no registry, and a list that does not decode is an unreadable one.
func forgeBots(agents: String?, bundle: Bundle? = nil, locale: Locale = .current) -> ForgeBots {
    let state = agents == nil ? "none" : "found"
    let body = #"{"registry": "\#(state)", "agents": \#(agents ?? "[]")}"#
    guard let read = try? JSONDecoder().decode(ForgeAgentsRead.self, from: Data(body.utf8)) else {
        return ForgeBots(read: try? JSONDecoder().decode(ForgeAgentsRead.self, from: Data(#"{"registry": "unreadable", "agents": []}"#.utf8)), bundle: bundle, locale: locale)
    }
    return ForgeBots(read: read, bundle: bundle, locale: locale)
}

/// A host that did not answer at all.
func silentForgeBots(bundle: Bundle? = nil, locale: Locale = .current) -> ForgeBots { ForgeBots(read: nil, bundle: bundle, locale: locale) }

/// The `agents` list of an Agent Forge registry file, as `listForgeAgents` gives it.
func forgeRegistryAgents(_ registryFile: String) -> String {
    guard let object = try? JSONSerialization.jsonObject(with: Data(registryFile.utf8)) as? [String: Any], let agents = object["agents"],
          let data = try? JSONSerialization.data(withJSONObject: agents) else { return "not json" }
    return String(decoding: data, as: UTF8.self)
}

/// What the host's `providers` says of the accounts of a file: its own keys.
func accounts(in json: Data?) -> [HostProviders.Account] {
    guard let json, let file = (try? JSONSerialization.jsonObject(with: json)) as? [String: Any], let map = file["providers"] as? [String: [String: Any]] else { return [] }
    return map.compactMap { name, entry in
        var wire = entry
        wire["name"] = name
        wire["found"] = true
        wire["state"] = "ready"
        return (try? JSONSerialization.data(withJSONObject: wire)).flatMap { try? JSONDecoder().decode(HostProviders.Account.self, from: $0) }
    }
}

func accountDraft(named name: String, in json: Data?) -> AccountDraft? {
    accounts(in: json).first { $0.name == name }.map { AccountDraft(account: $0) }
}

/// The `providers.json` of the folder the fake host writes into (the host's file, which the app never reads: it asks).
struct ProvidersFile {
    let url: URL
    init(folder: String) { url = URL(fileURLWithPath: CarrierPlaces(folder: folder).providers) }
    var exists: Bool { FileManager.default.fileExists(atPath: url.path) }
    func read() throws -> Data? { exists ? try Data(contentsOf: url) : nil }
}

/// The state of a Health page whose host answered these checks (the `checks` of `listDoctorChecks`, as JSON).
func doctorChecksState(_ json: String) -> DoctorState {
    do { return .checks(try JSONDecoder().decode([DoctorCheck].self, from: Data(json.utf8))) } catch { fatalError("not the checks of a doctor: \(error)") }
}

/// What `providers` answers for the text of a `providers.json`: its accounts, or the three default ones (`fileExists` false) of a host with no file.
func hostProviders(fileJSON: String?) -> HostProviders {
    let wire: [[String: Any]]
    if let fileJSON {
        let map = ((try? JSONSerialization.jsonObject(with: Data(fileJSON.utf8))) as? [String: Any])?["providers"] as? [String: [String: Any]] ?? [:]
        wire = map.keys.sorted().map { name in map[name]!.merging(["name": name, "found": true, "state": "ready"]) { $1 } }
    } else {
        wire = defaultAccounts.map { ["name": $0, "harness": $0, "found": true, "state": "ready"] }
    }
    let body: [String: Any] = ["fileExists": fileJSON != nil, "accounts": wire, "unadded": [Any](), "servers": [Any]()]
    do { return try JSONDecoder().decode(HostProviders.self, from: JSONSerialization.data(withJSONObject: body)) } catch { fatalError("\(error)") }
}
