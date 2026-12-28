import Foundation
import Testing
@testable import CarrierCore

// The first screen of the Providers page: which accounts need someone, what a provider says of its accounts, the usage of each account and the
// filter, from the golden `providers` and `usage` replies and a clock inside the fixture's day.

private let fixtures = testPaths().fixtures
private let now = 1_794_700_800_000

private func page() throws -> ProvidersPage {
    let reply = try JSONDecoder().decode(HostProviders.self, from: Data(contentsOf: fixtures.appendingPathComponent("chat-providers.json")))
    return providersPage(reply)
}

private func quotas() throws -> [UsageQuota] {
    try JSONDecoder().decode(UsageSnapshot.self, from: Data(contentsOf: fixtures.appendingPathComponent("chat-usage.json"))).quotas
}

private func quota(_ account: String, five: Double, provider: String = "claude") -> UsageQuota {
    let json = #"{"account":"\#(account)","provider":"\#(provider)","status":"ok","windows":[{"id":"a","label":"5h","usedPercent":\#(five)},{"id":"b","label":"Weekly","usedPercent":10}]}"#
    return try! JSONDecoder().decode(UsageQuota.self, from: Data(json.utf8))
}

@Test func aCodexFreeAccountHasOnlyAMonthlyWindowAndItIsMetered() throws {
    let json = #"{"account":"codex-free","provider":"codex","status":"ok","windows":[{"id":"codex:primary","label":"30d","usedPercent":100,"resetsAt":\#(now + 3_600_000)}]}"#
    let free = try JSONDecoder().decode(UsageQuota.self, from: Data(json.utf8))
    let usage = try #require(accountUsage("codex-free", in: [free], now: now, bundle: english.bundle, locale: english.locale))
    #expect(usage.five == nil && usage.weekly == nil && usage.monthly?.used == 1 && usage.reset == "Resets in 1h 00m" && usage.resets == [.monthly: "Resets in 1h 00m"])
}

@Test func moreThanOneAccountOfAProviderCountsAndAHealthyProviderIsAllSignedIn() throws {
    // both accounts of Claude sign in and one is at 94 %: the provider says one, and the list names that account
    let text = try String(contentsOf: fixtures.appendingPathComponent("chat-providers.json"), encoding: .utf8).replacingOccurrences(of: "\"signedOut\"", with: "\"ready\"")
    let reply = try JSONDecoder().decode(HostProviders.self, from: Data(text.utf8))
    let directory = providersDirectory(providersPage(reply), quotas: [quota("claude", five: 94), quota("claude-work", five: 12)], now: now, bundle: english.bundle, locale: english.locale)
    #expect(directory.attention.map(\.id) == ["claude/claude"] && directory.attention.first?.reason == .nearLimit)
    #expect(directory.providers.first { $0.id == "claude" }?.summary == "1 account needs attention")
    let calm = providersDirectory(providersPage(reply), quotas: [quota("claude", five: 10), quota("claude-work", five: 12)], now: now, bundle: english.bundle, locale: english.locale)
    #expect(calm.attention.isEmpty && calm.providers.first { $0.id == "claude" }?.summary == "All signed in" && calm.providers.first { $0.id == "claude" }?.mark == .ok)
}

@Test func theFilterKeepsWhatHasTheWordInAProviderAnAccountOrAServer() throws {
    let all = try providersDirectory(page(), quotas: quotas(), now: now, bundle: english.bundle, locale: english.locale)
    #expect(providersDirectory(try page(), quotas: try quotas(), filter: "  ", now: now, bundle: english.bundle, locale: english.locale) == all)
    // an account's name finds its provider, and the account on the list of those that need someone
    let work = providersDirectory(try page(), quotas: try quotas(), filter: "WORK", now: now, bundle: english.bundle, locale: english.locale)
    #expect(work.providers.map(\.id) == ["claude"] && work.attention.map(\.id) == ["claude/claude-work"] && work.servers.isEmpty)
    #expect(providersDirectory(try page(), quotas: try quotas(), filter: "ollama", now: now, bundle: english.bundle, locale: english.locale).servers.map(\.id) == ["ollama"])
    #expect(providersDirectory(try page(), quotas: try quotas(), filter: "zzz", now: now, bundle: english.bundle, locale: english.locale).isEmpty)
}

@Test func theSearchCanOpenEveryProviderAccountAndServerOfThisMac() throws {
    let entries = providersSearchEntries(try page(), bundle: english.bundle, locale: english.locale)
    let account = try #require(entries.first { $0.title == "Work" })
    #expect(account.page == .providers && account.path == ["claude", "claude-work"] && account.detail == "Account of Claude Code · claude-work")
    #expect(entries.first { $0.title == "Ollama" }?.path == ["ollama"] && entries.first { $0.title == "Claude Code" }?.path == ["claude"])
    #expect(settingsResults("work", in: entries).first?.path == ["claude", "claude-work"])
}

@Test func aProviderNotOnThisMacSaysSoEvenWithAccountsInTheFile() throws {
    // the file names accounts, the host finds no binary: the list says what the provider's own screen says
    let text = try String(contentsOf: fixtures.appendingPathComponent("chat-providers.json"), encoding: .utf8).replacingOccurrences(of: "\"found\": true", with: "\"found\": false")
    let missing = providersPage(try JSONDecoder().decode(HostProviders.self, from: Data(text.utf8)))
    let directory = providersDirectory(missing, quotas: [], now: now, bundle: english.bundle, locale: english.locale)
    let claude = try #require(directory.providers.first { $0.id == "claude" })
    #expect(claude.accounts == 2 && claude.summary == "Not installed" && claude.mark == .off)
    // its accounts are not asked for either (there is nothing to sign in to), and the search says what the list says
    #expect(directory.attention.isEmpty)
    #expect(providersSearchEntries(missing, bundle: english.bundle, locale: english.locale).first { $0.title == "Claude Code" }?.detail == "Not installed")
}

