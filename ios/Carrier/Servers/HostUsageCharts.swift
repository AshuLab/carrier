import CarrierCore
import CarrierUI
import Charts
import SwiftUI

private let providerColors: [String: Color] = [
    "claude": Color(Tokens.Provider.claude), "codex": Color(Tokens.Provider.codex),
    "agy": Color(Tokens.Provider.antigravity), "local": Color.gray,
]

private func mixColor(_ kind: UsageMixPart.Kind) -> Color {
    switch kind {
    case .freshInput: .blue
    case .cacheRead: .green
    case .cacheWrite: .orange
    case .output: .purple
    }
}

/// Where the tokens go: one stacked bar of the four kinds and, under it, a two by two legend with each one's amount and share; Reasoning is told last, since it is inside the output.
struct UsageTokenMixSection: View {
    let mix: UsageTokenMix

    var body: some View {
        Section {
            VStack(alignment: .leading, spacing: Tokens.Space.s12) {
                Chart(mix.parts) { part in
                    BarMark(x: .value(Copy.usageGroupMix(), part.tokens), y: .value("", ""))
                        .foregroundStyle(by: .value(Copy.usageGroupMix(), part.title))
                        .accessibilityLabel(part.title).accessibilityValue("\(part.value) · \(part.line)")
                }
                .chartForegroundStyleScale(domain: mix.parts.map(\.title), range: mix.parts.map { mixColor($0.kind) })
                .chartLegend(.hidden).chartXAxis(.hidden).chartYAxis(.hidden)
                .frame(height: 14).clipShape(Capsule())
                LazyVGrid(columns: [GridItem(.flexible(), alignment: .topLeading), GridItem(.flexible(), alignment: .topLeading)], alignment: .leading, spacing: Tokens.Space.s12) {
                    ForEach(mix.parts) { column(title: $0.title, value: $0.value, line: $0.line, color: mixColor($0.kind)) }
                    column(title: mix.reasoningTitle, value: mix.reasoning, line: mix.reasoningLine, color: nil)
                }
            }
            .padding(.vertical, Tokens.Space.s6)
        } header: {
            UsageHeader(Copy.usageGroupMix())
        }
    }

