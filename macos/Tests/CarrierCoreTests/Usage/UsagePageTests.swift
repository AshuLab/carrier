import Foundation
import Testing
@testable import CarrierCore

// The pooled quota list of the Usage page: meter geometry, the rows of every drawer, the provider filter, the limit detection and the refresh triggers.

private let golden = testPaths().fixtures.appendingPathComponent("chat-usage.json")
private func snapshot() throws -> UsageSnapshot { try JSONDecoder().decode(UsageSnapshot.self, from: Data(contentsOf: golden)) }

/// Inside the fixture's day: the Claude 5h resets 10 800 s later.
private let now = 1_794_700_800_000

private func window(_ used: Double, resetsAt: Int? = nil, label: String = "5h", group: String? = nil) -> UsageWindow {
    var json = #"{"id":"w","label":"\#(label)","usedPercent":\#(used)"#
    if let resetsAt { json += #","resetsAt":\#(resetsAt)"# }
    if let group { json += #","group":"\#(group)""# }
    return try! JSONDecoder().decode(UsageWindow.self, from: Data((json + "}").utf8))
}

// MARK: geometry

@Test func aMeterIsClampedToItsTrack() throws {
    #expect(meterShape([window(150)]) == MeterShape(solid: 1))
    #expect(meterShape([window(-20)]) == MeterShape())
    #expect(meterShape([]) == MeterShape())
    let over = MeterShape(solid: 0.7, hatched: 0.9)
    #expect(over.solid == 0.7 && abs(over.hatched - 0.3) < 1e-9 && over.used <= 1)
}

@Test func windowsAreToldApartByTheirWords() throws {
    #expect(quotaKind(window(0, label: "5h")) == .fiveHour && quotaKind(window(0, label: "Gemini Models · Five Hour Limit Remaining")) == .fiveHour)
    #expect(quotaKind(window(0, label: "7d")) == .weekly && quotaKind(window(0, label: "Weekly Limit Remaining")) == .weekly)
    #expect(quotaKind(window(0, label: "7d Opus")) == nil)
    // Codex's free plan has one window of 30 days (43 200 minutes): it is a meter like the others
    #expect(quotaKind(window(100, label: "30d")) == .monthly)
}

@Test func aResetIsCountedDownOrSaidInTheProvidersWords() {
    #expect(resetText(resetsAt: now + 8_040_000, label: nil, now: now, bundle: english.bundle, locale: english.locale) == "Resets in 2h 14m")
    #expect(resetText(resetsAt: now - 1, label: "in 3 hours", now: now, bundle: english.bundle, locale: english.locale) == nil)
    #expect(resetText(resetsAt: nil, label: "in 3 hours", now: now, bundle: english.bundle, locale: english.locale) == "in 3 hours")
}

// MARK: rows

// MARK: filter

@MainActor @Test func aClickOnAProviderFiltersByItAndAnotherClickClearsIt() throws {
    let store = UsageStore(host: try host())
    store.toggleFilter(.codex)
    #expect(store.providerFilter == .codex)
    store.toggleFilter(.claude)
    #expect(store.providerFilter == .claude)
    store.toggleFilter(.claude)
    #expect(store.providerFilter == .all)
}

@MainActor @Test func aClickOnAnAccountFiltersTheWholeHistoryByItAndAnotherClickClearsIt() async throws {
    let host = try host()
    let store = UsageStore(host: host)
    store.toggleFilter(.claude)
    store.toggleAccount("claude-work", provider: "claude")
    // an account and a provider are never on together
    #expect(store.accountFilter == "claude-work" && store.providerFilter == .all && store.hasActiveFilters)
    await store.load()
    // the quotas of every account are asked apart, so the list keeps them all
    #expect(host.queries == [UsageQuery(days: 7), UsageQuery(days: 30, account: "claude-work")])
    #expect(store.quotas.count == 5)
    #expect(store.accountFilterTitle == "Work")
    store.toggleAccount("claude-work", provider: "claude")
    #expect(store.accountFilter == nil && store.hasActiveFilters == false)
}

@MainActor @Test func theLocalServersFilterByTheirProviderAndAProviderClickClearsTheAccount() throws {
    let store = UsageStore(host: try host())
    store.toggleAccount("claude", provider: "claude")
    store.toggleAccount("local", provider: "local")
    #expect(store.providerFilter == .local && store.accountFilter == nil)
    store.toggleAccount("codex", provider: "codex")
    store.toggleFilter(.agy)
    #expect(store.providerFilter == .agy && store.accountFilter == nil)
    store.toggleAccount("codex", provider: "codex")
    store.clearFilters()
    #expect(store.accountFilter == nil && store.providerFilter == .all)
}

// MARK: limit detection

private func state(_ kind: String?, status: String = "needs_human", issue: Int = 7) throws -> ConnectionState {
    let json = try String(contentsOf: testPaths().fixtures.appendingPathComponent("snapshot.json"), encoding: .utf8)
    var snapshot = try decodeSnapshot(Data(json.utf8))
    snapshot.epics = Array(snapshot.epics.prefix(1))
    snapshot.epics[0].issue = issue
    snapshot.epics[0].status = PanelEpic.Status(rawValue: status)!
    snapshot.epics[0].needsHumanKind = kind
    return .running(snapshot)
}

@Test func anEpicEnteringTheUsageLimitIsDetectedOnceAndOnlyAsAnEntry() throws {
    let running = try state(nil, status: "running")
    let limited = try state("usage_limit")
    #expect(usageLimitEntered(from: running, to: limited))
    #expect(usageLimitEntered(from: limited, to: limited) == false)
    #expect(usageLimitEntered(from: nil, to: limited) == false)
    #expect(usageLimitEntered(from: .stopped, to: limited) == false)
    #expect(usageLimitEntered(from: running, to: try state("review_limit")) == false)
    #expect(usageLimitEntered(from: limited, to: try state("usage_limit", issue: 8)))
}

// MARK: triggers

/// Waits for what a task that nobody holds is to do.
@MainActor private func until(_ done: () -> Bool) async {
    for _ in 0..<6000 where done() == false { try? await Task.sleep(for: .milliseconds(5)) }
}

private final class Ticks: @unchecked Sendable {
    var count = 0
    var open = 2
}

@MainActor @Test func appearingAsksOnceAndStartsTheTimerThatDisappearingCancels() async throws {
    let host = try host()
    let ticks = Ticks()
    let refresher = UsageRefresher(store: UsageStore(host: host)) { _ in
        ticks.count += 1
        // two minutes pass, then the third never does
        if ticks.count > ticks.open { try await Task.sleep(for: .seconds(3600)) }
    }
    #expect(refresher.isTimerRunning == false)
    refresher.appear()
    #expect(refresher.isTimerRunning && refresher.visible)
    await until { host.queries.count == 3 }
    #expect(host.queries.count == 3 && host.queries.allSatisfy { $0.refresh == false })
    refresher.disappear()
    #expect(refresher.isTimerRunning == false && refresher.visible == false)
    let asked = host.queries.count
    try await Task.sleep(for: .milliseconds(50))
    #expect(host.queries.count == asked)
}

@MainActor @Test func becomingActiveAsksOnlyWhileThePageIsOpenAndCheckAgainSkipsTheCache() async throws {
    let host = try host()
    let refresher = UsageRefresher(store: UsageStore(host: host)) { _ in try await Task.sleep(for: .seconds(3600)) }
    // the app becoming active is attention coming back: the page is not open, so nothing is asked
    #expect(refresher.setAttentive(false) == nil)
    #expect(refresher.setAttentive(true) == nil && host.queries.isEmpty)
    refresher.appear()
    refresher.setAttentive(false)
    await refresher.setAttentive(true)?.value
    await until { host.queries.count == 2 }
    #expect(host.queries.map(\.refresh) == [false, false])
    await refresher.checkAgain().value
    await refresher.limitHit().value
    #expect(host.queries.map(\.refresh) == [false, false, true, true])
    refresher.disappear()
}

@MainActor @Test func theMinuteTimerPausesWhileNobodyLooksAndAsksAgainWhenSomeoneDoes() async throws {
    let host = try host()
    let refresher = UsageRefresher(store: UsageStore(host: host)) { _ in try await Task.sleep(for: .seconds(3600)) }
    refresher.appear()
    await until { host.queries.count == 1 }
    // minimized, another Space, another app: no timer, no ask
    #expect(refresher.setAttentive(false) == nil && refresher.isTimerRunning == false && refresher.visible)
    await refresher.setAttentive(true)?.value
    #expect(refresher.isTimerRunning && host.queries.count == 2)
    // the same attention twice is no change
    #expect(refresher.setAttentive(true) == nil)
    refresher.disappear()
    refresher.setAttentive(false)
    #expect(refresher.setAttentive(true) == nil && refresher.isTimerRunning == false && host.queries.count == 2)
    // appearing while nobody looks waits for someone to
    refresher.setAttentive(false)
    refresher.appear()
    #expect(refresher.isTimerRunning == false)
    await refresher.setAttentive(true)?.value
    #expect(refresher.isTimerRunning && host.queries.count == 3)
    refresher.disappear()
}

// MARK: words of the drawers and the rows, in English

private func provider(_ json: String) throws -> UsageProviderRow {
    let quota = try JSONDecoder().decode(UsageQuota.self, from: Data(json.utf8))
    return try #require(usageProviders([quota], now: now, bundle: english.bundle, locale: english.locale).first)
}

@Test func everyStatusAQuotaCanHaveIsSaid() throws {
    func status(_ json: String) throws -> String { try provider(#"{"account":"x","provider":"claude",\#(json)}"#).accounts[0].status }
    #expect(try status(#""status":"ok""#) == "Ready" && status(#""status":"ok","stale":true"#) == "Last known numbers")
    #expect(try status(#""status":"ok","planType":"pro""#) == "Pro plan")
    #expect(try status(#""status":"signed_out""#) == "Signed out" && status(#""status":"missing""#) == "Not set up")
    #expect(try status(#""status":"unavailable""#) == "Unavailable" && status(#""status":"rate_limited""#) == "Rate limited")
    #expect(try status(#""status":"error""#) == "Check failed")
}

@Test func theExtraUsageAndTheCreditsOfADrawerSayOnOffAndWhatIsSpent() throws {
    func values(_ fields: String) throws -> [String?] {
        try provider(#"{"account":"x","provider":"codex","status":"ok",\#(fields)}"#).accounts[0].lines.map(\.value)
    }
    #expect(try values(#""extraUsage":{"isEnabled":false}"#) == ["Off"] && values(#""extraUsage":{"isEnabled":true}"#) == ["On"])
    #expect(try values(#""extraUsage":{"isEnabled":true,"usedCreditsUsd":3,"monthlyLimitUsd":1234.5}"#) == ["$3.00 of $1234.50 a month"])
    #expect(try values(#""credits":{"unlimited":true},"rateLimitResetCredits":{"availableCount":2}"#) == ["Unlimited", "2 available"])
    #expect(try values(#""credits":{"hasCredits":true}"#) == ["Available"] && values(#""credits":{"hasCredits":false}"#) == ["None"])
}

