import { ChartNoAxesColumnIcon } from '@/components/icons';
import { Bars } from '@/components/Bars';
import { EmptyState } from '@/components/EmptyState';
import { RowGroup, SectionLabel } from '@/components/Rows';
import { Button } from '@/components/ui/button';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import { valueOf, type Metric } from '../../core/usage/figures.ts';
import type { UsageState } from '../../core/usage/usage.ts';
import { tokenWords } from '../chat/figures.ts';
import { bucketWords, isWeekend, money, providerColors, providerName, providers, weekdayWords } from './usage-words.ts';

const locale = navigator.language;
const MOST_NAMES = 7;
const Color = ({ of }: { of: string }) => <span aria-hidden className="size-2 shrink-0 rounded-full" style={{ backgroundColor: of }} />;
type Part = { name: string; color: string; value: number; words: string };
type Props = { value: NonNullable<UsageState['value']>; metric: Metric; days: number; isEmpty: boolean; isNarrowed: boolean; clear(): void; showTokens(): void };

/** The days, or the hours of the last one, each with what its providers used. */
export function UsageChart({ value: { daily }, metric, days, isEmpty, isNarrowed, clear, showTokens }: Props) {
  const isHourly = days === 1;
  const said = metric === 'cost' ? money : tokenWords;
  const step = Math.ceil(daily.length / MOST_NAMES);
  const bars = daily.map(({ date, providers: used }, at) => {
    const parts = providers.flatMap((one): Part[] => {
      const row = used[one];
      return row === undefined || row.turns === 0 ? [] : [{ name: providerName(one), color: providerColors[one], value: valueOf(row, metric), words: said(valueOf(row, metric)) }];
    });
    const total = parts.reduce((all, part) => all + part.value, 0);
    const name = bucketWords(date, true);
    return {
      key: date, value: total, parts,
      name: at % step === 0 ? bucketWords(date) : undefined,
      isBanded: isWeekend(date),
      words: parts.length === 0 ? copy.usageChartDayNoUse(locale, { day: name }) : [name, ...parts.map((part) => `${part.name} ${part.words}`), ...(parts.length > 1 ? [`${copy.usageTooltipTotal(locale)} ${said(total)}`] : [])].join(', '),
      detail: <Day name={name} weekday={weekdayWords(date)} parts={parts} total={said(total)} />,
    };
  });
  const most = Math.max(...bars.map(({ value }) => value), 0);
  const icon = <ChartNoAxesColumnIcon />;
  return (
    <RowGroup className="gap-2 px-4 py-3 *:before:hidden">
      <SectionLabel as="h2">{(isHourly ? copy.usageChartTitleHourly : copy.usageChartTitle)(locale, { metric })}</SectionLabel>
      {isEmpty && isNarrowed && <EmptyState icon={icon} title={copy.usageNoMatchTitle(locale)} line={isHourly ? copy.usageNoMatchLineHours(locale) : copy.usageNoMatchLine(locale, { days })}><Button variant="outline" size="sm" onClick={clear}>{copy.usageClearFilters(locale)}</Button></EmptyState>}
      {isEmpty && isNarrowed === false && <EmptyState icon={icon} title={isHourly ? copy.usageNoUsageTitleHours(locale) : copy.usageNoUsageTitle(locale, { days })} line={copy.usageNoUsageLine(locale)} />}
      {isEmpty === false && most === 0 && <EmptyState icon={icon} title={copy.usageNoCostTitle(locale)} line={copy.usageNoCostLine(locale)}><Button variant="outline" size="sm" onClick={showTokens}>{copy.usageShowTokens(locale)}</Button></EmptyState>}
      {most > 0 && (
        <>
          <Bars className="mt-2 h-42" label={(isHourly ? copy.usageChartLabelHourly : copy.usageChartLabel)(locale, { metric })} bars={bars} scale={said} />
          <div className="mt-5 flex flex-wrap gap-x-4 gap-y-1 text-[0.625rem] text-muted-foreground">{providers.map((one) => <span key={one} className="flex items-center gap-1.5"><Color of={providerColors[one]} />{providerName(one)}</span>)}</div>
        </>
      )}
    </RowGroup>
  );
}

const Day = ({ name, weekday, parts, total }: { name: string; weekday?: string; parts: Part[]; total: string }) => (
  <div className="flex flex-col gap-1.5 text-xs tabular-nums">
    <p><span className="font-semibold">{name}</span> <span className="text-muted-foreground">{weekday}</span></p>
    {parts.length === 0 && <p className="text-muted-foreground">{copy.usageChartNoUse(locale)}</p>}
    {parts.map((part) => <p key={part.name} className="flex items-center gap-2"><Color of={part.color} />{part.name}<span className="ml-auto">{part.words}</span></p>)}
    {parts.length > 1 && <p className="flex justify-between border-t pt-1.5 font-semibold"><span>{copy.usageTooltipTotal(locale)}</span>{total}</p>}
  </div>
);