    private func column(title: String, value: String, line: String, color: Color?) -> some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s2) {
            HStack(spacing: Tokens.Space.s6) {
                Circle().fill(color ?? Color.secondary.opacity(0.5)).frame(width: 8, height: 8).accessibilityHidden(true)
                Text(title).scaledFont(12).foregroundStyle(.secondary).lineLimit(1)
            }
            Text(value).scaledFont(16, weight: .semibold).monospacedDigit().lineLimit(1)
            Text(line).scaledFont(11).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// The days (or the hours of the last 24) as bars stacked by provider, in the metric of the switch, and under them what the tapped one was: its providers and the total.
struct UsageDailySection: View {
    let snapshot: UsageSnapshot
    let store: UsageStore

    var body: some View {
        let bars = usageBars(snapshot, metric: store.metric)
        Section {
            if bars.contains(where: { $0.total > 0 }) {
                UsageDailyChart(bars: bars, metric: store.metric)
            } else {
                // every bar is zero (all the models are unpriced): a chart of zeros draws nothing and looks broken
                EmptyStateView(
                    icon: .chartBar, title: Copy.usageNoCostTitle(), line: Copy.phoneUsageNoCostLine(),
                    action: (Copy.usageShowTokens(), { store.metric = .tokens }), actionIcon: .hash, size: .compact
                )
                .frame(maxWidth: .infinity)
            }
        } header: {
            UsageHeader(store.days == 1 ? Copy.usageChartTitleHourly(metric: store.metric == .cost ? .cost : .tokens) : Copy.usageChartTitle(metric: store.metric == .cost ? .cost : .tokens))
        }
    }
}

private struct UsageDailyChart: View {
    let bars: [UsageBar]
    let metric: UsageMetric
    /// The label of the bar the finger is on; until one is tapped, the last day with use.
    @State private var picked: String?

    private var axisName: String { bars.first?.hourly == true ? Copy.usageChartHour() : Copy.usageChartDay() }
    private var shown: UsageBar? { bars.first { $0.label == picked } ?? bars.last { $0.total > 0 } }

    var body: some View {
        // one label in a few, so ninety days do not run into each other
        let step = max(1, Int((Double(bars.count) / 6).rounded(.up)))
        let valueName = Copy.usageMetricName(metric: metric == .cost ? .cost : .tokens)
        VStack(alignment: .leading, spacing: Tokens.Space.s12) {
            Chart {
                ForEach(bars) { bar in
                    ForEach(bar.segments) { segment in
                        BarMark(x: .value(axisName, bar.label), y: .value(valueName, segment.value))
                            .foregroundStyle(by: .value(Copy.usageFilterProvider(), usageProviderTitle(segment.provider)))
                            .opacity(picked != nil && shown?.id != bar.id ? 0.45 : 1)
                            .accessibilityLabel(Copy.usageChartSegment(day: bar.label, provider: usageProviderTitle(segment.provider)))
                            .accessibilityValue(usageFormat(segment.value, metric))
                    }
                    if bar.total == 0 {
                        // a day with nothing used: a low grey stub, so it reads as "no use" and not as a missing day
                        BarMark(x: .value(axisName, bar.label), y: .value(Copy.usageChartNoUse(), (bars.map(\.total).max() ?? 0) * 0.012))
                            .foregroundStyle(Color.primary.opacity(0.16)).accessibilityLabel(Copy.usageChartDayNoUse(day: bar.label))
                    }
                }
            }
            // every day has its column, with or without marks
            .chartXScale(domain: bars.map(\.label))
            .chartForegroundStyleScale(domain: usageChartProviders.map { usageProviderTitle($0) }, range: usageChartProviders.map { providerColors[$0] ?? .gray })
            .chartXAxis {
                AxisMarks(values: bars.enumerated().filter { $0.offset % step == 0 }.map(\.element.label)) { value in
                    AxisValueLabel { if let label = value.as(String.self) { Text(label).scaledFont(10) } }
                }
            }
            .chartYAxis {
                AxisMarks(position: .trailing) { value in
                    AxisGridLine()
                    AxisValueLabel { if let amount = value.as(Double.self) { Text(usageFormat(amount, metric)).scaledFont(10) } }
                }
            }
            .chartLegend(.hidden)
            .chartXSelection(value: $picked)
            .frame(height: 200)
            .accessibilityLabel(bars.first?.hourly == true ? Copy.usageChartLabelHourly(metric: metric == .cost ? .cost : .tokens) : Copy.usageChartLabel(metric: metric == .cost ? .cost : .tokens))
            if let shown { UsageDayBreakdown(tooltip: usageTooltip(shown, metric: metric)) }
        }
        .padding(.vertical, Tokens.Space.s6)
    }
}

/// What the chosen day was: its title and weekday, a line for each provider with its color and the total under them.
private struct UsageDayBreakdown: View {
    let tooltip: UsageTooltip

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s6) {
            HStack(alignment: .firstTextBaseline, spacing: Tokens.Space.s6) {
                Text(tooltip.title).scaledFont(14, weight: .semibold)
                Text(tooltip.weekday).scaledFont(12).foregroundStyle(.secondary)
            }
            if tooltip.lines.isEmpty { Text(Copy.usageChartNoUse()).scaledFont(13).foregroundStyle(.secondary) }
            ForEach(tooltip.lines, id: \.provider) { line in
                HStack(spacing: Tokens.Space.s8) {
                    Circle().fill(providerColors[line.providerId] ?? .gray).frame(width: 8, height: 8).accessibilityHidden(true)
                    Text(line.provider).scaledFont(13)
                    Spacer(minLength: Tokens.Space.s8)
                    Text(line.value).scaledFont(13).monospacedDigit()
                }
            }
            if tooltip.lines.count > 1 {
                Divider()
                HStack {
                    Text(Copy.usageTooltipTotal()).scaledFont(13, weight: .semibold)
                    Spacer(minLength: Tokens.Space.s8)
                    Text(tooltip.total).scaledFont(13, weight: .semibold).monospacedDigit()
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Tokens.Space.s12)
        .background(RoundedRectangle(cornerRadius: Tokens.Radius.card).fill(Color.secondary.opacity(0.12)))
        .accessibilityElement(children: .combine)
    }
}
