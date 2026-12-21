import Foundation

// The consumption section of the Usage page (docs/specs/usage-and-limits.md): the four KPI cards, the stacked daily chart with its tooltip, the
// two tables and the price override form's checks. The host filters the history (days, provider, source, search); everything the view draws
// from its answer, and what is checked before an override is sent, is decided here so it can be tested.

public func usageTokenTotal(_ tokens: UsageTokens) -> Int { tokens.input + tokens.cachedInput + tokens.cacheWrite + tokens.output }

/// `1.8M`, `702K`, `85`: a count of tokens short enough for a card or a table cell, with the decimal mark of the locale.
public func usageCount(_ count: Int, bundle: Bundle? = nil, locale: Locale = .current) -> String {
    let units: [(Double, Copy.UsageCountUnit)] = [(1e9, .billion), (1e6, .million), (1e3, .thousand)]
    guard let (size, unit) = units.first(where: { Double(count) >= $0.0 }) else { return String(count) }
    var number = String(format: "%.1f", locale: locale, Double(count) / size)
    let whole = (locale.decimalSeparator ?? ".") + "0"
    if number.hasSuffix(whole) { number.removeLast(whole.count) }
    return number + Copy.usageCountUnit(which: unit, bundle: bundle, locale: locale)
}

/// A whole number with the thousands separators of the locale: `1,234`.
public func usageGrouped(_ count: Int, locale: Locale = .current) -> String { count.formatted(.number.locale(locale)) }

/// `$31.20`, `$1,234.50`, `<$0.01` for what is more than nothing and less than a cent.
public func usageMoney(_ amount: Double, locale: Locale = .current) -> String {
    func dollars(_ amount: Double) -> String { "$" + amount.formatted(.number.precision(.fractionLength(2)).locale(locale)) }
    return amount > 0 && amount < 0.005 ? "<" + dollars(0.01) : dollars(amount)
}

public let usageChartProviders = ["claude", "codex", "agy", "local"]

/// A provider's name: the brands are the same in every language, `Local` is told in the app's. An id this app does not know is its own name.
public func usageProviderTitle(_ id: String, bundle: Bundle? = nil, locale: Locale = .current) -> String {
    switch id {
    case "claude": Copy.usageProviderName(which: .claude, bundle: bundle, locale: locale)
    case "codex": Copy.usageProviderName(which: .codex, bundle: bundle, locale: locale)
    case "agy": Copy.usageProviderName(which: .agy, bundle: bundle, locale: locale)
    case "local": Copy.usageProviderName(which: .local, bundle: bundle, locale: locale)
    default: id
    }
}

/// `Epic`, `Chat` or `External` in the app's language; a source this app does not know is its own name, capitalized.
private func usageSourceTitle(_ source: String, bundle: Bundle?, locale: Locale) -> String {
    switch source {
    case "epic": Copy.usageSourceName(which: .epic, bundle: bundle, locale: locale)
    case "chat": Copy.usageSourceName(which: .chat, bundle: bundle, locale: locale)
    case "external": Copy.usageSourceName(which: .external, bundle: bundle, locale: locale)
    default: capitalizingFirst(source)
    }
}

// MARK: Figures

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
    let count = { (value: Int) in usageCount(value, bundle: bundle, locale: locale) }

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
            value: busiest.map { usageCount(usageTokenTotal($0.row.tokens), bundle: bundle, locale: locale) } ?? "—", line: busiest.map { when($0.date) } ?? nothing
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
            kind: kind, title: title, tokens: amount, value: usageCount(amount, bundle: bundle, locale: locale), line: Copy.usageMixOfTokens(share: share, bundle: bundle, locale: locale)
        )
    }
    return UsageTokenMix(
        parts: [
            part(.freshInput, Copy.usageMixFresh(bundle: bundle, locale: locale), tokens.input), part(.cacheRead, Copy.usageMixCacheRead(bundle: bundle, locale: locale), tokens.cachedInput),
            part(.cacheWrite, Copy.usageMixCacheWrite(bundle: bundle, locale: locale), tokens.cacheWrite), part(.output, Copy.usageMixOutput(bundle: bundle, locale: locale), tokens.output),
        ],
        reasoningTitle: Copy.usageMixReasoning(bundle: bundle, locale: locale), reasoning: usageCount(tokens.reasoning, bundle: bundle, locale: locale),
        reasoningLine: Copy.usageMixInsideOutput(bundle: bundle, locale: locale)
    )
}

// MARK: Chart

public struct UsageSegment: Equatable, Identifiable {
    public var provider: String
    public var value: Double
    public var turns: Int
    public var id: String { provider }
}

