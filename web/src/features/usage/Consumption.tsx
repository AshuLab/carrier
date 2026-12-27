import { ChartNoAxesColumnIcon } from '@/components/icons';
import { useEffect, useState } from 'react';
import { Bars, Figure } from '@/components/Bars';
import { ChoiceSelect } from '@/components/ChoiceSelect';
import { EmptyState } from '@/components/EmptyState';
import { RowGroup } from '@/components/Rows';
import { Segmented } from '@/components/Segmented';
import { Button } from '@/components/ui/button';
import { Input } from '@/components/ui/input';
import * as copy from '../../core/copy/copy.generated.ts';
import { tokenMix, usageRecords, valueOf, type Metric } from '../../core/usage/figures.ts';
import { isFiltering, type UsageFilter, type UsageState, type UsageStore } from '../../core/usage/usage.ts';
import { tokenWords } from '../chat/figures.ts';
import { UsageFigures } from './UsageFigures.tsx';
import { UsageTables } from './UsageTables.tsx';
import { bucketWords, money, percent, providerColors, providerName, providers, workspaceName } from './usage-words.ts';

const locale = navigator.language;
const SEARCH_WAIT_MS = 350;
type Value = NonNullable<UsageState['value']>;
type Props = { usage: UsageStore; filter: UsageFilter; value: Value };

/** What was used in the days that are looked at: the filters, the figures, the days, the models and the places. */
export function Consumption({ usage, filter, value }: Props) {
  const [metric, setMetric] = useState<Metric>('tokens');
  const days = filter.days ?? 30;
  const isEmpty = value.summary.turns === 0;
  const metrics = (['cost', 'tokens'] as const).map((one) => ({ value: one, words: copy.usageMetricName(locale, { metric: one }) }));
  return (
    <>
      <div className="flex flex-wrap items-center gap-2">
        <Segmented label={copy.usageFilterMetric(locale)} value={metric} choices={metrics} choose={(next) => setMetric(next)} />
        <Segmented label={copy.usageFilterRange(locale)} value={days} choices={([1, 7, 14, 30, 90] as const).map((one) => ({ value: one, words: one === 1 ? copy.usageRangeHours(locale, { hours: 24 }) : copy.usageRangeDays(locale, { days: one }) }))} choose={(next) => void usage.filter({ days: next })} />
        <ChoiceSelect label={copy.usageFilterProvider(locale)} value={filter.provider ?? 'all'} choices={[{ value: 'all' as const, words: copy.usageAllProviders(locale) }, ...providers.map((one) => ({ value: one, words: providerName(one) }))]} choose={(provider) => void usage.filter({ provider })} />
        <ChoiceSelect label={copy.usageFilterSource(locale)} value={filter.source ?? 'all'} choices={[{ value: 'all' as const, words: copy.usageAllSources(locale) }, ...(['epic', 'chat', 'external'] as const).map((which) => ({ value: which, words: copy.usageSourceName(locale, { which }) }))]} choose={(source) => void usage.filter({ source })} />
        <Search key={filter.search === undefined ? 'none' : 'some'} given={filter.search ?? ''} search={(search) => void usage.filter({ search })} />
      </div>
      <UsageFigures value={value} metric={metric} days={days} />
      {isEmpty || <TokenMix value={value} />}
      <Chart {...{ value, metric, days, isEmpty }} isNarrowed={isFiltering(filter)} clear={() => void usage.clearFilters()} showTokens={() => setMetric('tokens')} />
      {isEmpty || <Records value={value} />}
      <UsageTables usage={usage} value={value} />
    </>
  );
}

function Search({ given, search }: { given: string; search(words: string): void }) {
  const [words, setWords] = useState(given);
  useEffect(() => {
    if (words === given) return;
    const timer = setTimeout(() => search(words), SEARCH_WAIT_MS);
    return () => clearTimeout(timer);
  }, [words]);
  return <Input type="search" className="h-7 min-w-40 flex-1" aria-label={copy.usageSearch(locale)} placeholder={copy.usageSearch(locale)} value={words} onChange={({ target }) => setWords(target.value)} />;
}

const mixes = {
  freshInput: { words: copy.usageMixFresh(locale), color: 'bg-chart-1' }, cacheRead: { words: copy.usageMixCacheRead(locale), color: 'bg-chart-2' }, cacheWrite: { words: copy.usageMixCacheWrite(locale), color: 'bg-chart-3' }, output: { words: copy.usageMixOutput(locale), color: 'bg-sky-500' },
};
function TokenMix({ value }: { value: Value }) {
  const { parts, reasoning } = tokenMix(value);
  const column = (title: string, tokens: number, line: string, color?: string) => (
    <div key={title} className="flex min-w-0 flex-col">
      <span className="flex items-center gap-1.5 text-xs text-muted-foreground">{color && <span className={`size-2 rounded-full ${color}`} />}{title}</span><span className="font-semibold tabular-nums">{tokenWords(tokens)}</span><span className="truncate text-xs text-muted-foreground">{line}</span>
    </div>
  );
  return (
    <RowGroup title={copy.usageGroupMix(locale)} className="flex flex-col gap-4 divide-y-0 p-4">
      <div aria-hidden className="flex h-3 gap-px overflow-hidden rounded-full">{parts.map(({ kind, share }) => <span key={kind} className={mixes[kind].color} style={{ width: `${share * 100}%` }} />)}</div>
      <div className="grid grid-cols-2 gap-4 md:grid-cols-5">
        {parts.map(({ kind, tokens, share }) => column(mixes[kind].words, tokens, copy.usageMixOfTokens(locale, { share: percent(share, 1) }), mixes[kind].color))}
        {column(copy.usageMixReasoning(locale), reasoning, copy.usageMixInsideOutput(locale))}
      </div>
    </RowGroup>
  );
}

