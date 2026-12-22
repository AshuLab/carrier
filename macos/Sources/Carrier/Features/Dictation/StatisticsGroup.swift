import CarrierUI
import Charts
import CarrierCore
import SwiftUI

/// The Statistics screen of the Dictation page, a group for each thing it shows: the range and four figures, a chart by day, the hours of the day, the week
/// against the one before, the records, and the settings (typing speed, Reset statistics).
struct StatisticsGroup: View {
    var dictation = DictationController.shared
    @AppStorage(Preference.dictationStatisticsWpm) private var wpm
    @State private var range = StatisticsRange.month
    @State private var metric = StatisticsMetric.words
    @State private var confirmingReset = false
    @State private var unparsable: Set<String> = []

    var body: some View {
        let records = dictation.records
        Group {
            if records.counts.isEmpty {
                SettingsGroup(title: "") {
                    EmptyStateView(
                        icon: .chartBar, title: Copy.dictationNoStats(), line: Copy.dictationNoStatsLine()
                    )
                    .frame(minHeight: 220)
                }
            } else {
                let speed = min(max(wpm, AppPreferences.dictationTypingSpeedRange.lowerBound), AppPreferences.dictationTypingSpeedRange.upperBound)
                let figures = dictationFigures(records.counts, range: range, now: Date())
                SettingsGroup(id: "overview", title: Copy.dictationGroupOverview(), card: false, accessory: {
                    SegmentedChoice(options: StatisticsRange.allCases.map { (value: $0, title: $0.title(), icon: nil) }, selection: $range)
                }, content: { cards(figures, wpm: speed) })
                let hourly = range == .day
                SettingsGroup(title: hourly ? Copy.dictationPerHour(metric: metric.title()) : Copy.dictationPerDay(metric: metric.title()), accessory: {
                    SegmentedChoice(options: StatisticsMetric.allCases.map { (value: $0, title: $0.title(), icon: nil) }, selection: $metric)
                }, content: { StatisticsChart(days: figures.days, metric: metric, hourly: hourly).padding(.vertical, Tokens.Space.s8) })
                SettingsGroup(id: "by-hour-of-the-day", title: Copy.dictationGroupHours()) { hoursContent(dictationHours(records.counts, range: range, now: Date())) }
                SettingsGroup(id: "this-week", title: Copy.dictationGroupWeek()) { weekContent(dictationFigures(records.counts, range: .week, now: Date()), wpm: speed) }
                recordsGroup(statisticsRecords(records.counts))
            }
            settings
        }
        .alert(Copy.dictationResetStatsTitle(), isPresented: $confirmingReset) {
            Button(Copy.dictationCancel(), role: .cancel) {}
            Button(Copy.dictationReset(), role: .destructive) { records.resetStatistics() }
        } message: {
            Text(Copy.dictationResetStatsMessage())
        }
    }

    private func cards(_ figures: DictationFigures, wpm: Int) -> some View {
        let now = figures.current
        let before = figures.previous
        let saved = now.saved(wpm: wpm).inSeconds
        return StatisticsCards([
            StatisticsFigure(title: Copy.dictationCardDictations(), value: now.dictations.formatted(), line: statisticsChange(Double(now.dictations), from: before.map { Double($0.dictations) })),
            StatisticsFigure(title: Copy.dictationCardWords(), value: now.words.formatted(), line: statisticsChange(Double(now.words), from: before.map { Double($0.words) })),
            StatisticsFigure(title: Copy.dictationCardSpeaking(), value: statisticsDuration(now.seconds), line: statisticsChange(now.seconds, from: before?.seconds)),
            StatisticsFigure(
                title: Copy.dictationCardSaved(), value: statisticsDuration(saved), line: statisticsChange(saved, from: before.map { $0.saved(wpm: wpm).inSeconds }), highlighted: true),
        ])
    }

