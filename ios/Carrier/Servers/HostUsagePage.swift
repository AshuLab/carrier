import CarrierCore
import CarrierUI
import SwiftUI

/// A host's consumption, as the Mac's Usage page tells it (`UsageConsumptionView`): the range, the Cost / Tokens switch and the Provider and Source filters, the eight cards,
/// where the tokens go, the daily chart stacked by provider, the records and By model and By workspace. Every number and word is `CarrierCore`'s (`usageFigures`,
/// `usageTokenMix`, `usageBars`, `usageRecords`, `usageModelRows`, `usageWorkspaceRows`); this only lays them out for a phone. There is no search and no price form:
/// an unpriced model is told, not mapped. It has a `UsageStore` of its own, so what is chosen here does not move the query behind the host page's limits.
struct HostUsagePage: View {
    @State private var store: UsageStore
    private let connection: HostConnection
    private let servers: PhoneServers

    /// What the host is asked: a change of any of them asks again.
    private struct Ask: Hashable {
        var days: Int
        var provider: UsageProviderFilter
        var source: UsageSourceFilter
    }

    init(connection: HostConnection, servers: PhoneServers) {
        (self.connection, self.servers) = (connection, servers)
        let client = connection.client
        _store = State(initialValue: {
            let store = UsageStore(host: client)
            store.days = 7
            return store
        }())
    }

    var body: some View {
        @Bindable var store = store
        ThemedList {
            UsageControls(store: store)
            content
        }
        .listStyle(.insetGrouped)
        .listSectionSpacing(Tokens.Space.s16)
        .contentMargins(.top, Tokens.Space.s8, for: .scrollContent)
        // with nothing read and nothing to read it from, the page's own empty state says it
        .connectionCapsule(servers, only: connection.id, hidden: store.snapshot == nil && store.error != nil)
        .navigationTitle(Copy.phoneUsageTitle())
        .navigationBarTitleDisplayMode(.inline)
        .task(id: Ask(days: store.days, provider: store.providerFilter, source: store.sourceFilter)) { await store.load() }
        .refreshable { await store.load(refresh: true) }
    }

    private var offline: Bool { connection.downSince != nil }

    @ViewBuilder private var content: some View {
        if let error = store.error, store.snapshot == nil || (store.isRefreshing == false && offline == false) {
            state(EmptyStateView(icon: .warning, title: Copy.phoneUsageFailed(), line: error.shown(), action: (Copy.phoneTryAgain(), { Task { await store.load() } }), actionStyle: .glass))
        } else if let snapshot = store.snapshot {
            // what the range before said stays, dimmed, until the new numbers come
            if usageIsEmpty(snapshot) {
                empty
            } else {
                UsageSections(snapshot: snapshot, store: store).opacity(store.isRefreshing ? 0.5 : 1)
            }
        } else {
            state(ProgressView())
        }
    }

    @ViewBuilder private var empty: some View {
        if store.hasActiveFilters {
            state(EmptyStateView(
                icon: .chartBar, title: Copy.usageNoMatchTitle(), line: store.days == 1 ? Copy.usageNoMatchLineHours() : Copy.usageNoMatchLine(days: store.days),
                action: (Copy.usageClearFilters(), { store.clearFilters() }), actionIcon: .close
            ))
        } else {
            state(EmptyStateView(icon: .chartBar, title: store.days == 1 ? Copy.usageNoUsageTitleHours() : Copy.usageNoUsageTitle(days: store.days), line: Copy.usageNoUsageLine()))
        }
    }

    private func state(_ view: some View) -> some View {
        Section { view.frame(maxWidth: .infinity) }.listRowBackground(Color.clear)
    }
}

/// The range as a row of chips, the Cost / Tokens switch and the two filters as menu chips, in one row of the list with no card. A change is the store's, and the page asks again.
private struct UsageControls: View {
    @Bindable var store: UsageStore