/// One day of the chart (or one hour, in the last 24 hours): the providers that ran in it stacked in the order of `usageChartProviders`, in the metric of the page.
public struct UsageBar: Equatable, Identifiable {
    /// `YYYY-MM-DD`, or `YYYY-MM-DDTHH` for an hour.
    public var date: String
    /// `Nov 7`, or `3 PM` for an hour, in the person's language.
    public var label: String
    /// A bar of the last 24 hours: an hour and not a day.
    public var hourly = false
    public var segments: [UsageSegment]
    public var total: Double
    /// A Saturday or a Sunday: the chart tints its column.
    public var weekend = false
    public var id: String { date }
}

private let utcCalendar: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
    return calendar
}()

/// The host's `YYYY-MM-DD` as its day in UTC, where the host counted it.
private func day(_ date: String) -> Date? {
    let parts = date.split(separator: "-").compactMap { Int($0) }
    guard parts.count == 3 else { return nil }
    return utcCalendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
}

/// The host's `YYYY-MM-DDTHH` as its hour in UTC, where the host counted it; nil for a day's `YYYY-MM-DD`.
private func hour(_ date: String) -> Date? {
    let halves = date.split(separator: "T")
    guard halves.count == 2, let hour = Int(halves[1]), let start = day(String(halves[0])) else { return nil }
    return utcCalendar.date(byAdding: .hour, value: hour, to: start)
}

/// 1 is Sunday and 7 Saturday; the date is the host's `YYYY-MM-DD`.
private func weekday(_ date: String) -> Int? { day(date).map { utcCalendar.component(.weekday, from: $0) } }

/// A formatter of `template` ("MMMd", "EEEE") for the days of `day(_:)`, in `locale`.
private func dayFormatter(_ template: String, locale: Locale) -> DateFormatter {
    let formatter = DateFormatter()
    (formatter.locale, formatter.calendar, formatter.timeZone) = (locale, utcCalendar, utcCalendar.timeZone)
    formatter.setLocalizedDateFormatFromTemplate(template)
    return formatter
}

private func isWeekend(_ date: String) -> Bool { [1, 7].contains(weekday(date) ?? 0) }

public func usageValue(_ row: UsageRow, _ metric: UsageMetric) -> Double {
    metric == .cost ? row.costUsd : Double(usageTokenTotal(row.tokens))
}

public func usageFormat(_ value: Double, _ metric: UsageMetric, bundle: Bundle? = nil, locale: Locale = .current) -> String {
    metric == .cost ? usageMoney(value, locale: locale) : usageCount(Int(value.rounded()), bundle: bundle, locale: locale)
}

public func usageBars(_ snapshot: UsageSnapshot, metric: UsageMetric, locale: Locale = .current) -> [UsageBar] {
    let dayLabel = dayFormatter("MMMd", locale: locale)
    let hourLabel = dayFormatter("j", locale: locale)
    return snapshot.daily.map { daily in
        let segments = usageChartProviders.compactMap { provider -> UsageSegment? in
            guard let row = daily.providers[provider], row.turns > 0 else { return nil }
            return UsageSegment(provider: provider, value: usageValue(row, metric), turns: row.turns)
        }
        if let start = hour(daily.date) {
            // an hour of the last 24: no weekend band, since the bars are not days
            return UsageBar(date: daily.date, label: hourLabel.string(from: start), hourly: true, segments: segments, total: segments.map(\.value).reduce(0, +))
        }
        let label = day(daily.date).map(dayLabel.string(from:)) ?? daily.date
        return UsageBar(date: daily.date, label: label, segments: segments, total: segments.map(\.value).reduce(0, +), weekend: isWeekend(daily.date))
    }
}

public struct UsageTooltipLine: Equatable {
    /// The provider's name in the app's language.
    public var provider: String
    /// The host's own name of the provider (`claude`, `codex`, `agy`, `local`), which is what the view draws its color by.
    public var providerId: String
    public var value: String
}

public struct UsageTooltip: Equatable {
    public var title: String
    /// `Saturday`; for an hour of the last 24, its date (`Nov 7`), since the title is only the hour.
    public var weekday: String
    public var lines: [UsageTooltipLine]
    public var total: String
}

/// What the tooltip of a day says: its providers and their share in the metric, and the total; a day with no work says so in `lines`.
public func usageTooltip(_ bar: UsageBar, metric: UsageMetric, bundle: Bundle? = nil, locale: Locale = .current) -> UsageTooltip {
    let weekdayName = dayFormatter("EEEE", locale: locale)
    let dateName = dayFormatter("MMMd", locale: locale)
    let under = bar.hourly ? hour(bar.date).map(dateName.string(from:)) : day(bar.date).map(weekdayName.string(from:))
    return UsageTooltip(
        title: bar.label, weekday: under ?? "",
        lines: bar.segments.map {
            UsageTooltipLine(provider: usageProviderTitle($0.provider, bundle: bundle, locale: locale), providerId: $0.provider, value: usageFormat($0.value, metric, bundle: bundle, locale: locale))
        },
        total: usageFormat(bar.total, metric, bundle: bundle, locale: locale)
    )
}

