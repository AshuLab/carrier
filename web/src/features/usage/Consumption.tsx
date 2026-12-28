import { useEffect, useState } from 'react';
import { Figure, Figures } from '@/components/Bars';
import { ChoiceSelect } from '@/components/ChoiceSelect';
import { CoinIcon, HashIcon } from '@/components/icons';
import { RowGroup, SectionLabel } from '@/components/Rows';
import { Segmented } from '@/components/Segmented';
import { SearchField } from '@/components/SearchField';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import { tokenMix, usageRecords, type Metric } from '../../core/usage/figures.ts';
import { isFiltering, type UsageFilter, type UsageState, type UsageStore } from '../../core/usage/usage.ts';
import { tokenWords } from '../chat/figures.ts';
import { UsageChart } from './UsageChart.tsx';
import { UsageFigures } from './UsageFigures.tsx';
import { UsageTables } from './UsageTables.tsx';
import { bucketWords, money, percent, providerName, providers, workspaceName } from './usage-words.ts';

const locale = navigator.language;
const SEARCH_WAIT_MS = 350;
type Value = NonNullable<UsageState['value']>;
type Props = { usage: UsageStore; filter: UsageFilter; value: Value };

/** What was used in the days that are looked at: the filters, the figures, the days, the models and the places. */
export function Consumption({ usage, filter, value }: Props) {
  const [metric, setMetric] = useState<Metric>('tokens');
  const days = filter.days ?? 30;
  const isEmpty = value.summary.turns === 0;
  const metrics = (['cost', 'tokens'] as const).map((one) => ({ value: one, words: <>{one === 'cost' ? <CoinIcon /> : <HashIcon />}{copy.usageMetricName(locale, { metric: one })}</> }));
  return (
    <div className="flex flex-col gap-3.5">
      <div className="flex flex-wrap items-center gap-x-4 gap-y-2">
        <div className="flex flex-wrap gap-2">
        <Segmented label={copy.usageFilterMetric(locale)} value={metric} choices={metrics} choose={(next) => setMetric(next)} />
        <Segmented label={copy.usageFilterRange(locale)} value={days} choices={([1, 7, 14, 30, 90] as const).map((one) => ({ value: one, words: one === 1 ? copy.usageRangeHours(locale, { hours: 24 }) : copy.usageRangeDays(locale, { days: one }) }))} choose={(next) => void usage.filter({ days: next })} />
        </div>
        <ChoiceSelect label={copy.usageFilterProvider(locale)} value={filter.provider ?? 'all'} choices={[{ value: 'all' as const, words: copy.usageAllProviders(locale) }, ...providers.map((one) => ({ value: one, words: providerName(one) }))]} choose={(provider) => void usage.filter({ provider })} />
        <ChoiceSelect label={copy.usageFilterSource(locale)} value={filter.source ?? 'all'} choices={[{ value: 'all' as const, words: copy.usageAllSources(locale) }, ...(['epic', 'chat', 'external'] as const).map((which) => ({ value: which, words: copy.usageSourceName(locale, { which }) }))]} choose={(source) => void usage.filter({ source })} />
        <Search key={filter.search === undefined ? 'none' : 'some'} given={filter.search ?? ''} search={(search) => void usage.filter({ search })} />
      </div>
      <UsageFigures value={value} metric={metric} days={days} />
      {isEmpty || <TokenMix value={value} />}
      <UsageChart {...{ value, metric, days, isEmpty }} isNarrowed={isFiltering(filter)} clear={() => void usage.clearFilters()} showTokens={() => setMetric('tokens')} />
      {isEmpty || <Records value={value} />}
      <UsageTables usage={usage} value={value} />
    </div>
  );
}

function Search({ given, search }: { given: string; search(words: string): void }) {
  const [words, setWords] = useState(given);
  useEffect(() => {
    if (words === given) return;
    const timer = setTimeout(() => search(words), SEARCH_WAIT_MS);
    return () => clearTimeout(timer);
  }, [words]);
  return <SearchField isSmall className="ml-auto max-w-75 min-w-40 flex-1" label={copy.usageSearch(locale)} query={words} setQuery={setWords} />;
}

const mixes = {
  freshInput: { words: copy.usageMixFresh(locale), color: 'bg-blue-500' }, cacheRead: { words: copy.usageMixCacheRead(locale), color: 'bg-green-500' }, cacheWrite: { words: copy.usageMixCacheWrite(locale), color: 'bg-orange-500' }, output: { words: copy.usageMixOutput(locale), color: 'bg-primary' },
};
function TokenMix({ value }: { value: Value }) {
  const { parts, reasoning } = tokenMix(value);
  const column = (title: string, tokens: number, line: string, color = 'bg-muted-foreground/50') => (
    <div key={title} className="flex min-w-0 flex-col gap-0.5">
      <span className="flex items-center gap-1.5 text-[0.6875rem] text-muted-foreground"><span aria-hidden className={`size-2 shrink-0 rounded-full ${color}`} /><span className="truncate">{title}</span></span><span className="truncate text-[0.9375rem] leading-5 font-semibold tabular-nums">{tokenWords(tokens)}</span><span className="truncate text-[0.625rem] text-muted-foreground">{line}</span>
    </div>
  );
  return (
    <RowGroup isSection title={copy.usageGroupMix(locale)} className="@container flex flex-col gap-3 px-4 py-3 *:before:hidden">
      <div aria-hidden className="flex h-3.5 overflow-hidden rounded-full">{parts.map(({ kind, share }) => <span key={kind} className={mixes[kind].color} style={{ width: `${share * 100}%` }} />)}</div>
      <div className="grid grid-cols-2 gap-2.5 @2xl:grid-cols-5">
        {parts.map(({ kind, tokens, share }) => column(mixes[kind].words, tokens, copy.usageMixOfTokens(locale, { share: percent(share, 1) }), mixes[kind].color))}
        {column(copy.usageMixReasoning(locale), reasoning, copy.usageMixInsideOutput(locale))}
      </div>
    </RowGroup>
  );
}

function Records({ value }: { value: Value }) {
  const { hourly, busiest, costliest, spender, streak } = usageRecords(value);
  const unit = hourly ? 'hour' : 'day';
  const nothing = copy.usageRecordNothing(locale);
  return (
    <section className="flex flex-col gap-2.5">
      <SectionLabel as="h2" className="px-4">{copy.usageGroupRecords(locale)}</SectionLabel>
      <Figures>
      <Figure name={copy.usageRecordBusiest(locale, { unit })} value={busiest ? tokenWords(busiest.tokens) : '—'} note={busiest ? bucketWords(busiest.date, true) : nothing} />
      <Figure name={copy.usageRecordCostliest(locale, { unit })} value={costliest ? money(costliest.costUsd) : '—'} note={costliest ? bucketWords(costliest.date, true) : nothing} />
      <Figure name={copy.usageRecordWorkspace(locale)} value={spender ? workspaceName(spender.workspace) : '—'} note={spender ? money(spender.costUsd) : nothing} />
      <Figure name={copy.usageRecordStreak(locale)} value={copy.usageRecordStreakValue(locale, { unit, count: streak })} note={copy.usageRecordInARow(locale)} />
      </Figures>
    </section>
  );
}
