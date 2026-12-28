import CarrierUI
import Charts
import CarrierCore
import SwiftUI

/// The consumption part of the Usage page (docs/specs/usage-and-limits.md): the filters, eight cards, where the tokens go, the stacked daily chart, the records
/// and the two tables. `usageFigures`, `usageTokenMix`, `usageBars`, `usageRecords`, `usageTooltip` and the row functions of `CarrierCore` decide every number and word;
/// this only draws them: the cards are the ones of Dictation's statistics (`StatisticsCards`). The
/// filters live in the store, and a change of one asks the host again.
struct ConsumptionSection: View {
    @Bindable var store: UsageStore
    @State private var mapping: UsageModelRow?
    @State private var searched = ""

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s14) {
            filters
            if let snapshot = store.snapshot {
                StatisticsCards(usageFigures(snapshot, metric: store.metric, days: store.days))
                if usageIsEmpty(snapshot) == false { tokenMix(snapshot) }
                chart(snapshot)
                if usageIsEmpty(snapshot) == false { records(snapshot) }
                modelTable(snapshot)
                workspaceTable(snapshot)
            }
        }
        .sheet(item: $mapping) { row in
            MapSheet(row: row, catalog: store.snapshot?.catalogModels ?? [], store: store).themed()
        }
        .onChange(of: store.days) { reload() }
        .onChange(of: store.sourceFilter) { reload() }
        .onChange(of: store.providerFilter) { reload() }
        // the search asks a moment after the last key, not at every one
        .task(id: store.searchText) {
            guard store.searchText != searched else { return }
            try? await Task.sleep(for: .milliseconds(350))
            guard Task.isCancelled == false else { return }
            searched = store.searchText
            await store.load()
        }
        .onAppear { searched = store.searchText }
    }

    private func reload() { Task { await store.load() } }

    // MARK: filters

    private var filters: some View {
        // the selects have no box, so their words need room of their own: 8 pt between the two segmented controls, 18 pt from them to the selects and between the selects
        HStack(spacing: Tokens.Space.s18) {
            HStack(spacing: Tokens.Space.s8) {
                SegmentedChoice(
                    options: [(UsageMetric.cost, Copy.usageMetricName(metric: .cost), AppIcon.coin), (.tokens, Copy.usageMetricName(metric: .tokens), .hash)],
                    selection: $store.metric
                )
                .accessibilityLabel(Copy.usageFilterMetric())
                SegmentedChoice(options: [1, 7, 14, 30, 90].map { ($0, $0 == 1 ? Copy.usageRangeHours(hours: 24) : Copy.usageRangeDays(days: $0), nil) }, selection: $store.days).accessibilityLabel(Copy.usageFilterRange())
            }
            ChoicePopUp(
                label: Copy.usageFilterProvider(),
                options: [
                    (.all, Copy.usageAllProviders()), (.claude, usageProviderTitle("claude")), (.codex, usageProviderTitle("codex")), (.agy, usageProviderTitle("agy")),
                    (.local, usageProviderTitle("local")),
                ],
                selection: $store.providerFilter
            )
            ChoicePopUp(
                label: Copy.usageFilterSource(),
                options: [
                    (.all, Copy.usageAllSources()), (.epic, Copy.usageSourceName(which: .epic)), (.chat, Copy.usageSourceName(which: .chat)),
                    (.external, Copy.usageSourceName(which: .external)),
                ],
                selection: $store.sourceFilter
            )
            Spacer(minLength: 0)
            TextField(Copy.usageSearch(), text: $store.searchText).settingsField(icon: .search).frame(minWidth: 120, maxWidth: 300)
        }
    }

    // MARK: where the tokens go and the records

    private static let mixColors: [UsageMixPart.Kind: Color] = [.freshInput: .blue, .cacheRead: .green, .cacheWrite: .orange, .output: .accentColor]

    /// One stacked bar of the four kinds of token, and under it each one's amount and share; reasoning is told last, since it is inside the output.
    private func tokenMix(_ snapshot: UsageSnapshot) -> some View {
        let mix = usageTokenMix(snapshot)
        let titles = mix.parts.map(\.title)
        return VStack(alignment: .leading, spacing: Tokens.Space.s6) {
            Text(Copy.usageGroupMix()).sectionLabel().padding(.leading, Tokens.Space.s14)
            SettingsTabCard {
                VStack(alignment: .leading, spacing: Tokens.Space.s12) {
                    Chart(mix.parts) { part in
                        BarMark(x: .value(Copy.usageGroupMix(), part.tokens), y: .value("", ""))
                            .foregroundStyle(by: .value(Copy.usageGroupMix(), part.title))
                            .accessibilityLabel(part.title).accessibilityValue("\(part.value) · \(part.line)")
                    }
                    .chartForegroundStyleScale(domain: titles, range: mix.parts.map { Self.mixColors[$0.kind] ?? .gray })
                    .chartLegend(.hidden).chartXAxis(.hidden).chartYAxis(.hidden)
                    .frame(height: 14).clipShape(Capsule())
                    HStack(alignment: .top, spacing: Tokens.Space.s10) {
                        ForEach(mix.parts) { part in
                            mixColumn(title: part.title, value: part.value, line: part.line, color: Self.mixColors[part.kind])
                        }
                        mixColumn(title: mix.reasoningTitle, value: mix.reasoning, line: mix.reasoningLine, color: nil)
                    }
                }
                .padding(.vertical, Tokens.Space.s12)
            }
        }
    }

    private func mixColumn(title: String, value: String, line: String, color: Color?) -> some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s2) {
            HStack(spacing: Tokens.Space.s6) {
                Circle().fill(color ?? Color.secondary.opacity(0.5)).frame(width: 8, height: 8).accessibilityHidden(true)
                Text(title).scaledFont(11).foregroundStyle(.secondary).lineLimit(1)
            }
            Text(value).scaledFont(15, weight: .semibold).monospacedDigit().lineLimit(1)
            Text(line).scaledFont(10).foregroundStyle(.secondary).lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    /// The same four cards as Dictation's records.
    private func records(_ snapshot: UsageSnapshot) -> some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s6) {
            Text(Copy.usageGroupRecords()).sectionLabel().padding(.leading, Tokens.Space.s14)
            StatisticsCards(usageRecords(snapshot))
        }
    }

    // MARK: chart

    private func chart(_ snapshot: UsageSnapshot) -> some View {
        let bars = usageBars(snapshot, metric: store.metric)
        return SettingsTabCard {
            VStack(alignment: .leading, spacing: Tokens.Space.s8) {
                Text(store.days == 1 ? Copy.usageChartTitleHourly(metric: store.metric == .cost ? .cost : .tokens) : Copy.usageChartTitle(metric: store.metric == .cost ? .cost : .tokens)).sectionLabel()
                if usageIsEmpty(snapshot) {
                    if store.hasActiveFilters {
                        EmptyStateView(
                            icon: .chartBar, title: Copy.usageNoMatchTitle(), line: store.days == 1 ? Copy.usageNoMatchLineHours() : Copy.usageNoMatchLine(days: store.days),
                            action: (Copy.usageClearFilters(), { store.clearFilters(); reload() }), actionIcon: .close
                        )
                        .frame(minHeight: 220)
                    } else {
                        EmptyStateView(icon: .chartBar, title: store.days == 1 ? Copy.usageNoUsageTitleHours() : Copy.usageNoUsageTitle(days: store.days), line: Copy.usageNoUsageLine())
                            .frame(minHeight: 220)
                    }
                } else if bars.contains(where: { $0.total > 0 }) {
                    DailyChart(bars: bars, metric: store.metric)
                } else {
                    // every bar is zero (all the models are unpriced): a chart of zeros draws nothing and looks broken
                    EmptyStateView(
                        icon: .chartBar, title: Copy.usageNoCostTitle(), line: Copy.usageNoCostLine(),
                        action: (Copy.usageShowTokens(), { store.metric = .tokens }), actionIcon: .hash
                    )
                    .frame(minHeight: 220)
                }
            }
            .padding(.vertical, Tokens.Space.s12)
        }
    }

    // MARK: tables

    private func modelTable(_ snapshot: UsageSnapshot) -> some View {
        let rows = usageModelRows(snapshot)
        return VStack(alignment: .leading, spacing: Tokens.Space.s6) {
            Text(Copy.usageByModel()).sectionLabel().padding(.leading, Tokens.Space.s14)
            SettingsTabCard {
                if rows.isEmpty { emptyRow(Copy.usageNoModels()) }
                ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                    if index > 0 { SettingsDivider() }
                    HStack(spacing: Tokens.Space.s12) {
                        UsageProviderMark(title: row.provider)
                        VStack(alignment: .leading, spacing: Tokens.Space.s1) {
                            Text(row.model).scaledFont(12, weight: .medium).lineLimit(1).truncationMode(.middle)
                            Text(row.provider).scaledFont(11).foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 8)
                        Text(row.detail).scaledFont(11).foregroundStyle(.secondary).monospacedDigit().lineLimit(1)
                        costCell(row).frame(width: 150, alignment: .trailing)
                    }
                    .padding(.vertical, Tokens.Space.s10).frame(minHeight: 40)
                }
                if rows.isEmpty == false {
                    let total = usageModelTotal(snapshot)
                    UsageFooter(title: total.model, detail: total.detail, cost: total.cost ?? "")
                }
            }
        }
    }

    @ViewBuilder private func costCell(_ row: UsageModelRow) -> some View {
        HStack(spacing: Tokens.Space.s6) {
            if let cost = row.cost { Text(cost).scaledFont(12, weight: .medium).monospacedDigit() }
            if row.unpriced {
                Button { mapping = row } label: { Badge(Copy.usageUnpricedMap(), tone: .warning, icon: .warningFilled) }
                    .buttonStyle(.plain).accessibilityLabel(Copy.usageUnpricedLabel(model: row.model))
                    .help(Copy.usageUnpricedHelp())
            } else if row.overridden {
                Button { mapping = row } label: { Badge(Copy.usageCustom(), tone: .neutral, icon: .pencil) }
                    .buttonStyle(.plain).accessibilityLabel(Copy.usageCustomLabel(model: row.model))
                    .help(Copy.usageCustomHelp())
            }
        }
    }

    private func workspaceTable(_ snapshot: UsageSnapshot) -> some View {
        let rows = usageWorkspaceRows(snapshot)
        return VStack(alignment: .leading, spacing: Tokens.Space.s6) {
            Text(Copy.usageByWorkspace()).sectionLabel().padding(.leading, Tokens.Space.s14)
            SettingsTabCard {
                if rows.isEmpty { emptyRow(Copy.usageNoWorkspaces()) }
                ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                    if index > 0 { SettingsDivider() }
                    HStack(spacing: Tokens.Space.s12) {
                        Glyph(sourceSymbol(row.sourceKind), size: 13).foregroundStyle(.secondary).frame(width: 20).accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: Tokens.Space.s1) {
                            Text(row.name).scaledFont(12, weight: .medium).lineLimit(1).truncationMode(.middle).help(row.path)
                            Text(row.source).scaledFont(11).foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 8)
                        Text(row.detail).scaledFont(11).foregroundStyle(.secondary).monospacedDigit().lineLimit(1)
                        Text(row.cost).scaledFont(12, weight: .medium).monospacedDigit().frame(width: 150, alignment: .trailing)
                    }
                    .padding(.vertical, Tokens.Space.s10).frame(minHeight: 40)
                }
                if rows.isEmpty == false {
                    let total = usageWorkspaceTotal(snapshot)
                    UsageFooter(title: total.name, detail: total.detail, cost: total.cost)
                }
            }
        }
    }

    /// The sidebar's own symbols: Carrier's epics, the chat's bubbles, a terminal for what ran outside both.
    private func sourceSymbol(_ source: String) -> AppIcon {
        switch source {
        case "epic": .send
        case "chat": .messages
        default: .terminal
        }
    }

    private func emptyRow(_ text: String) -> some View {
        Text(text).scaledFont(12).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, Tokens.Space.s14)
    }
}

/// The foot of a table: the total, on a band of its own that reaches a little past the rows' text so it reads as a sum and not as one more row.
private struct UsageFooter: View {
    let title: String
    let detail: String
    let cost: String

    var body: some View {
        HStack(spacing: Tokens.Space.s12) {
            Glyph(.sum, size: 13).foregroundStyle(.secondary).frame(width: 20).accessibilityHidden(true)
            Text(title).scaledFont(12, weight: .semibold).lineLimit(1).truncationMode(.tail)
            Spacer(minLength: 8)
            Text(detail).scaledFont(11).foregroundStyle(.secondary).monospacedDigit().lineLimit(1)
            Text(cost).scaledFont(13, weight: .semibold).monospacedDigit().frame(width: 150, alignment: .trailing)
        }
        .padding(.vertical, Tokens.Space.s10).padding(.horizontal, Tokens.Space.s8).frame(minHeight: 40)
        .background(RoundedRectangle(cornerRadius: Tokens.Radius.tile).fill(Color.primary.opacity(0.07)))
        .padding(.horizontal, -Tokens.Space.s8).padding(.vertical, Tokens.Space.s8)
        .accessibilityElement(children: .combine)
    }
}