/// Nothing was used in the period (with these filters, if any).
public func usageIsEmpty(_ snapshot: UsageSnapshot) -> Bool { snapshot.summary.turns == 0 }

// MARK: Tables

public struct UsageModelRow: Equatable, Identifiable {
    public var id: String
    public var model: String
    public var provider: String
    /// `1.2M in · 12M cache · 380K out`.
    public var detail: String
    /// `$31.20` or `$0.00 · Local`; nil for an unpriced model, which has no cost to show.
    public var cost: String?
    public var unpriced: Bool
    public var overridden: Bool
}

private func tokenDetail(_ tokens: UsageTokens, bundle: Bundle?, locale: Locale) -> String {
    Copy.usageTokenDetail(
        input: usageCount(tokens.input, bundle: bundle, locale: locale), cache: usageCount(tokens.cachedInput + tokens.cacheWrite, bundle: bundle, locale: locale),
        output: usageCount(tokens.output, bundle: bundle, locale: locale), bundle: bundle, locale: locale)
}

public func usageModelRows(_ snapshot: UsageSnapshot, bundle: Bundle? = nil, locale: Locale = .current) -> [UsageModelRow] {
    snapshot.byModel.map { model in
        let cost: String?
        switch model.costStatus {
        case .unpriced: cost = nil
        case .local: cost = Copy.usageCostLocal(cost: usageMoney(0, locale: locale), bundle: bundle, locale: locale)
        case .priced: cost = usageMoney(model.row.costUsd, locale: locale)
        }
        return UsageModelRow(
            id: "\(model.provider)/\(model.model)", model: model.model, provider: usageProviderTitle(model.provider, bundle: bundle, locale: locale),
            detail: tokenDetail(model.row.tokens, bundle: bundle, locale: locale), cost: cost, unpriced: model.costStatus == .unpriced, overridden: model.overridden
        )
    }
}

public struct UsageWorkspaceRow: Equatable, Identifiable {
    public var id: String
    /// A repository as `owner/repo`, a folder as its last two parts.
    public var name: String
    public var path: String
    /// `Epic`, `Chat` or `External`, in the app's language.
    public var source: String
    /// The host's own name of the source (`epic`, `chat`, `external`), which is what the view draws its symbol by.
    public var sourceKind: String
    public var detail: String
    public var cost: String
}

/// How many workspaces the table lists: the ones that spent the most tokens.
public let usageWorkspaceLimit = 10

/// A repository as `owner/repo`, a folder as its last two parts.
func usageWorkspaceName(_ workspace: String, bundle: Bundle?, locale: Locale) -> String {
    let parts = workspace.split(separator: "/", omittingEmptySubsequences: true)
    let name = workspace.hasPrefix("/") ? parts.suffix(2).joined(separator: "/") : workspace
    return name.isEmpty ? Copy.usageUnknown(bundle: bundle, locale: locale) : name
}

public func usageWorkspaceRows(_ snapshot: UsageSnapshot, limit: Int = usageWorkspaceLimit, bundle: Bundle? = nil, locale: Locale = .current) -> [UsageWorkspaceRow] {
    snapshot.byWorkspace.sorted { (usageTokenTotal($0.row.tokens), $0.row.costUsd) > (usageTokenTotal($1.row.tokens), $1.row.costUsd) }.prefix(limit).map { workspace in
        UsageWorkspaceRow(
            id: "\(workspace.source)/\(workspace.workspace)", name: usageWorkspaceName(workspace.workspace, bundle: bundle, locale: locale), path: workspace.workspace,
            source: usageSourceTitle(workspace.source, bundle: bundle, locale: locale), sourceKind: workspace.source,
            detail: Copy.usageTokensTurns(
                tokens: usageCount(usageTokenTotal(workspace.row.tokens), bundle: bundle, locale: locale), turns: workspace.row.turns, bundle: bundle, locale: locale),
            cost: usageMoney(workspace.row.costUsd, locale: locale)
        )
    }
}

