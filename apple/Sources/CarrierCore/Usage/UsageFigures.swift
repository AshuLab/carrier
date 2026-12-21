import Foundation

// The cards of the Usage page (the eight figures and the four records) and the bar of where the tokens go: what each says is decided here, from the host's
// snapshot, so it can be tested. The chart, the tables and the price override are in `UsageConsumption.swift`.

/// `71%`, in the decimal and percent style of the locale.
private func usagePercent(_ share: Double, locale: Locale) -> String { share.formatted(.percent.precision(.fractionLength(0)).locale(locale)) }

/// `$0.038` for what is less than a dollar and `$1.50` above: the cost of one turn or of a million tokens is small, and two decimals would round it away.
private func usageUnitMoney(_ amount: Double, locale: Locale) -> String {
    amount > 0 && amount < 1 ? "$" + amount.formatted(.number.precision(.fractionLength(3)).locale(locale)) : usageMoney(amount, locale: locale)
}

/// The eight cards of the Usage page, in the order they are drawn: two rows of four, the first one tinted. The Cost/Tokens switch picks which eight: the
/// ones that say what was spent, or the ones that say what the tokens were. `days` is the range asked (1 is the last 24 hours), for what is an average
/// by day. Nothing here compares with an earlier period: the host answers for one range.
public func usageFigures(_ snapshot: UsageSnapshot, metric: UsageMetric, days: Int, bundle: Bundle? = nil, locale: Locale = .current) -> [StatisticsFigure] {
    let row = snapshot.summary
    let tokens = row.tokens
    let total = usageTokenTotal(tokens)
    let inputSide = tokens.input + tokens.cachedInput + tokens.cacheWrite
    let none = "—"
    let unpriced = snapshot.byModel.filter { $0.costStatus == .unpriced }.count
    let count = { (value: Int) in tokenCount(value, bundle: bundle, locale: locale) }

    let cost = StatisticsFigure(
        title: Copy.usageKpiCost(bundle: bundle, locale: locale), value: usageMoney(row.costUsd, locale: locale),
        line: unpriced > 0 ? Copy.usageKpiUnpriced(count: unpriced, bundle: bundle, locale: locale) : Copy.usageLineEstimated(bundle: bundle, locale: locale),
        highlighted: true, warns: unpriced > 0
    )
    let totalTokens = StatisticsFigure(
        title: Copy.usageKpiTokens(bundle: bundle, locale: locale), value: count(total), line: Copy.usageLineParts(bundle: bundle, locale: locale), highlighted: true
    )
    let fresh = StatisticsFigure(
        title: Copy.usageCardFresh(bundle: bundle, locale: locale), value: count(tokens.input + tokens.cacheWrite), line: Copy.usageLineNotCached(bundle: bundle, locale: locale)
    )
    let cacheHit = StatisticsFigure(
        title: Copy.usageCardCacheHit(bundle: bundle, locale: locale), value: inputSide > 0 ? usagePercent(Double(tokens.cachedInput) / Double(inputSide), locale: locale) : none,
        line: Copy.usageLineCacheHit(bundle: bundle, locale: locale)
    )
    let output = StatisticsFigure(title: Copy.usageCardOutput(bundle: bundle, locale: locale), value: count(tokens.output), line: Copy.usageMixOutput(bundle: bundle, locale: locale))
    let perTurn = StatisticsFigure(
        title: Copy.usageCardPerTurn(bundle: bundle, locale: locale), value: row.turns > 0 ? count(total / row.turns) : none, line: Copy.usageTurns(count: row.turns, bundle: bundle, locale: locale)
    )
    let reasoning = StatisticsFigure(
        title: Copy.usageCardReasoning(bundle: bundle, locale: locale), value: tokens.output > 0 ? usagePercent(Double(tokens.reasoning) / Double(tokens.output), locale: locale) : none,
        line: Copy.usageLineOfOutput(bundle: bundle, locale: locale)
    )
    let turns = StatisticsFigure(title: Copy.usageCardTurns(bundle: bundle, locale: locale), value: usageGrouped(row.turns, locale: locale))

    // the model that has the most of the metric, and its share of it
    let topModel: StatisticsFigure = {
        let title = Copy.usageCardTopModel(bundle: bundle, locale: locale)
        let value: (UsageModel) -> Double = { metric == .cost ? $0.row.costUsd : Double(usageTokenTotal($0.row.tokens)) }
        let whole = metric == .cost ? row.costUsd : Double(total)
        guard let top = snapshot.byModel.max(by: { value($0) < value($1) }), value(top) > 0, whole > 0 else { return StatisticsFigure(title: title, value: none) }
        let share = usagePercent(value(top) / whole, locale: locale)
        return StatisticsFigure(
            title: title, value: top.model,
            line: metric == .cost ? Copy.usageLineShareCost(share: share, bundle: bundle, locale: locale) : Copy.usageLineShareTokens(share: share, bundle: bundle, locale: locale)
        )
    }()

    switch metric {
    case .tokens:
        return [totalTokens, fresh, cacheHit, output, perTurn, reasoning, topModel, turns]
    case .cost:
        let perDay = StatisticsFigure(
            title: Copy.usageCardPerDay(bundle: bundle, locale: locale), value: usageUnitMoney(row.costUsd / Double(max(days, 1)), locale: locale),
            line: days == 1 ? Copy.usageLineAverageHours(bundle: bundle, locale: locale) : Copy.usageLineAverageDays(days: days, bundle: bundle, locale: locale)
        )
        let perTurnCost = StatisticsFigure(
            title: Copy.usageCardCostPerTurn(bundle: bundle, locale: locale), value: row.turns > 0 ? usageUnitMoney(row.costUsd / Double(row.turns), locale: locale) : none,
            line: Copy.usageTurns(count: row.turns, bundle: bundle, locale: locale)
        )
        let perMillion = StatisticsFigure(
            title: Copy.usageCardPerMillion(bundle: bundle, locale: locale), value: total > 0 ? usageUnitMoney(row.costUsd / (Double(total) / 1e6), locale: locale) : none,
            line: Copy.usageLineBlended(bundle: bundle, locale: locale)
        )
        let localTokens = snapshot.byModel.filter(\.isLocal).map { usageTokenTotal($0.row.tokens) }.reduce(0, +)
        let local = StatisticsFigure(
            title: Copy.usageCardLocal(bundle: bundle, locale: locale), value: total > 0 ? usagePercent(Double(localTokens) / Double(total), locale: locale) : none,
            line: localTokens > 0
                ? Copy.usageLineLocalTokens(tokens: count(localTokens), cost: usageMoney(0, locale: locale), bundle: bundle, locale: locale) : Copy.usageNoLocalModels(bundle: bundle, locale: locale)
        )
        return [cost, perDay, perTurnCost, perMillion, cacheHit, local, topModel, turns]
    }
}