type ChartProps = { value: Value; metric: Metric; days: number; isEmpty: boolean; isNarrowed: boolean; clear(): void; showTokens(): void };
function Chart({ value: { daily }, metric, days, isEmpty, isNarrowed, clear, showTokens }: ChartProps) {
  const isHourly = days === 1;
  const said = metric === 'cost' ? money : tokenWords;
  const bars = daily.map((day) => {
    const parts = providers.flatMap((one) => {
      const row = day.providers[one];
      return row === undefined || row.turns === 0 ? [] : [{ value: valueOf(row, metric), color: providerColors[one], words: `${providerName(one)} ${said(valueOf(row, metric))}` }];
    });
    const total = parts.reduce((all, part) => all + part.value, 0);
    const name = bucketWords(day.date, true);
    return { key: day.date, value: total, parts, words: parts.length === 0 ? copy.usageChartDayNoUse(locale, { day: name }) : [name, ...parts.map(({ words }) => words), ...(parts.length > 1 ? [`${copy.usageTooltipTotal(locale)} ${said(total)}`] : [])].join('\n') };
  });
  const most = Math.max(...bars.map(({ value }) => value), 0);
  const seen = providers.filter((one) => daily.some((day) => (day.providers[one]?.turns ?? 0) > 0));
  const icon = <ChartNoAxesColumnIcon />;
  return (
    <RowGroup title={(isHourly ? copy.usageChartTitleHourly : copy.usageChartTitle)(locale, { metric })} className="divide-y-0 p-4">
      {isEmpty && isNarrowed && <EmptyState icon={icon} title={copy.usageNoMatchTitle(locale)} line={isHourly ? copy.usageNoMatchLineHours(locale) : copy.usageNoMatchLine(locale, { days })}><Button variant="outline" size="sm" onClick={clear}>{copy.usageClearFilters(locale)}</Button></EmptyState>}
      {isEmpty && isNarrowed === false && <EmptyState icon={icon} title={isHourly ? copy.usageNoUsageTitleHours(locale) : copy.usageNoUsageTitle(locale, { days })} line={copy.usageNoUsageLine(locale)} />}
      {isEmpty === false && most === 0 && <EmptyState icon={icon} title={copy.usageNoCostTitle(locale)} line={copy.usageNoCostLine(locale)}><Button variant="outline" size="sm" onClick={showTokens}>{copy.usageShowTokens(locale)}</Button></EmptyState>}
      {most > 0 && (
        <>
          <p className="mb-1 text-xs text-muted-foreground tabular-nums">{said(most)}</p>
          <Bars className="h-44 border-y" label={(isHourly ? copy.usageChartLabelHourly : copy.usageChartLabel)(locale, { metric })} bars={bars} />
          <div className="mt-1 flex justify-between text-xs text-muted-foreground"><span>{bucketWords(daily[0]!.date)}</span><span className="flex gap-4">{seen.map((one) => <span key={one} className="flex items-center gap-1.5"><span className="size-2 rounded-full" style={{ backgroundColor: providerColors[one] }} />{providerName(one)}</span>)}</span><span>{bucketWords(daily.at(-1)!.date)}</span></div>
        </>
      )}
    </RowGroup>
  );
}

function Records({ value }: { value: Value }) {
  const { hourly, busiest, costliest, spender, streak } = usageRecords(value);
  const unit = hourly ? 'hour' : 'day';
  const nothing = copy.usageRecordNothing(locale);
  return (
    <RowGroup title={copy.usageGroupRecords(locale)} className="grid grid-cols-2 gap-3 divide-y-0 border-0 bg-transparent lg:grid-cols-4">
      <Figure name={copy.usageRecordBusiest(locale, { unit })} value={busiest ? tokenWords(busiest.tokens) : '—'} note={busiest ? bucketWords(busiest.date, true) : nothing} />
      <Figure name={copy.usageRecordCostliest(locale, { unit })} value={costliest ? money(costliest.costUsd) : '—'} note={costliest ? bucketWords(costliest.date, true) : nothing} />
      <Figure name={copy.usageRecordWorkspace(locale)} value={spender ? workspaceName(spender.workspace) : '—'} note={spender ? money(spender.costUsd) : nothing} />
      <Figure name={copy.usageRecordStreak(locale)} value={copy.usageRecordStreakValue(locale, { unit, count: streak })} note={copy.usageRecordInARow(locale)} />
    </RowGroup>
  );
}