/// The foot of the model table: the whole range's tokens and cost, and what the cost leaves out.
public func usageModelTotal(_ snapshot: UsageSnapshot, bundle: Bundle? = nil, locale: Locale = .current) -> UsageModelRow {
    let count = snapshot.byModel.count
    let unpriced = snapshot.byModel.filter { $0.costStatus == .unpriced }.count
    let title = unpriced > 0
        ? Copy.usageTotalModelsUnpriced(count: count, unpriced: unpriced, bundle: bundle, locale: locale) : Copy.usageTotalModels(count: count, bundle: bundle, locale: locale)
    return UsageModelRow(
        id: "total", model: title, provider: "", detail: tokenDetail(snapshot.summary.tokens, bundle: bundle, locale: locale),
        cost: usageMoney(snapshot.summary.costUsd, locale: locale), unpriced: false, overridden: false
    )
}

/// The foot of the workspace table: the whole range's numbers, not only the rows listed, and how many workspaces there were.
public func usageWorkspaceTotal(_ snapshot: UsageSnapshot, limit: Int = usageWorkspaceLimit, bundle: Bundle? = nil, locale: Locale = .current) -> UsageWorkspaceRow {
    let count = snapshot.byWorkspace.count
    let title = count > limit
        ? Copy.usageTotalWorkspacesTop(count: count, limit: limit, bundle: bundle, locale: locale) : Copy.usageTotalWorkspaces(count: count, bundle: bundle, locale: locale)
    return UsageWorkspaceRow(
        id: "total", name: title, path: "", source: "", sourceKind: "",
        detail: Copy.usageTokensTurns(
            tokens: usageCount(usageTokenTotal(snapshot.summary.tokens), bundle: bundle, locale: locale), turns: snapshot.summary.turns, bundle: bundle, locale: locale),
        cost: usageMoney(snapshot.summary.costUsd, locale: locale)
    )
}

// MARK: Price override

/// The form of `Unpriced · Map`, before it is sent: `local` is `$0.00`, `alias` borrows a catalog model's rates, `custom` gives its own,
/// `clear` goes back to the table. The host refuses what this refuses, but a person is told next to the field and keeps what was typed.
public struct UsageOverrideDraft: Equatable {
    public enum Mode: String, CaseIterable { case local, alias, custom, clear }
    public enum Field: Hashable { case alias, input, cachedInput, cacheWrite, output }

    /// The most the host accepts for a rate, in US dollars per million tokens.
    public static let maxRate = 10_000.0

    public var mode: Mode
    public var alias = ""
    public var input = ""
    public var cachedInput = ""
    public var cacheWrite = ""
    public var output = ""

    public init(mode: Mode = .local) { self.mode = mode }

    /// The override to send, or why each field cannot be, in the words of `bundle` and `locale`.
    public func check(model: String, catalog: [String], bundle: Bundle? = nil, locale: Locale = .current) -> UsageOverrideCheck {
        var errors: [Field: String] = [:]
        func rate(_ text: String, _ field: Field, required: Bool) -> Double? {
            let text = text.trimmingCharacters(in: .whitespaces)
            if text.isEmpty {
                if required { errors[field] = Copy.usageErrorRequired(bundle: bundle, locale: locale) }
                return nil
            }
            guard let value = Double(text), value.isFinite else { errors[field] = Copy.usageErrorNumber(bundle: bundle, locale: locale); return nil }
            guard value >= 0 else { errors[field] = Copy.usageErrorNegative(bundle: bundle, locale: locale); return nil }
            guard value <= Self.maxRate else { errors[field] = Copy.usageErrorMax(max: Int(Self.maxRate), bundle: bundle, locale: locale); return nil }
            return value
        }
        let action: UsageOverride.Action?
        switch mode {
        case .local: action = .local
        case .clear: action = .clear
        case .alias:
            let name = alias.trimmingCharacters(in: .whitespaces)
            if catalog.contains(name) { action = .alias(name) } else {
                errors[.alias] = name.isEmpty ? Copy.usageErrorChoose(bundle: bundle, locale: locale) : Copy.usageErrorNotCatalog(bundle: bundle, locale: locale)
                action = nil
            }
        case .custom:
            let rates = (rate(input, .input, required: true), rate(cachedInput, .cachedInput, required: false), rate(cacheWrite, .cacheWrite, required: false), rate(output, .output, required: true))
            if errors.isEmpty, let input = rates.0, let output = rates.3 {
                action = .rates(input: input, cachedInput: rates.1, cacheWrite: rates.2, output: output)
            } else { action = nil }
        }
        guard errors.isEmpty, let action else { return UsageOverrideCheck(override: nil, errors: errors) }
        return UsageOverrideCheck(override: UsageOverride(model: model, action: action), errors: [:])
    }
}

public struct UsageOverrideCheck: Equatable {
    public var override: UsageOverride?
    public var errors: [UsageOverrideDraft.Field: String]
}