/// The four records under the cards: the busiest and the costliest day (hour, in the last 24 hours), the workspace that spent the most and the longest run
/// of days with work. Each says its value and when or where; with no use in the range they say nothing yet.
public func usageRecords(_ snapshot: UsageSnapshot, bundle: Bundle? = nil, locale: Locale = .current) -> [StatisticsFigure] {
    let hourly = snapshot.daily.contains { hour($0.date) != nil }
    let nothing = Copy.usageRecordNothing(bundle: bundle, locale: locale)
    func when(_ date: String) -> String {
        if let start = hour(date) { return dayFormatter("MMMd j", locale: locale).string(from: start) }
        return day(date).map(dayFormatter("MMMd", locale: locale).string(from:)) ?? date
    }
    let used = snapshot.daily.filter { $0.row.turns > 0 }
    let busiest = used.max { usageTokenTotal($0.row.tokens) < usageTokenTotal($1.row.tokens) }
    let costliest = used.max { $0.row.costUsd < $1.row.costUsd }

    // one workspace is one row for each source it ran as; the record is its sum
    var byWorkspace: [String: Double] = [:]
    for workspace in snapshot.byWorkspace { byWorkspace[workspace.workspace, default: 0] += workspace.row.costUsd }
    let spender = byWorkspace.max { $0.value < $1.value }.flatMap { $0.value > 0 ? $0 : nil }

    // the longest run of buckets (days, or hours) one after the other with use: the host lists each bucket of the range in order, with the idle ones at nothing
    var run = 0, longest = 0
    for bucket in snapshot.daily.sorted(by: { $0.date < $1.date }) {
        run = bucket.row.turns > 0 ? run + 1 : 0
        longest = max(longest, run)
    }

    return [
        StatisticsFigure(
            title: Copy.usageRecordBusiest(unit: hourly ? .hour : .day, bundle: bundle, locale: locale),
            value: busiest.map { tokenCount(usageTokenTotal($0.row.tokens), bundle: bundle, locale: locale) } ?? "—", line: busiest.map { when($0.date) } ?? nothing
        ),
        StatisticsFigure(
            title: Copy.usageRecordCostliest(unit: hourly ? .hour : .day, bundle: bundle, locale: locale),
            value: costliest.map { usageMoney($0.row.costUsd, locale: locale) } ?? "—", line: costliest.map { when($0.date) } ?? nothing
        ),
        StatisticsFigure(
            title: Copy.usageRecordWorkspace(bundle: bundle, locale: locale), value: spender.map { usageWorkspaceName($0.key, bundle: bundle, locale: locale) } ?? "—",
            line: spender.map { usageMoney($0.value, locale: locale) } ?? nothing
        ),
        StatisticsFigure(
            title: Copy.usageRecordStreak(bundle: bundle, locale: locale),
            value: Copy.usageRecordStreakValue(unit: hourly ? .hour : .day, count: longest, bundle: bundle, locale: locale), line: Copy.usageRecordInARow(bundle: bundle, locale: locale)
        ),
    ]
}

