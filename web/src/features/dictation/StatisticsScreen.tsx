import { BarChart3Icon } from '@/components/icons';
import { useState, type ReactNode } from 'react';
import { EmptyState } from '@/components/EmptyState';
import { useAsk } from '@/components/Ask';
import { Bars, Figure } from '@/components/Bars';
import { Row, RowGroup } from '@/components/Rows';
import { Segmented } from '@/components/Segmented';
import { NumberField } from '@/components/NumberField';
import { Button } from '@/components/ui/button';
import * as copy from '../../core/copy/copy.generated.ts';
import { busiest, changeFrom, figures, hoursOfDay, records, timeSaved, type Bar, type Best, type StatisticsRange } from '../../core/dictation/statistics.ts';
import { usePreferences } from '../settings/preference-rows.tsx';
import type { SettingsProps } from '../settings/settings-props.ts';
import { useResource } from '../useResource.ts';
import { durationWords, weekday, weekWords } from './words.ts';

const locale = navigator.language;
const [LOW, HIGH] = [10, 200];
const ranges: { value: StatisticsRange; words: string }[] = [
  { value: 'day', words: copy.dictationRangeHours(locale) }, ...([7, 30, 90] as const).map((days) => ({ value: days, words: copy.dictationRangeDays(locale, { days }) })), { value: 'all', words: copy.dictationRangeAll(locale) },
];
type Metric = 'words' | 'dictations';
const number = new Intl.NumberFormat(locale);
const shortDay = new Intl.DateTimeFormat(locale, { month: 'short', day: 'numeric' });
const recordDay = new Intl.DateTimeFormat(locale, { weekday: 'short', month: 'short', day: 'numeric' });
const hourOf = (hour: number) => new Intl.DateTimeFormat(locale, { hour: 'numeric' }).format(new Date(2000, 0, 1, hour));