    var body: some View {
        Section {
            VStack(alignment: .leading, spacing: Tokens.Space.s8) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: Tokens.Space.s8) {
                        ForEach([1, 7, 14, 30, 90], id: \.self) { days in
                            let name = days == 1 ? Copy.usageRangeHours(hours: 24) : Copy.usageRangeDays(days: days)
                            UsageChip(title: name, on: store.days == days) { store.days = days }
                                .accessibilityAddTraits(store.days == days ? .isSelected : [])
                        }
                    }
                }
                .accessibilityElement(children: .contain).accessibilityLabel(Copy.usageFilterRange())
                Picker(Copy.usageFilterMetric(), selection: $store.metric) {
                    Text(Copy.usageMetricName(metric: .cost)).tag(UsageMetric.cost)
                    Text(Copy.usageMetricName(metric: .tokens)).tag(UsageMetric.tokens)
                }
                .pickerStyle(.segmented)
                HStack(spacing: Tokens.Space.s8) {
                    menu(Copy.usageFilterProvider(), all: Copy.usageAllProviders(), selection: $store.providerFilter, filter: UsageProviderFilter.allCases) {
                        $0 == .all ? Copy.usageAllProviders() : usageProviderTitle($0.rawValue)
                    }
                    menu(Copy.usageFilterSource(), all: Copy.usageAllSources(), selection: $store.sourceFilter, filter: UsageSourceFilter.allCases) {
                        $0 == .all ? Copy.usageAllSources() : sourceName($0)
                    }
                }
            }
        }
        .listRowBackground(Color.clear).listRowInsets(EdgeInsets())
    }

    /// A chip that opens the choices of one filter; it is tinted while the filter narrows the history.
    private func menu<Value: Hashable>(_ label: String, all: String, selection: Binding<Value>, filter: [Value], title: @escaping (Value) -> String) -> some View {
        Menu {
            Picker(label, selection: selection) { ForEach(filter, id: \.self) { Text(title($0)).tag($0) } }.pickerStyle(.inline)
        } label: {
            UsageChipFace(title: title(selection.wrappedValue), on: title(selection.wrappedValue) != all, chevron: true)
        }
        .accessibilityLabel(label).accessibilityValue(title(selection.wrappedValue))
    }

    private func sourceName(_ source: UsageSourceFilter) -> String {
        switch source {
        case .all: Copy.usageAllSources()
        case .epic: Copy.usageSourceName(which: .epic)
        case .chat: Copy.usageSourceName(which: .chat)
        case .external: Copy.usageSourceName(which: .external)
        }
    }
}

/// One capsule of the controls, 44 pt to hit: a quiet fill and the accent while it is the choice (or a filter that is on).
private struct UsageChipFace: View {
    let title: String
    let on: Bool
    var chevron = false

    var body: some View {
        HStack(spacing: Tokens.Space.s4) {
            Text(title).lineLimit(1)
            if chevron { Glyph(.chevronDown, size: 10).accessibilityHidden(true) }
        }
        .scaledFont(14, weight: .medium)
        .foregroundStyle(on ? Color.accentColor : Color.primary)
        .padding(.horizontal, Tokens.Space.s14).frame(minHeight: 34)
        .background(Capsule().fill(on ? Color.accentColor.opacity(0.16) : Color.secondary.opacity(0.14)))
        .frame(minHeight: 44)
        .contentShape(Rectangle())
    }
}

private struct UsageChip: View {
    let title: String
    let on: Bool
    let action: () -> Void

    var body: some View { Button(action: action) { UsageChipFace(title: title, on: on) }.buttonStyle(.plain) }
}

/// What the snapshot says, top to bottom: the cards, where the tokens go, the daily chart, the records and the two tables.
private struct UsageSections: View {
    let snapshot: UsageSnapshot
    let store: UsageStore

    var body: some View {
        Section { StatisticsCards(usageFigures(snapshot, metric: store.metric, days: store.days)) }
            .listRowBackground(Color.clear).listRowInsets(EdgeInsets())
        UsageTokenMixSection(mix: usageTokenMix(snapshot))
        UsageDailySection(snapshot: snapshot, store: store)
        Section { StatisticsCards(usageRecords(snapshot)) } header: { UsageHeader(Copy.usageGroupRecords()) }
            .listRowBackground(Color.clear).listRowInsets(EdgeInsets())
        UsageModelsSection(snapshot: snapshot)
        UsageWorkspacesSection(snapshot: snapshot)
    }
}

/// The title over a group, as the other pages of the phone write them.
struct UsageHeader: View {
    let text: String

    init(_ text: String) { self.text = text }

    var body: some View { Text(text).scaledFont(13).foregroundStyle(.secondary).textCase(nil) }
}
