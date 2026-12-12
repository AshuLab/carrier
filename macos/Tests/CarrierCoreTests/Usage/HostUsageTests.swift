import Foundation
import Testing
@testable import CarrierCore

// The context button of a session reads the usage of the session's own host (docs/adr/server/0080): each host connection keeps its own `UsageStore`, and a host that does not answer or has nothing for the
// account says so by its name and never shows another host's numbers.

private func quota(_ account: String, five: Int) -> String {
    #"{"account":"\#(account)","provider":"claude","status":"ok","windows":[{"id":"five_hour","label":"5h","usedPercent":\#(five)}]}"#
}

private func registry() -> ServerRegistry {
    let scratch = NSTemporaryDirectory() + "carrier-usage-hosts-\(UUID().uuidString)"
    return ServerRegistry(
        file: StateFile(fileURL: URL(fileURLWithPath: scratch + "/servers.json"), label: "servers"), tokens: MemoryTokenStore(), places: { CarrierPlaces(folder: "/tmp/cc-host-usage") })
}

/// What the ring of a session on `account` shows from `store`, and what its popover says when it has no meters (`host` is the session's host when it is not This Mac).
@MainActor private func ring(_ store: UsageStore, account: String, host: String?) -> (five: Double?, words: String) {
    let usage = accountUsage(account, in: store.quotas, now: 0, bundle: english.bundle, locale: english.locale)
    let words = contextLimitsWords(
        account: account, quotas: store.quotas, failed: store.error != nil, checking: store.isLoading || store.snapshot == nil, host: host, bundle: english.bundle, locale: english.locale)
    return (usage?.five?.used, words)
}

@MainActor @Test func eachHostHasItsOwnUsageAndTwoSessionsOnTheSameAccountNameShowTheirOwnHostsNumbers() async throws {
    let one = try RemoteHostServer(.serving(version: "0.27.0")), two = try RemoteHostServer(.serving(version: "0.27.0"))
    defer { [one, two].forEach { $0.stop() } }
    one.setUsage(quotas: "[\(quota("claude", five: 20))]")
    two.setUsage(quotas: "[\(quota("claude", five: 90))]")
    let registry = registry()
    let hosts = HostConnections(registry: registry, links: { SessionsLink.link(for: $0) })
    let (a, b) = (try registry.add(name: "One", address: one.url, token: ""), try registry.add(name: "Two", address: two.url, token: ""))
    let (first, second) = (try #require(hosts.connection(for: a.id.uuidString)), try #require(hosts.connection(for: b.id.uuidString)))
    #expect(first.usage !== second.usage && first.usage !== hosts.thisMac.usage && second.usage !== hosts.thisMac.usage)
    await first.usage.load()
    await second.usage.load()
    // the same account name on two hosts: the ring of each session is its host's
    #expect(ring(first.usage, account: "claude", host: "One").five == 0.2)
    #expect(ring(second.usage, account: "claude", host: "Two").five == 0.9)
    // nothing was asked of This Mac, so its store has nothing of the others
    #expect(hosts.thisMac.usage.snapshot == nil && hosts.thisMac.usage.quotas.isEmpty)
}

@MainActor @Test func aHostWithoutLimitsForTheSessionsAccountSaysSoByItsName() async throws {
    let server = try RemoteHostServer(.serving(version: "0.27.0"))
    defer { server.stop() }
    server.setUsage(quotas: "[\(quota("claude", five: 20))]")
    let registry = registry()
    let hosts = HostConnections(registry: registry, links: { SessionsLink.link(for: $0) })
    let host = try #require(hosts.connection(for: try registry.add(name: "Build box", address: server.url, token: "").id.uuidString))
    // before the first answer it is still being checked
    #expect(ring(host.usage, account: "gemini", host: "Build box").words == "Checking the limits…")
    await host.usage.load()
    let ring = ring(host.usage, account: "gemini", host: "Build box")
    #expect(ring.five == nil && ring.words == "Build box has no limits to show for this account.")
}

@MainActor @Test func aHostThatDoesNotAnswerSaysItCouldNotBeReadByItsNameAndKeepsNoOtherHostsNumbers() async throws {
    let server = try RemoteHostServer(.serving(version: "0.27.0"))
    let url = server.url
    server.stop()
    let registry = registry()
    let hosts = HostConnections(registry: registry, links: { SessionsLink.link(for: $0) })
    let host = try #require(hosts.connection(for: try registry.add(name: "Build box", address: url, token: "").id.uuidString))
    await host.usage.load()
    #expect(host.usage.error != nil)
    let ring = ring(host.usage, account: "claude", host: "Build box")
    #expect(ring.five == nil && ring.words == "The limits of Build box could not be read.")
}

@Test func thisMacsWordsAreTheOnesTheButtonAlwaysHadAndOnlyAnotherHostIsNamed() {
    let none = contextLimitsWords(account: "claude", quotas: [], failed: false, checking: false, bundle: english.bundle, locale: english.locale)
    #expect(none == Copy.usageLimitsNone(bundle: english.bundle, locale: english.locale) && none == "No limits to show for this account.")
    #expect(contextLimitsWords(account: "claude", quotas: [], failed: true, checking: false, bundle: english.bundle, locale: english.locale) == "The limits could not be read. Open Usage to see why.")
    #expect(contextLimitsWords(account: "claude", quotas: [], failed: true, checking: false, host: "Mac Studio", bundle: spanish.bundle, locale: spanish.locale) == "No se pudieron leer los límites de Mac Studio.")
    #expect(contextLimitsWords(account: "claude", quotas: [], failed: false, checking: false, host: "Mac Studio", bundle: spanish.bundle, locale: spanish.locale) == "Mac Studio no tiene límites que mostrar para esta cuenta.")
}

@MainActor @Test func aHostWithANewAddressForgetsWhatTheOldOneSaid() async throws {
    let old = try RemoteHostServer(.serving(version: "0.27.0")), new = try RemoteHostServer(.serving(version: "0.27.0"))
    defer { [old, new].forEach { $0.stop() } }
    old.setUsage(quotas: "[\(quota("claude", five: 20))]")
    let registry = registry()
    let hosts = HostConnections(registry: registry, links: { SessionsLink.link(for: $0) })
    let record = try registry.add(name: "Casa", address: old.url, token: "")
    let host = try #require(hosts.connection(for: record.id.uuidString))
    await host.usage.load()
    #expect(ring(host.usage, account: "claude", host: "Casa").five == 0.2)
    _ = try registry.update(record, name: "Casa", address: new.url, token: "t0ken", icon: .cloud)
    #expect(host.usage.snapshot == nil && host.usage.quotas.isEmpty && host.usage.loadedAt == nil)
}