/** Figures side by side, with the name of what they are of. */
const Cards = ({ title, action, note, children }: { title: string; action?: ReactNode; note?: string; children: ReactNode }) => (
  <section className="flex flex-col gap-2">
    <div className="flex min-h-7 items-center gap-2 px-1"><h2 className="flex-1 text-sm font-medium">{title}</h2>{action}</div>
    <div className="grid grid-cols-2 gap-2.5 @2xl:grid-cols-4">{children}</div>
    {note && <p className="px-1 text-xs text-muted-foreground">{note}</p>}
  </section>
);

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
  const [range, setRange] = useState<StatisticsRange>(30);
  const [metric, setMetric] = useState<Metric>('words');
  const [problem, setProblem] = useState<string>();
  const counts = value?.counts ?? [];
  const now = new Date();
  const { total, before, bars } = figures(counts, range, now);
  const hours = hoursOfDay(counts, range, now);
  const week = figures(counts, 7, now);
  const best = records(counts);
  const metrics = { words: copy.dictationCardWords(locale), dictations: copy.dictationCardDictations(locale) };
  const reset = async () => {
    if ((await ask({ title: copy.dictationResetStatsTitle(locale), detail: copy.dictationResetStatsMessage(locale), action: copy.dictationResetStats(locale), destructive: true })) !== undefined) await dictation.resetStatistics().catch((error: Error) => setProblem(error.message));
  };
  const on = (one: Best | undefined) => (one ? recordDay.format(one.day) : copy.dictationNothingYet(locale));
  const setPace = (text: string) => {
    const next = Number(text);
    const isFine = Number.isInteger(next) && next >= LOW && next <= HIGH;
    setProblem(isFine ? undefined : copy.dictationTypingSpeedProblem(locale, { low: LOW, high: HIGH }));
    if (isFine) preferences.set('dictation.statistics.wpm', next);
  };
  const mostWords = busiest(week.bars);
  const mostInHour = Math.max(...hours.dictations, 1);
  const saved = timeSaved(total, pace);
  const isEmpty = value !== undefined && counts.length === 0;
  const barsOf = (some: Bar[], which: Metric) => some.map((bar) => ({ key: bar.at.toISOString(), value: bar[which], words: `${range === 'day' ? hourOf(bar.at.getHours()) : shortDay.format(bar.at)} · ${which === 'words' ? copy.dictationWordsCount(locale, { count: bar.words }) : copy.dictationCount(locale, { count: bar.dictations })}` }));
  const most = Math.max(...bars.map((bar) => bar[metric]));
  return (
    <>
      {isEmpty ? <RowGroup><EmptyState icon={<BarChart3Icon />} title={copy.dictationNoStats(locale)} line={copy.dictationNoStatsLine(locale)} /></RowGroup> : (
        <>
          <Cards title={copy.dictationGroupOverview(locale)} action={<Segmented label={copy.usageFilterRange(locale)} value={range} choices={ranges} choose={(next) => setRange(next)} />}>
            <Figure name={metrics.dictations} value={number.format(total.dictations)} note={changeWords(before?.dictations, total.dictations)} />
            <Figure name={metrics.words} value={number.format(total.words)} note={changeWords(before?.words, total.words)} />
            <Figure name={copy.dictationCardSpeaking(locale)} value={durationWords(total.seconds)} note={changeWords(before?.seconds, total.seconds)} />
            <Figure isMain name={copy.dictationCardSaved(locale)} value={durationWords(saved)} note={changeWords(before && timeSaved(before, pace), saved)} />
          </Cards>
          <RowGroup title={(range === 'day' ? copy.dictationPerHour : copy.dictationPerDay)(locale, { metric: metrics[metric] })} action={<Segmented label={copy.usageFilterMetric(locale)} value={metric} choices={Object.entries(metrics).map(([value, words]) => ({ value: value as Metric, words }))} choose={(next) => setMetric(next)} />}>
            <div className="p-4 pb-8"><Bars className="h-36" label={metrics[metric]} scale={most > 1 ? [number.format(most), number.format(Math.round(most / 2))] : undefined} bars={barsOf(bars, metric).map((bar, at) => ({ ...bar, isMarked: bar.value === most, name: at % Math.ceil(bars.length / 5) === 0 ? (range === 'day' ? hourOf(bars[at]!.at.getHours()) : shortDay.format(bars[at]!.at)) : undefined }))} /></div>
          </RowGroup>
          <RowGroup title={copy.dictationGroupHours(locale)}>
            <div className="flex flex-col gap-1 p-4 text-xs text-muted-foreground">
              <ul aria-label={copy.dictationHoursLabel(locale)} className="flex gap-0.5">{hours.dictations.map((count, hour) => {
                const words = copy.dictationHourHelp(locale, { hour: hourOf(hour), count });
                return <li key={hour} title={words} aria-label={words} className="h-8.5 flex-1 rounded-sm bg-primary" style={{ opacity: 0.08 + (0.92 * count) / mostInHour }} />;
              })}</ul>
              <div aria-hidden className="grid grid-cols-4 text-[0.625rem]">{[0, 6, 12, 18].map((hour) => <span key={hour}>{hour}</span>)}</div>
              <p className="mt-1">{hours.busiest === undefined ? copy.dictationHoursNone(locale) : copy.dictationHoursBusiest(locale, { hour: hourOf(hours.busiest) })}</p>
            </div>
          </RowGroup>
          <RowGroup title={copy.dictationGroupWeek(locale)}>
            <div className="flex flex-col gap-3 p-4 pb-8 text-xs">
              <p>{weekWords(week, pace)}</p>
              <Bars className="h-14" label={copy.dictationWeekChartLabel(locale)} bars={barsOf(week.bars, 'words').map((bar, at) => ({ ...bar, isMarked: week.bars[at] === mostWords, name: weekday('short', week.bars[at]!.at) }))} />
            </div>
          </RowGroup>
          <Cards title={copy.dictationGroupRecords(locale)} note={copy.dictationRecordsFooter(locale)}>
            <Figure name={copy.dictationRecordMostDictations(locale)} value={number.format(best.dictations?.value ?? 0)} note={on(best.dictations)} />
            <Figure name={copy.dictationRecordMostWords(locale)} value={number.format(best.words?.value ?? 0)} note={on(best.words)} />
            <Figure name={copy.dictationRecordLongest(locale)} value={durationWords(best.longest?.value ?? 0)} note={on(best.longest)} />
            <Figure name={copy.dictationRecordStreak(locale)} value={copy.dictationStreakDays(locale, { days: best.streak })} note={copy.dictationDaysInARow(locale)} />
          </Cards>
        </>
      )}
      <RowGroup title={copy.dictationGroupStatsSettings(locale)}>
        <Row title={copy.dictationTypingSpeed(locale)} detail={copy.dictationTypingSpeedDetail(locale)} problem={problem}><NumberField label={copy.dictationTypingSpeedField(locale)} value={pace} least={LOW} most={HIGH} by={5} unit={copy.dictationWordsPerMinute(locale)} save={setPace} /></Row>
        <Row title={copy.dictationResetStats(locale)} detail={copy.dictationResetStatsDetail(locale)}><Button size="sm" variant="destructive" className="rounded-full" onClick={() => void reset()}>{copy.dictationResetStatsButton(locale)}</Button></Row>
      </RowGroup>
    </>
  );
}
