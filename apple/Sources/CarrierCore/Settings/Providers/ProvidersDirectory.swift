import Foundation

// What the first screen of the Providers page lists: the accounts that need someone, the providers (each with how many accounts it has) and the
// local servers, narrowed by what the person typed. Usage and sign-in belong to an account, never to its provider: a provider only counts its
// accounts, so nothing here pools a number. Everything the view says is decided here, from the page, the quotas and a clock, so it can be tested.

/// The share of the 5h window from which an account counts as near its limit (the Usage page's orange).
public let nearLimitShare = 0.9

/// What the quotas say of one account.
public struct AccountUsage: Equatable {
    public var five: MeterShape?
    public var weekly: MeterShape?
    /// Codex's free plan has only this one, of 30 days.
    public var monthly: MeterShape?
    /// `Resets in 2h 14m`, or the provider's own words; nil when the time has passed or there is none.
    public var reset: String?
    /// The numbers are the last known ones: a later probe was refused.
    public var stale: Bool
    /// The same words for each window that has them.
    public var resets: [QuotaKind: String] = [:]

    public var nearLimit: Bool { (five?.used ?? 0) >= nearLimitShare }
}

/// The 5h, Weekly and Monthly meters of the account named `account` in `providers.json`, from the host's quotas (`now` in milliseconds). Nil when the
/// quotas have nothing for it: signed out, not checked, or a provider with no such window. A window that is neither (Claude's `7d Opus`) is left
/// to the Usage page.
public func accountUsage(_ account: String, in quotas: [UsageQuota], now: Int, bundle: Bundle? = nil, locale: Locale = .current) -> AccountUsage? {
    guard let quota = quotas.first(where: { $0.account == account }), quota.status == .ok || quota.stale else { return nil }
    // the windows the Usage page pools: a model's or a limit's own window (Claude's `7d Opus`, Codex's Spark) is not one, and Antigravity's pools all are
    let main = quota.windows.filter { ($0.group == nil || quota.provider == "agy") && $0.group != "model_scoped" }
    let fives = main.filter { quotaKind($0) == .fiveHour }
    let weeks = main.filter { quotaKind($0) == .weekly }
    let months = main.filter { quotaKind($0) == .monthly }
    guard fives.isEmpty == false || weeks.isEmpty == false || months.isEmpty == false else { return nil }
    func reset(_ timed: [UsageWindow]) -> String? {
        // the soonest reset still ahead (a pool whose reset has passed does not hide the countdown of another), or the provider's words when none has a time
        let next = timed.filter { ($0.resetsAt ?? 0) > now }.min { ($0.resetsAt ?? 0) < ($1.resetsAt ?? 0) } ?? timed.first { $0.resetsAt == nil }
        return next.flatMap { resetText(resetsAt: $0.resetsAt, label: $0.resetLabel, now: now, bundle: bundle, locale: locale) }
    }
    return AccountUsage(
        five: fives.isEmpty ? nil : meterShape(fives), weekly: weeks.isEmpty ? nil : meterShape(weeks),
        monthly: months.isEmpty ? nil : meterShape(months),
        reset: reset(fives.isEmpty ? (weeks.isEmpty ? months : weeks) : fives), stale: quota.stale,
        resets: [.fiveHour: reset(fives), .weekly: reset(weeks), .monthly: reset(months)].compactMapValues(\.self)
    )
}

/// Why an account is on the list of those that need someone.
public enum AttentionReason: Equatable { case signedOut, nearLimit }

public func attentionReason(_ account: ProviderAccount, usage: AccountUsage?) -> AttentionReason? {
    if account.state == .signedOut { return .signedOut }
    if usage?.nearLimit == true { return .nearLimit }
    return nil
}

/// An account that needs someone, with the provider it is of.
public struct DirectoryAccount: Equatable, Identifiable {
    public let tool: String
    public let toolTitle: String
    public let icon: String
    public let account: ProviderAccount
    public let usage: AccountUsage?
    public let reason: AttentionReason
    public var id: String { tool + "/" + account.name }
}

/// A provider as its row says it: how many accounts it has and whether any needs someone.
public struct DirectoryProvider: Equatable, Identifiable {
    public enum Mark: Equatable { case ok, attention, off }

    public let tool: ProviderTool
    public let summary: String
    public let mark: Mark
    public var id: String { tool.id }
    public var accounts: Int { tool.accounts.count }
}

