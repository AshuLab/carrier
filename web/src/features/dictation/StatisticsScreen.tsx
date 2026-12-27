import { useState } from 'react';
import { useAsk } from '@/components/Ask';
import { Bars, Figure } from '@/components/Bars';
import { Row, RowGroup } from '@/components/Rows';
import { SaveField } from '@/components/SaveField';
import { Button } from '@/components/ui/button';
import { Empty, EmptyDescription, EmptyHeader, EmptyTitle } from '@/components/ui/empty';
import { ToggleGroup, ToggleGroupItem } from '@/components/ui/toggle-group';
import * as copy from '../../core/copy/copy.generated.ts';
import { busiest, changeFrom, figures, hoursOfDay, records, timeSaved, type Best, type StatisticsRange } from '../../core/dictation/statistics.ts';
import { usePreferences } from '../settings/preference-rows.tsx';
import type { SettingsProps } from '../settings/settings-props.ts';
import { useResource } from '../useResource.ts';
import { durationWords } from './words.ts';

const locale = navigator.language;
const [LOW, HIGH] = [10, 200];
const ranges: { value: StatisticsRange; words: string }[] = [
  { value: 'day', words: copy.dictationRangeHours(locale) }, ...([7, 30, 90] as const).map((days) => ({ value: days, words: copy.dictationRangeDays(locale, { days }) })), { value: 'all', words: copy.dictationRangeAll(locale) },
];
type Metric = 'words' | 'dictations';
const number = new Intl.NumberFormat(locale);
const shortDay = new Intl.DateTimeFormat(locale, { month: 'short', day: 'numeric' });
const hourOf = (hour: number) => new Intl.DateTimeFormat(locale, { hour: 'numeric' }).format(new Date(2000, 0, 1, hour));

function changeWords(before: number | undefined, now: number): string | undefined {
  const percent = changeFrom(before, now);
  if (percent === undefined) return undefined;
  return percent === 0 ? copy.dictationChangeNone(locale) : copy.dictationChange(locale, { direction: percent > 0 ? 'up' : 'down', percent: Math.abs(percent) });
}