// MARK: Where the tokens go

public struct UsageMixPart: Equatable, Identifiable {
    /// Which of the kinds of token it is, which is what the view draws its color by.
    public enum Kind: String, CaseIterable { case freshInput, cacheRead, cacheWrite, output }
    public var kind: Kind
    public var title: String
    public var tokens: Int
    /// `700M`.
    public var value: String
    /// `6.7% of the tokens`.
    public var line: String
    public var id: String { kind.rawValue }
}

public struct UsageTokenMix: Equatable {
    /// The four kinds that add up to the total, in the order of the bar.
    public var parts: [UsageMixPart]
    /// Reasoning is a part of the output, not one more slice: it is told beside the bar.
    public var reasoningTitle: String
    public var reasoning: String
    public var reasoningLine: String
}

public func usageTokenMix(_ snapshot: UsageSnapshot, bundle: Bundle? = nil, locale: Locale = .current) -> UsageTokenMix {
    let tokens = snapshot.summary.tokens
    let total = max(usageTokenTotal(tokens), 1)
    func part(_ kind: UsageMixPart.Kind, _ title: String, _ amount: Int) -> UsageMixPart {
        let share = (Double(amount) / Double(total)).formatted(.percent.precision(.fractionLength(1)).locale(locale))
        return UsageMixPart(
            kind: kind, title: title, tokens: amount, value: tokenCount(amount, bundle: bundle, locale: locale), line: Copy.usageMixOfTokens(share: share, bundle: bundle, locale: locale)
        )
    }
    return UsageTokenMix(
        parts: [
            part(.freshInput, Copy.usageMixFresh(bundle: bundle, locale: locale), tokens.input), part(.cacheRead, Copy.usageMixCacheRead(bundle: bundle, locale: locale), tokens.cachedInput),
            part(.cacheWrite, Copy.usageMixCacheWrite(bundle: bundle, locale: locale), tokens.cacheWrite), part(.output, Copy.usageMixOutput(bundle: bundle, locale: locale), tokens.output),
        ],
        reasoningTitle: Copy.usageMixReasoning(bundle: bundle, locale: locale), reasoning: tokenCount(tokens.reasoning, bundle: bundle, locale: locale),
        reasoningLine: Copy.usageMixInsideOutput(bundle: bundle, locale: locale)
    )
}
