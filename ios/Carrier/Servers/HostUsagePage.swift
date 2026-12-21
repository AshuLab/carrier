import CarrierCore
import CarrierUI
import Charts
import SwiftUI

/// A host's consumption of the last 24 hours, 7 or 30 days: what it cost by the estimate of the price table, the tokens and turns, a bar a day, and by model and by project.
/// It has a `UsageStore` of its own, so the period chosen here does not move the query behind the host page's limits.
struct HostUsagePage: View {
    @State private var store: UsageStore

    init(client: SessionsClient) {
        _store = State(initialValue: {
            let store = UsageStore(host: client)
            store.days = 7
            return store
        }())
    }

    var body: some View {
        @Bindable var store = store
        List {
            Section {
                Picker(Copy.usageFilterRange(), selection: $store.days) {
                    Text(Copy.phoneUsageToday()).tag(1)
                    Text(Copy.phoneUsageDays(days: 7)).tag(7)
                    Text(Copy.phoneUsageDays(days: 30)).tag(30)
                }
                .pickerStyle(.segmented)
            }
            .listRowBackground(Color.clear).listRowInsets(EdgeInsets())
            content
        }
        .listStyle(.insetGrouped)
        .listSectionSpacing(Tokens.Space.s16)
        .contentMargins(.top, Tokens.Space.s8, for: .scrollContent)
        .scrollContentBackground(.hidden)
        .themedWindowBackground()
        .navigationTitle(Copy.phoneUsageTitle())
        .navigationBarTitleDisplayMode(.inline)
        .task(id: store.days) { await store.load() }
        .refreshable { await store.load(refresh: true) }
    }

    @ViewBuilder private var content: some View {
        if let error = store.error, store.snapshot == nil || store.isRefreshing == false {
            state(EmptyStateView(icon: .warning, title: Copy.phoneUsageFailed(), line: error.shown(), action: (Copy.phoneTryAgain(), { Task { await store.load() } }), actionStyle: .glass, size: .compact))
        } else if let snapshot = store.snapshot {
            // the numbers of the period before stay, dimmed, until the new ones come
            if usageIsEmpty(snapshot) {
                state(EmptyStateView(icon: .chartBar, title: store.days == 1 ? Copy.usageNoUsageTitleHours() : Copy.usageNoUsageTitle(days: store.days), line: Copy.usageNoUsageLine(), size: .compact))
            } else {
                figures(snapshot).opacity(store.isRefreshing ? 0.5 : 1)
            }
        } else {
            state(ProgressView())
        }
    }

    private func state(_ view: some View) -> some View {
        Section { view.frame(maxWidth: .infinity) }.listRowBackground(Color.clear)
    }

    @ViewBuilder private func figures(_ snapshot: UsageSnapshot) -> some View {
        Section {
            HStack(alignment: .top) {
                figure(usageMoney(snapshot.summary.costUsd), Copy.phoneUsageCost())
                figure(usageCount(usageTokenTotal(snapshot.summary.tokens)), Copy.phoneUsageTokensLabel())
                figure(usageGrouped(snapshot.summary.turns), Copy.phoneUsageTurnsLabel())
            }
        }
        .listRowBackground(Color.clear)
        Section { chart(usageBars(snapshot, metric: .cost)) }.listRowBackground(ServersView.card)
        let costs = usageModelRows(snapshot)
        Section {
            ForEach(Array(zip(snapshot.byModel, costs)), id: \.1.id) { model, row in
                line(row.model, Copy.phoneUsageTokens(tokens: usageCount(usageTokenTotal(model.row.tokens))), row.cost ?? Copy.phoneUsageNoPrice())
            }
        } header: {
            label(Copy.usageByModel())
        }
        .listRowBackground(ServersView.card)
        let projects = usageWorkspaceRows(snapshot)
        Section {
            // a project with chat and epic work is two rows: each says which
            ForEach(projects) { row in line(row.name, projects.count { $0.name == row.name } > 1 ? row.source : nil, row.cost) }
        } header: {
            label(Copy.phoneUsageByProject())
        }
        .listRowBackground(ServersView.card)
    }

    private func figure(_ value: String, _ name: String) -> some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s2) {
            Text(value).scaledFont(24, weight: .semibold).monospacedDigit().lineLimit(1).minimumScaleFactor(0.5)
            Text(name).scaledFont(12).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func chart(_ bars: [UsageBar]) -> some View {
        // a week names each day; a longer or an hourly range only a few, so the words do not run into each other
        let step = bars.count > 24 ? 7 : bars.count > 10 ? 6 : 1
        let marked = bars.indices.filter { (bars.count - 1 - $0).isMultiple(of: step) }.map { bars[$0] }
        return Chart(bars) { bar in
            BarMark(x: .value(Copy.usageChartDay(), bar.date), y: .value(Copy.phoneUsageCost(), bar.total), width: .ratio(0.6))
                .cornerRadius(4)
                .accessibilityLabel(bar.label)
                .accessibilityValue(usageMoney(bar.total))
        }
        .chartXAxis {
            AxisMarks(values: marked.map(\.date)) { value in
                AxisValueLabel {
                    if let date = value.as(String.self), let bar = marked.first(where: { $0.date == date }) {
                        Text(bars.count <= 10 ? String(usageTooltip(bar, metric: .cost).weekday.prefix(1)) : bar.label)
                    }
                }
            }
        }
        .chartYAxis(.hidden)
        .frame(height: 120)
        .padding(.vertical, Tokens.Space.s4)
    }

    private func label(_ text: String) -> some View {
        Text(text).scaledFont(13).foregroundStyle(.secondary).textCase(nil)
    }

    private func line(_ name: String, _ detail: String?, _ cost: String) -> some View {
        HStack(spacing: Tokens.Space.s12) {
            VStack(alignment: .leading, spacing: Tokens.Space.s2) {
                Text(name).scaledFont(15, weight: .medium).lineLimit(1).truncationMode(.middle)
                if let detail { Text(detail).scaledFont(12).foregroundStyle(.secondary) }
            }
            Spacer(minLength: Tokens.Space.s8)
            Text(cost).scaledFont(13).foregroundStyle(.secondary).monospacedDigit()
        }
        .accessibilityElement(children: .combine)
    }
}