/** The figures of what was dictated. They hold no text. */
export function StatisticsScreen({ preferences, dictation }: SettingsProps) {
  const { 'dictation.statistics.wpm': pace } = usePreferences(preferences);
  const { value } = useResource(dictation.kept);
  const ask = useAsk();
  const [range, setRange] = useState<StatisticsRange>(7);
  const [metric, setMetric] = useState<Metric>('words');
  const [problem, setProblem] = useState<string>();
  const counts = value?.counts ?? [];
  if (value && counts.length === 0) return <Empty><EmptyHeader><EmptyTitle>{copy.dictationNoStats(locale)}</EmptyTitle><EmptyDescription>{copy.dictationNoStatsLine(locale)}</EmptyDescription></EmptyHeader></Empty>;
  const now = new Date();
  const { total, before, bars } = figures(counts, range, now);
  const hours = hoursOfDay(counts, range, now);
  const week = figures(counts, 7, now);
  const best = records(counts);
  const metrics = { words: copy.dictationCardWords(locale), dictations: copy.dictationCardDictations(locale) };
  const reset = async () => {
    if ((await ask({ title: copy.dictationResetStatsTitle(locale), detail: copy.dictationResetStatsMessage(locale), action: copy.dictationResetStats(locale), destructive: true })) !== undefined) await dictation.resetStatistics().catch((error: Error) => setProblem(error.message));
  };
  const record = (title: string, one: Best | undefined, words: (value: number) => string) => one && <Row title={title} detail={shortDay.format(one.day)}><span className="tabular-nums">{words(one.value)}</span></Row>;
  const setPace = (text: string) => {
    const next = Number(text);
    const isFine = Number.isInteger(next) && next >= LOW && next <= HIGH;
    setProblem(isFine ? undefined : copy.dictationTypingSpeedProblem(locale, { low: LOW, high: HIGH }));
    if (isFine) preferences.set('dictation.statistics.wpm', next);
  };
  const favourite = busiest(week.bars);
  const weekPercent = changeFrom(week.before?.words, week.total.words);
  return (
    <>
      <RowGroup title={copy.dictationGroupOverview(locale)} className="divide-y-0 border-0 bg-transparent" action={
        <ToggleGroup size="sm" variant="outline" spacing={0} value={[String(range)]} onValueChange={([next]) => setRange(ranges.find((one) => String(one.value) === next)?.value ?? range)}>{ranges.map((one) => <ToggleGroupItem key={one.value} value={String(one.value)}>{one.words}</ToggleGroupItem>)}</ToggleGroup>
      }>
        <div className="grid grid-cols-2 gap-3 lg:grid-cols-4">
          <Figure name={metrics.dictations} value={number.format(total.dictations)} note={changeWords(before?.dictations, total.dictations)} />
          <Figure name={metrics.words} value={number.format(total.words)} note={changeWords(before?.words, total.words)} />
          <Figure name={copy.dictationCardSpeaking(locale)} value={durationWords(total.seconds)} note={changeWords(before?.seconds, total.seconds)} />
          <Figure name={copy.dictationCardSaved(locale)} value={durationWords(timeSaved(total, pace))} />
        </div>
        <div className="mt-3 rounded-xl border bg-card p-4">
          <div className="mb-3 flex items-center justify-between text-xs text-muted-foreground">
            {(range === 'day' ? copy.dictationPerHour : copy.dictationPerDay)(locale, { metric: metrics[metric] })}
            <ToggleGroup size="sm" spacing={0} value={[metric]} onValueChange={([next]) => next && setMetric(next as Metric)}>{Object.entries(metrics).map(([one, words]) => <ToggleGroupItem key={one} value={one}>{words}</ToggleGroupItem>)}</ToggleGroup>
          </div>
          <Bars label={metrics[metric]} bars={bars.map((bar) => ({ key: bar.at.toISOString(), value: bar[metric], words: `${range === 'day' ? hourOf(bar.at.getHours()) : shortDay.format(bar.at)} · ${metric === 'words' ? copy.dictationWordsCount(locale, { count: bar.words }) : copy.dictationCount(locale, { count: bar.dictations })}` }))} />
        </div>
      </RowGroup>
      <RowGroup title={copy.dictationGroupHours(locale)} note={hours.busiest === undefined ? copy.dictationHoursNone(locale) : copy.dictationHoursBusiest(locale, { hour: hourOf(hours.busiest) })}>
        <div className="p-4"><Bars className="h-16" label={copy.dictationHoursLabel(locale)} bars={hours.dictations.map((count, hour) => ({ key: String(hour), value: count, isMarked: hour === hours.busiest, words: copy.dictationHourHelp(locale, { hour: hourOf(hour), count }) }))} /></div>
      </RowGroup>
      <RowGroup title={copy.dictationGroupWeek(locale)}>
        <Row title={week.total.dictations === 0 ? copy.dictationWeekNone(locale) : `${copy.dictationWordsCount(locale, { count: week.total.words })} · ${copy.dictationCount(locale, { count: week.total.dictations })}`} detail={favourite && copy.dictationWeekBusiest(locale, { weekday: new Intl.DateTimeFormat(locale, { weekday: 'long' }).format(favourite.at) })}>{weekPercent !== undefined && <span className="text-xs text-muted-foreground">{changeWords(week.before?.words, week.total.words)}</span>}</Row>
      </RowGroup>
      <RowGroup title={copy.dictationGroupRecords(locale)} note={copy.dictationRecordsFooter(locale)}>
        {record(copy.dictationRecordMostDictations(locale), best.dictations, (count) => copy.dictationCount(locale, { count }))}
        {record(copy.dictationRecordMostWords(locale), best.words, (count) => copy.dictationWordsCount(locale, { count }))}
        {record(copy.dictationRecordLongest(locale), best.longest, durationWords)}
        <Row title={copy.dictationRecordStreak(locale)} detail={copy.dictationDaysInARow(locale)}>{copy.dictationStreakDays(locale, { days: best.streak })}</Row>
      </RowGroup>
      <RowGroup title={copy.dictationGroupStatsSettings(locale)}>
        <Row title={copy.dictationTypingSpeed(locale)} detail={copy.dictationTypingSpeedDetail(locale)} problem={problem}><SaveField label={copy.dictationTypingSpeedField(locale)} className="w-20" inputMode="numeric" value={String(pace)} save={setPace} /><span className="text-xs text-muted-foreground">{copy.dictationWordsPerMinute(locale)}</span></Row>
        <Row title={copy.dictationResetStats(locale)} detail={copy.dictationResetStatsDetail(locale)}><Button size="sm" variant="outline" onClick={() => void reset()}>{copy.dictationResetStatsButton(locale)}</Button></Row>
      </RowGroup>
    </>
  );
}