public struct ProvidersDirectory: Equatable {
    public let attention: [DirectoryAccount]
    public let providers: [DirectoryProvider]
    public let servers: [ProviderServer]
    /// The agents that are not on this Mac and match the filter.
    public let others: [ProviderTool]

    public var isEmpty: Bool { attention.isEmpty && providers.isEmpty && servers.isEmpty && others.isEmpty }
}

/// `1 account needs attention`, `All signed in`, or the provider's own state when it has no account.
private func providerSummary(_ tool: ProviderTool, attention: Int, bundle: Bundle?, locale: Locale) -> (String, DirectoryProvider.Mark) {
    // not on this Mac is what its screen says too, even with accounts in the file
    guard tool.accounts.isEmpty == false, tool.status != .missing else { return (tool.status.text(bundle: bundle, locale: locale), .off) }
    if attention > 0 { return (Copy.providersNeedAttention(count: attention, bundle: bundle, locale: locale), .attention) }
    if tool.accounts.allSatisfy({ $0.state == .ready }) { return (Copy.providersAllSignedIn(bundle: bundle, locale: locale), .ok) }
    return (Copy.providersStatus(which: .unknown, bundle: bundle, locale: locale), .off)
}

/// The first screen of the page. `filter` keeps a provider, an account or a server whose name has it (case ignored); the accounts that need
/// someone come first, in the order of their providers.
public func providersDirectory(
    _ page: ProvidersPage, quotas: [UsageQuota], filter: String = "", now: Int, bundle: Bundle? = nil, locale: Locale = .current
) -> ProvidersDirectory {
    let text = filter.trimmingCharacters(in: .whitespaces).lowercased()
    func matches(_ words: [String]) -> Bool { text.isEmpty || words.contains { $0.lowercased().contains(text) } }
    var attention: [DirectoryAccount] = []
    var providers: [DirectoryProvider] = []
    for tool in page.tools {
        let usages = tool.accounts.map { ($0, accountUsage($0.name, in: quotas, now: now, bundle: bundle, locale: locale)) }
        // a provider not on this Mac has nothing to sign in to: its screen shows no accounts, so none of them is asked for here
        let needing = tool.status == .missing ? [] : usages.compactMap { account, usage in attentionReason(account, usage: usage).map { (account, usage, $0) } }
        let toolMatches = matches([tool.title, tool.id])
        for (account, usage, reason) in needing where toolMatches || matches([account.name, account.title]) {
            attention.append(DirectoryAccount(tool: tool.id, toolTitle: tool.title, icon: tool.icon, account: account, usage: usage, reason: reason))
        }
        if toolMatches || tool.accounts.contains(where: { matches([$0.name, $0.title]) }) {
            let (summary, mark) = providerSummary(tool, attention: needing.count, bundle: bundle, locale: locale)
            providers.append(DirectoryProvider(tool: tool, summary: summary, mark: mark))
        }
    }
    return ProvidersDirectory(attention: attention, providers: providers, servers: page.servers.filter { matches([$0.title, $0.id]) }, others: page.others.filter { matches([$0.title, $0.id]) })
}

/// Every provider, account and server of this Mac as a place the Settings search can open (the static index cannot know them).
public func providersSearchEntries(_ page: ProvidersPage, bundle: Bundle? = nil, locale: Locale = .current) -> [SettingsEntry] {
    page.tools.flatMap { tool in
        [SettingsEntry(
            page: .providers, groupID: "ai-providers", group: Copy.providersGroupAI(bundle: bundle, locale: locale), rowID: tool.id, title: tool.title,
            detail: tool.accounts.isEmpty || tool.status == .missing
                ? tool.status.text(bundle: bundle, locale: locale) : Copy.providersAccountCount(count: tool.accounts.count, bundle: bundle, locale: locale),
            path: [tool.id]
        )]
            + tool.accounts.map {
                SettingsEntry(
                    page: .providers, groupID: tool.id, group: tool.title, rowID: $0.name, title: $0.title,
                    detail: Copy.providersAccountOf(tool: tool.title, bundle: bundle, locale: locale) + ($0.name == $0.title ? "" : " · \($0.name)"), path: [tool.id, $0.name]
                )
            }
    }
        + page.servers.map {
            SettingsEntry(
                page: .providers, groupID: "local-servers", group: Copy.providersGroupServers(bundle: bundle, locale: locale), rowID: $0.id, title: $0.title,
                detail: $0.status(bundle: bundle, locale: locale), path: [$0.id])
        }
}
