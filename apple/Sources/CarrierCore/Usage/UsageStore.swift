import Foundation
import Observation

/// The Usage page's state: the last `usage` answer, the filters it was asked with and which providers are unfolded. Asked of a host that lists
/// `usage`; an older one is told apart from one that does not answer, so the page can say what to do.
@MainActor @Observable public final class UsageStore {
    public private(set) var snapshot: UsageSnapshot?
    /// The live quotas of every provider: the list on the page does not shrink to the provider the person filtered the consumption by.
    public private(set) var quotas: [UsageQuota] = []
    /// The first answer is on its way: there is nothing to show yet.
    public private(set) var isLoading = false
    /// An answer is on its way and the last one stays on the page.
    public private(set) var isRefreshing = false
    /// Why the last ask did not answer, in words; nil when it did. The last snapshot, if any, stays.
    public private(set) var error: Refusal?
    /// When the last ask was answered; nil before the first one (an ask that failed does not set it).
    public private(set) var loadedAt: Date?

    // The filters are the person's; changing one is followed by `load`. The metric only changes what the page draws.
    public var metric = UsageMetric.tokens
    public var days = 30
    public var providerFilter = UsageProviderFilter.all
    /// One account of `providers.json` (a click on its row in a drawer); never on together with `providerFilter`.
    public var accountFilter: String?
    public var sourceFilter = UsageSourceFilter.all
    public var searchText = ""
    /// The providers whose accounts are shown under their row.
    public var expandedProviders: Set<String> = []

    @ObservationIgnored private let host: SessionsHost
    /// Counts the asks, so an answer to a filter that has since changed does not replace a newer one.
    @ObservationIgnored private var asked = 0

    public init(host: SessionsHost) { self.host = host }

    /// The host has another address: what it answered before was another machine's, so it is dropped and an ask still on its way is ignored.
    func forget() {
        asked += 1
        snapshot = nil
        quotas = []
        error = nil
        loadedAt = nil
        isLoading = false
        isRefreshing = false
    }

    /// Any of the filters that narrow the history is on, so an empty chart can say it is the filters and offer to clear them.
    public var hasActiveFilters: Bool { providerFilter != .all || accountFilter != nil || sourceFilter != .all || searchText.trimmingCharacters(in: .whitespaces).isEmpty == false }

    /// Puts provider, source and search back to all. The caller asks again with `load`.
    public func clearFilters() {
        providerFilter = .all
        accountFilter = nil
        sourceFilter = .all
        searchText = ""
    }

    /// A click on a provider's row: filters by it, or by all again when it already is the filter. The caller asks again with `load`.
    public func toggleFilter(_ provider: UsageProviderFilter) {
        providerFilter = providerFilter.toggled(provider)
        accountFilter = nil
    }

    /// A click on an account's row in a drawer: filters by it, or by all again when it already is the filter. The local servers have no
    /// account of `providers.json`, so their row filters by the provider `local`. The caller asks again with `load`.
    public func toggleAccount(_ account: String, provider: String) {
        guard provider != UsageProviderFilter.local.rawValue else { return toggleFilter(.local) }
        accountFilter = accountFilter == account ? nil : account
        providerFilter = .all
    }

    /// The account filter's name for its chip: the account's display name when the host gave one.
    public var accountFilterTitle: String? {
        accountFilter.map { account in quotas.first { $0.account == account }?.displayName ?? account }
    }

    public func toggleProvider(_ provider: String) {
        if expandedProviders.remove(provider) == nil { expandedProviders.insert(provider) }
    }

    /// Asks the host with the filters as they are; `refresh` skips the quotas it kept for a minute.
    public func load(refresh: Bool = false) async {
        asked += 1
        let mine = asked
        if snapshot == nil { isLoading = true } else { isRefreshing = true }
        defer { if mine == asked { isLoading = false; isRefreshing = false } }
        var query = UsageQuery(refresh: refresh, days: days, provider: providerFilter, source: sourceFilter, search: searchText, account: accountFilter)
        do {
            // the host filters the quotas by provider and account too: with one on, the quotas of all are asked apart (the refresh goes with them)
            var all: [UsageQuota]?
            if providerFilter != .all || accountFilter != nil {
                all = try await host.usage(UsageQuery(refresh: refresh, days: 7)).quotas
                query.refresh = false
            }
            let reply = try await host.usage(query)
            if mine == asked {
                snapshot = reply
                quotas = all ?? reply.quotas
                error = nil
                loadedAt = Date()
            }
        } catch {
            if mine == asked { self.error = ConversationModel.refusal(error) }
        }
    }

    /// Asks only when the last answer is older than `seconds`: the host keeps the quotas for a minute, so a sooner ask would read its history again to be
    /// told the same numbers. For what asks often (the ring beside a conversation's microphone), not for the Usage page's own refresh.
    public func loadUnlessRecent(within seconds: TimeInterval = 60, now: Date = Date()) async {
        if let loadedAt, now.timeIntervalSince(loadedAt) < seconds { return }
        await load()
    }

    /// Prices a model by the person's rule and asks again, so the cost on the page follows. Returns why it did not, in words; nil when it did.
    public func override(_ override: UsageOverride, bundle: Bundle? = nil, locale: Locale = .current) async -> String? {
        do {
            try await host.usageOverride(override)
        } catch {
            return ConversationModel.refusal(error).shown(bundle: bundle, locale: locale)
        }
        await load()
        return nil
    }
}
