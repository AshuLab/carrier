import Foundation

@testable import CarrierCore

/// A fake sessions service that answers only the reads of the Settings pages: each answers what the test sets (a value or an error), counts how often it was asked and can take a while.
final class ServerReadsHost: SessionsHost, @unchecked Sendable {
    private let lock = NSLock()
    private var counts: [String: Int] = [:]

    var engine: Result<EngineConfigRead, Error> = .failure(ControlError.closed)
    var forge: Result<ForgeAgentsRead, Error> = .failure(ControlError.closed)
    var accounts: Result<HostProviders, Error> = .failure(ControlError.closed)
    /// How long the reads take, in milliseconds.
    var delay = 0

    func asked(_ request: String) -> Int { lock.withLock { counts[request] ?? 0 } }

    private func answer<Value>(_ request: String, _ result: Result<Value, Error>) async throws -> Value {
        lock.withLock { counts[request, default: 0] += 1 }
        if delay > 0 { try? await Task.sleep(for: .milliseconds(delay)) }
        return try result.get()
    }

    /// What the host pushes about `engine.json`: nil is a host that does not push, as one that cannot be asked now.
    var configNotices: AsyncStream<String>?
    func engineConfigNotices() async -> AsyncStream<String>? { configNotices }

    func engineConfig() async throws -> EngineConfigRead { try await answer("getEngineConfig", engine) }
    func forgeAgents() async throws -> ForgeAgentsRead { try await answer("listForgeAgents", forge) }
    func providers() async throws -> HostProviders { try await answer("providers", accounts) }

    func agents() async throws -> [ChatAgent] { [] }
    func open(plan: SessionPlan) async throws -> String { "" }
    func workspace(_ folder: String) async throws -> WorkspaceInfo { WorkspaceInfo(folder: folder, git: false) }
    func fetch(_ folder: String, ifStale: Bool) async throws -> WorkspaceInfo { WorkspaceInfo(folder: folder, git: false) }
    func suggestName(_ folder: String) async throws -> String { "" }
    func checkName(_ folder: String, _ name: String) async throws -> NameCheck { NameCheck(valid: true, free: true) }
    func list(archived: Bool) async throws -> [SessionRecord] { [] }
    func resume(_ id: String) async throws {}
    func send(_ id: String, _ text: String) async throws {}
    func send(_ id: String, _ text: String, command: String?) async throws {}
    func interrupt(_ id: String) async throws {}
    func archive(_ id: String, _ archived: Bool) async throws {}
    func delete(_ id: String) async throws {}
    func githubRepos(page: Int) async throws -> GithubReposPage { throw ControlError.closed }
    func deletePreview(_ ids: [String]) async throws -> [SessionDeletePreview] { [] }
    func answer(_ id: String, approval: String, choice: String, answers: [String: String]?) async throws {}
    func events(_ id: String, after: Int, limit: Int) async throws -> ChatEvents { ChatEvents(events: [], cursor: after, options: [], commands: []) }
    func setOption(_ id: String, option: String, value: String) async throws {}
}

/// `getEngineConfig`'s reply as a test writes it: the `engine.json` text of a host that has one.
func engineRead(_ json: String, rev: String = "r1") -> EngineConfigRead {
    let data = Data(#"{"rev":"\#(rev)","exists":true,"config":\#(json)}"#.utf8)
    let decoder = JSONDecoder()
    decoder.userInfo[.rawReply] = data
    do { return try decoder.decode(EngineConfigRead.self, from: data) } catch { fatalError("\(error)") }
}

func forgeRead(registry: String = "found", agents: String = "[]") -> ForgeAgentsRead {
    do { return try JSONDecoder().decode(ForgeAgentsRead.self, from: Data(#"{"registry":"\#(registry)","agents":\#(agents)}"#.utf8)) } catch { fatalError("\(error)") }
}
