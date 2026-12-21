import Foundation
import Testing

@testable import CarrierCore

// The iPhone's Remote Hosts pages: a host's sessions of the moment, its accounts' limits, how it is reached and what its Edit sheet writes.

private let now = Date(timeIntervalSince1970: 1_800_000_000)

private func row(_ id: String, host: String = "a", state: SessionState = .idle, minutesAgo: Int = 1, archived: Bool = false) -> SessionRow {
    SessionRow(id: id, host: host, title: id, workspace: "w", agent: "claude", state: state, updatedAt: now.addingTimeInterval(Double(-60 * minutesAgo)), archived: archived)
}

@Test func aHostsNowIsWhatNeedsThePersonThenWhatWorksAndNoMoreThanThree() {
    let rows = [
        row("working", state: .working, minutesAgo: 1), row("idle"), row("needs old", state: .waiting, minutesAgo: 9), row("needs new", state: .waiting, minutesAgo: 2),
        row("working old", state: .working, minutesAgo: 30), row("another host", host: "b", state: .waiting), row("archived", state: .waiting, archived: true),
    ]
    #expect(hostNowSessions(rows, host: "a", now: now).map(\.id) == ["needs new", "needs old", "working"])
    #expect(hostNowSessions([row("idle")], host: "a", now: now).isEmpty)
}

@Test func aHostsLimitsSayEachAccountsMetersAndWhenTheyComeBack() throws {
    let at = Int(now.timeIntervalSince1970 * 1000)
    let json = """
    [{"account":"claude-work","provider":"claude","status":"ok","planType":"team","windows":[
        {"id":"a","label":"5h","usedPercent":91,"resetsAt":\(at + 8_040_000)},{"id":"b","label":"Weekly","usedPercent":63,"resetsAt":\(at + 3 * 86_400_000)},
        {"id":"c","label":"Opus weekly","group":"model_scoped","usedPercent":100,"resetsAt":\(at + 1000)}]},
     {"account":"agy","provider":"agy","status":"signed_out","windows":[]},
     {"account":"local","provider":"local","status":"ok","windows":[]}]
    """
    let quotas = try JSONDecoder().decode([UsageQuota].self, from: Data(json.utf8))
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC")!
    let limits = hostLimits(quotas, now: at, calendar: calendar, bundle: english.bundle, locale: english.locale)
    #expect(limits.map(\.name) == ["Claude-work", "Antigravity"])
    #expect(limits[0].plan == "Team")
    #expect(limits[0].meters.map(\.kind) == [.fiveHour, .weekly])
    // 1_800_000_000 is a Friday
    #expect(limits[0].summary == "Resets 2h 14m · Mon")
    #expect(limits[1].meters.isEmpty && limits[1].summary == "Signed out" && limits[1].plan == nil)
}

@Test(arguments: [("ws://100.64.0.2:47770", HostNetwork.tailscale), ("ws://mac.tail1.ts.net:47770", .tailscale), ("ws://127.0.0.1:47770", .thisDevice), ("wss://example.com", .tls)])
func aHostIsReachedByWhatItsAddressSays(address: String, over: HostNetwork) {
    #expect(HostNetwork(URL(string: address)!) == over)
}

@Test(arguments: [("100.64.0.2", "100.64.0.2"), ("mac.tail1.ts.net:9000", "mac.tail1.ts.net:9000"), ("wss://example.com", "wss://example.com"), ("[fd7a:115c:a1e0::1]", "[fd7a:115c:a1e0::1]")])
func theAddressAPersonEditsReadsAsTheSameURL(typed: String, shown: String) throws {
    let url = try serverURL(typed).get()
    let record = ServerRecord(name: "n", url: url)
    #expect(record.editableAddress == shown)
    #expect(serverURL(record.editableAddress) == .success(url))
}

@Test func theEditSheetSavesOnlyAChangeThatReadsAndKeepsTheTokenLeftEmpty() throws {
    let tokens = MemoryTokenStore()
    let registry = ServerRegistry(file: StateFile(fileURL: nil, label: "servers"), tokens: tokens)
    let record = try registry.add(name: "Studio", address: "100.64.0.2", token: "kept")
    var draft = RemoteHostDraft(record)
    #expect(draft.canSave(over: record) == false)
    draft.address = "not a host"
    #expect(draft.canSave(over: record) == false && draft.addressProblem == .urlInvalid)
    draft.address = "home.local"
    #expect(draft.addressProblem == .urlInsecure)
    (draft.address, draft.name, draft.color, draft.shown) = ("100.64.0.3", "", .teal, false)
    #expect(draft.canSave(over: record))
    try draft.save(over: record, registry: registry)
    guard case .remote(let kept)? = registry.choices.last else { Issue.record("no server"); return }
    #expect(kept.name == "100.64.0.3" && kept.url.absoluteString == "ws://100.64.0.3:47770" && kept.color == .teal && kept.hidden)
    #expect(tokens.token(for: record.id) == "kept")
}
