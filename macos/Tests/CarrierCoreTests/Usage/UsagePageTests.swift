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

@Test func theHatchedBandIsTheUseThatTheEarliestResetGivesBack() throws {
    // two accounts at 40 % and 80 %: the first resets sooner, so a fifth of the track is its use, hatched; the rest stays
    let shape = meterShape([window(40, resetsAt: now + 1000), window(80, resetsAt: now + 9000)])
    #expect(abs(shape.hatched - 0.2) < 1e-9 && abs(shape.solid - 0.4) < 1e-9)
    // no time known (only the provider's words): nothing refills in the preview
    #expect(meterShape([window(50)]) == MeterShape(solid: 0.5))
    // one window with a time: all of its use is the preview
    #expect(meterShape([window(42, resetsAt: now + 1)]) == MeterShape(hatched: 0.42))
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

@Test func theListHasTheFourProvidersInOrderAndPoolsTheirMeters() throws {
    let providers = usageProviders(try snapshot().quotas, now: now, bundle: english.bundle, locale: english.locale)
    #expect(providers.map(\.title) == ["Claude", "Codex", "Antigravity", "Local Servers"])
    let claude = providers[0]
    // the 5h and Weekly of the signed-in account only: the signed-out one has none, and the Opus window is a row of the drawer
    #expect(claude.meters.map(\.kind) == [.fiveHour, .weekly] && claude.meters[0].shape == MeterShape(hatched: 0.42))
    #expect(claude.earliestReset == "Resets in 3h 00m" && claude.accounts.count == 2 && claude.subtitle == "2 accounts · signed out")
    #expect(claude.mark == .failure && claude.stale == false)
    // all three Antigravity pools are pooled: 5h is (10 + 55 + 0) / 3
    let agy = providers[2]
    #expect(abs(agy.meters[0].shape.used - 65.0 / 300) < 1e-9 && agy.mark == .ok)
    #expect(providers[3].meters.isEmpty && providers[3].subtitle == "1 of 2 running")
}

@Test func aStaleProviderIsMarkedAndKeepsItsNumbers() throws {
    let codex = usageProviders(try snapshot().quotas, now: now, bundle: english.bundle, locale: english.locale)[1]
    #expect(codex.stale && codex.mark == .warning && codex.subtitle == "Rate limited")
    // the Spark window has its own row: the main 5h is the primary one only
    #expect(codex.meters[0].shape.used == 0.87)
    #expect(codex.accounts[0].note == "Codex is rate limiting the check; these are the last known numbers.")
}

@Test func claudesDrawerHasEveryWindowItsSpendAndASignInForASignedOutAccount() throws {
    let accounts = usageProviders(try snapshot().quotas, now: now, bundle: english.bundle, locale: english.locale)[0].accounts
    let personal = accounts[0]
    #expect(personal.title == "Personal" && personal.status == "Max plan" && personal.note == nil && personal.canSignIn == false)
    #expect(personal.lines.map(\.title) == ["5h", "Weekly", "By model", "Opus weekly", "Extra usage"])
    #expect(personal.lines[1].value == "62%" && personal.lines[4].value == "$12.40 of $50.00 a month")
    let work = accounts[1]
    #expect(work.status == "Signed out" && work.mark == .failure && work.canSignIn && work.lines.isEmpty && work.note == "Not signed in. Run claude and sign in.")
}

@Test func codexDrawerHasItsLimitsCreditsAndResetCredits() throws {
    let codex = usageProviders(try snapshot().quotas, now: now, bundle: english.bundle, locale: english.locale)[1].accounts[0]
    #expect(codex.status == "Rate limited")
    #expect(codex.lines.map(\.title) == ["5h", "Weekly", "Other limits", "Spark 5h", "Credits", "Reset credits"])
    #expect(codex.lines[3].reset == "in 3 hours" && codex.lines[4].value == "12.50" && codex.lines[5].value == "1 available")
}

@Test func antigravityDrawerHasAllItsPoolsAndTheCreditsNotice() throws {
    let lines = usageProviders(try snapshot().quotas, now: now, bundle: english.bundle, locale: english.locale)[2].accounts[0].lines
    #expect(lines.filter(\.heading).map(\.title) == ["Gemini Models", "Claude and GPT models", "Gemini 4 Argon"])
    #expect(lines.filter { $0.shape != nil }.count == 6 && lines.last?.title == "AI credits: Unavailable via native CLI")
}

@Test func antigravityPoolsListTheShortWindowFirst() throws {
    let json = #"{"summary":{},"quotas":[{"account":"a","provider":"agy","status":"ok","windows":[{"id":"w","label":"Gemini models · Weekly","group":"Gemini models","usedPercent":9},{"id":"f","label":"Gemini models · 5h","group":"Gemini models","usedPercent":33}]}]}"#
    let quotas = try JSONDecoder().decode(UsageSnapshot.self, from: Data(json.utf8)).quotas
    let lines = usageProviders(quotas, now: now, bundle: english.bundle, locale: english.locale)[0].accounts[0].lines
    #expect(lines.filter { $0.shape != nil }.map(\.title) == ["5h", "Weekly"])
}

@Test func localDrawerHasTheServersTheirModelsAndTheCost() throws {
    let lines = usageProviders(try snapshot().quotas, now: now, bundle: english.bundle, locale: english.locale)[3].accounts[0].lines
    #expect(lines.map(\.title) == ["LM Studio", "Ollama", "$0 local compute"])
    #expect(lines[0].value == "Not running" && lines[1].value == "Ready" && lines[1].detail == "localhost:11434 · Loaded: qwen3:8b, llama3.2:3b")
}

@Test func anUnknownProviderAndAHostWithNoQuotasGiveNoRows() throws {
    #expect(usageProviders([], now: now, bundle: english.bundle, locale: english.locale).isEmpty)
    let odd = try JSONDecoder().decode(UsageSnapshot.self, from: Data(#"{"summary":{},"quotas":[{"account":"x","provider":"newcomer","status":"ok"}]}"#.utf8))
    #expect(usageProviders(odd.quotas, now: now, bundle: english.bundle, locale: english.locale).isEmpty)
}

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

@MainActor @Test func theListKeepsEveryProviderWhileTheFilterNarrowsTheHistory() async throws {
    let host = try host()
    let store = UsageStore(host: host)
    store.toggleFilter(.codex)
    await store.load()
    #expect(store.quotas.count == 5 && host.queries.map(\.provider) == [.all, .codex])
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

@Test func aQuotaErrorOfAChatTurnIsOnlyOneThatAppearedAfterTheLoad() {
    let before: [FeedRow] = [.user(id: "e1", text: "hi")]
    let after = before + [.error(id: "e2", text: "You've hit your session limit · resets 12:40pm")]
    #expect(quotaErrorAppeared(from: before, to: after))
    #expect(quotaErrorAppeared(from: [], to: after) == false)
    #expect(quotaErrorAppeared(from: after, to: after) == false)
    #expect(quotaErrorAppeared(from: before, to: before + [.error(id: "e2", text: "The Claude process ended")]) == false)
}

// MARK: triggers

/// Waits for what a task that nobody holds is to do.
@MainActor private func until(_ done: () -> Bool) async {
    for _ in 0..<400 where done() == false { try? await Task.sleep(for: .milliseconds(5)) }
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

@Test func severalAccountsAreCountedAndTheOneThatNeedsALookIsNamed() throws {
    func accounts(_ other: String) throws -> String {
        let quotas = [#"{"account":"a","provider":"codex","status":"ok"}"#, #"{"account":"b","provider":"codex","status":"\#(other)"}"#]
            .map { try! JSONDecoder().decode(UsageQuota.self, from: Data($0.utf8)) }
        return usageProviders(quotas, now: now, bundle: english.bundle, locale: english.locale)[0].subtitle
    }
    #expect(try accounts("ok") == "2 accounts" && accounts("signed_out") == "2 accounts · signed out")
    #expect(Copy.usageAccounts(count: 1, bundle: english.bundle, locale: english.locale) == "1 account")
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

@Test func aLocalServerIsReadyOrNotAndSaysWhichModelsItHas() throws {
    let lines = try provider(#"{"account":"local","provider":"local","status":"ok","servers":[{"kind":"ollama","running":true},{"kind":"lmstudio","running":false}]}"#)
    #expect(lines.accounts[0].title == "Local servers" && lines.title == "Local Servers")
    let rows = lines.accounts[0].lines
    #expect(rows.map(\.ready) == [true, false, false] && rows[0].detail == "localhost:11434 · No model loaded" && rows[1].value == "Not running")
}

@Test func windowsAreNamedInEnglish() {
    #expect([QuotaKind.fiveHour, .weekly, .monthly].map { $0.title(bundle: english.bundle, locale: english.locale) } == ["5h", "Weekly", "Monthly"])
}