    /// 24 cells, one per hour, as strong as the dictations of that hour, and the line that says the hour the person dictates most.
    private func hoursContent(_ hours: DictationHours) -> some View {
        let most = max(hours.dictations.max() ?? 0, 1)
        let line = statisticsHoursLine(hours)
        return VStack(alignment: .leading, spacing: Tokens.Space.s4) {
            HStack(spacing: Tokens.Space.s2) {
                ForEach(0..<24, id: \.self) { hour in
                    RoundedRectangle(cornerRadius: Tokens.Radius.tiny).fill(.tint.opacity(0.08 + 0.92 * Double(hours.dictations[hour]) / Double(most)))
                        .frame(height: 34).help(Copy.dictationHourHelp(hour: String(format: "%02d:00", hour), count: hours.dictations[hour]))
                }
            }
            HStack(spacing: Tokens.Space.none) {
                ForEach([0, 6, 12, 18], id: \.self) { hour in
                    Text("\(hour)").frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .scaledFont(10).foregroundStyle(.secondary)
            Text(line).scaledFont(11).foregroundStyle(.secondary).padding(.top, Tokens.Space.s4)
        }
        .padding(.vertical, Tokens.Space.s6).frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore).accessibilityLabel(Copy.dictationHoursLabel()).accessibilityValue(line)
    }

    /// The last 7 days against the 7 before, in a sentence and a small chart of the words of each day.
    private func weekContent(_ week: DictationFigures, wpm: Int) -> some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s8) {
            Text(weeklySummary(week, wpm: wpm)).scaledFont(12).fixedSize(horizontal: false, vertical: true)
            WeekChart(days: week.days)
        }
        .padding(.vertical, Tokens.Space.s6).frame(maxWidth: .infinity, alignment: .leading)
    }

    private func recordsGroup(_ records: StatisticsRecords) -> some View {
        func on(_ day: Date?) -> String { day?.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()) ?? Copy.dictationNothingYet() }
        return SettingsGroup(id: "records", title: Copy.dictationGroupRecords(), footer: Copy.dictationRecordsFooter(), card: false) {
            StatisticsCards([
                StatisticsFigure(title: Copy.dictationRecordMostDictations(), value: (records.mostDictations?.value ?? 0).formatted(), line: on(records.mostDictations?.day)),
                StatisticsFigure(title: Copy.dictationRecordMostWords(), value: (records.mostWords?.value ?? 0).formatted(), line: on(records.mostWords?.day)),
                StatisticsFigure(title: Copy.dictationRecordLongest(), value: statisticsDuration(records.longest?.value ?? 0), line: on(records.longest?.day)),
                StatisticsFigure(title: Copy.dictationRecordStreak(), value: Copy.dictationStreakDays(days: records.streak), line: Copy.dictationDaysInARow()),
            ])
        }
    }

    private var settings: some View {
        SettingsGroup(id: "statistics-settings", title: Copy.dictationGroupStatsSettings()) {
            SettingsTabRow(
                id: "typing-speed", title: Copy.dictationTypingSpeed(), detail: Copy.dictationTypingSpeedDetail(), first: true,
                problem: unparsable.isEmpty
                    ? nil
                    : Copy.dictationTypingSpeedProblem(
                        low: AppPreferences.dictationTypingSpeedRange.lowerBound, high: AppPreferences.dictationTypingSpeedRange.upperBound)
            ) {
                // the counter of Behavior's numbers: a number between the range's ends, − and + by 5; text that is not one keeps the last good value
                HStack(spacing: Tokens.Space.s6) {
                    NumberField(
                        key: Copy.dictationTypingSpeedField(), value: $wpm, unparsable: $unparsable,
                        parse: { Int($0).flatMap { AppPreferences.dictationTypingSpeedRange.contains($0) ? $0 : nil } }, format: { String($0) },
                        // a click goes to the end of the range when 5 would pass it, and nowhere when it is already there
                        step: { value, direction in
                            let range = AppPreferences.dictationTypingSpeedRange
                            let next = min(max(value + direction * 5, range.lowerBound), range.upperBound)
                            return next == value ? nil : next
                        })
                    Text(Copy.dictationWordsPerMinute()).scaledFont(11).foregroundStyle(.secondary)
                }
            }
            SettingsTabRow(id: "reset-statistics", title: Copy.dictationResetStats(), detail: Copy.dictationResetStatsDetail()) {
                Button(role: .destructive) { confirmingReset = true } label: { Text(Copy.dictationResetStatsButton()) }
                    .buttonStyle(CarrierButtonStyle())
            }
        }
    }
}

enum StatisticsMetric: CaseIterable {
    case words, dictations

    func title() -> String { self == .words ? Copy.dictationCardWords() : Copy.dictationCardDictations() }
}

/// A bar a day for the range (an hour for the last 24), the one with the most in the accent.
private struct StatisticsChart: View {
    let days: [StatisticsDay]
    let metric: StatisticsMetric
    let hourly: Bool

    private func value(_ day: StatisticsDay) -> Int { metric == .words ? day.words : day.dictations }

    var body: some View {
        let most = days.map(value).max() ?? 0
        Chart(days) { day in
            BarMark(x: .value(hourly ? Copy.dictationChartHour() : Copy.dictationChartDay(), day.day, unit: hourly ? .hour : .day), y: .value(metric.title(), value(day)))
                .foregroundStyle(.tint.opacity(value(day) == most && most > 0 ? 1 : 0.7))
                .accessibilityLabel(day.day.formatted(hourly ? .dateTime.weekday(.wide).hour() : .dateTime.weekday(.wide).month().day()))
                .accessibilityValue(metric == .words ? Copy.dictationWordsCount(count: value(day)) : Copy.dictationCount(count: value(day)))
        }
        // centered only with a label per day: a bar fills its whole day, so the label goes under the middle of it. Centering puts a label in the middle of
        // its whole step, so with a step of several hours or days it starts where its mark is
        .chartXAxis { AxisMarks(values: .automatic(desiredCount: 6)) { _ in AxisValueLabel(format: hourly ? .dateTime.hour() : .dateTime.month(.abbreviated).day(), centered: hourly == false && days.count <= 7) } }
        .frame(height: 150)
        .accessibilityLabel(hourly ? Copy.dictationPerHour(metric: metric.title()) : Copy.dictationPerDay(metric: metric.title()))
    }
}

/// A small bar a day for the last 7 days, the busiest day in the full accent.
private struct WeekChart: View {
    let days: [StatisticsDay]

    var body: some View {
        let busiest = busiestDay(days)?.day
        Chart(days) { day in
            BarMark(x: .value(Copy.dictationChartDay(), day.day, unit: .day), y: .value(Copy.dictationCardWords(), day.words))
                .foregroundStyle(.tint.opacity(day.day == busiest ? 1 : 0.6))
                .accessibilityLabel(day.day.formatted(.dateTime.weekday(.wide).month().day()))
                .accessibilityValue(Copy.dictationWordsCount(count: day.words))
        }
        .chartXAxis { AxisMarks(values: .stride(by: .day)) { _ in AxisValueLabel(format: .dateTime.weekday(.abbreviated), centered: true) } }
        .chartYAxis(.hidden)
        .frame(height: 70)
        .accessibilityLabel(Copy.dictationWeekChartLabel())
    }
}
