import { useState } from 'react';
import { EmptyLine } from '@/components/EmptyState';
import { RowGroup } from '@/components/Rows';
import { Badge } from '@/components/ui/badge';
import * as copy from '../../core/copy/copy.generated.ts';
import { heaviestPlaces, totalTokens } from '../../core/usage/figures.ts';
import type { UsageState, UsageStore } from '../../core/usage/usage.ts';
import { tokenWords } from '../chat/figures.ts';
import { PriceDialog } from './PriceDialog.tsx';
import { money, providerName, sourceName, workspaceName } from './usage-words.ts';

const locale = navigator.language;
const MOST_PLACES = 10;
type Value = NonNullable<UsageState['value']>;
type Model = Value['byModel'][number];

const tokenLine = ({ tokens }: Pick<Model, 'tokens'>) => copy.usageTokenDetail(locale, { input: tokenWords(tokens.input), cache: tokenWords(tokens.cachedInput + tokens.cacheWrite), output: tokenWords(tokens.output) });
const Line = ({ title, path, under, detail, end, isTotal }: { title: string; path?: string; under?: string; detail: string; end: React.ReactNode; isTotal?: boolean }) => (
  <div className={`flex items-center gap-4 px-4 py-2.5 text-sm ${isTotal ? 'font-semibold' : ''}`}>
    <span className="min-w-0 flex-1"><span className="block truncate font-medium" title={path}>{title}</span>{under && <span className="block text-xs text-muted-foreground">{under}</span>}</span>
    <span className="shrink-0 text-xs font-normal text-muted-foreground tabular-nums max-md:hidden">{detail}</span>
    <span className="flex w-36 shrink-0 items-center justify-end gap-2 tabular-nums">{end}</span>
  </div>
);

/** What each model and each place used. */
export function UsageTables({ usage, value }: { usage: UsageStore; value: Value }) {
  const [priced, setPriced] = useState<Model>();
  const { byModel, summary, byWorkspace, catalogModels } = value;
  const unpriced = byModel.filter(({ costStatus }) => costStatus === 'unpriced').length;
  const places = heaviestPlaces(value).slice(0, MOST_PLACES);
  const cost = (row: Model) => {
    const { model, costStatus, overridden, costUsd } = row;
    if (costStatus === 'unpriced') return <button className="rounded-full outline-none focus-visible:ring-3 focus-visible:ring-ring/50" title={copy.usageUnpricedHelp(locale)} aria-label={copy.usageUnpricedLabel(locale, { model })} onClick={() => setPriced(row)}><Badge variant="warning">{copy.usageUnpricedMap(locale)}</Badge></button>;
    return (
      <>
        {overridden && <button className="rounded-full outline-none focus-visible:ring-3 focus-visible:ring-ring/50" title={copy.usageCustomHelp(locale)} aria-label={copy.usageCustomLabel(locale, { model })} onClick={() => setPriced(row)}><Badge variant="secondary">{copy.usageCustom(locale)}</Badge></button>}
        {costStatus === 'local' ? copy.usageCostLocal(locale, { cost: money(costUsd) }) : money(costUsd)}
      </>
    );
  };
  return (
    <>
      <RowGroup title={copy.usageByModel(locale)}>
        {byModel.length === 0 && <EmptyLine>{copy.usageNoModels(locale)}</EmptyLine>}
        {byModel.map((row) => <Line key={`${row.provider}/${row.model}`} title={row.model} under={providerName(row.provider)} detail={tokenLine(row)} end={cost(row)} />)}
        {byModel.length > 0 && <Line isTotal title={unpriced > 0 ? copy.usageTotalModelsUnpriced(locale, { count: byModel.length, unpriced }) : copy.usageTotalModels(locale, { count: byModel.length })} detail={tokenLine(summary)} end={money(summary.costUsd)} />}
      </RowGroup>
      <RowGroup title={copy.usageByWorkspace(locale)}>
        {places.length === 0 && <EmptyLine>{copy.usageNoWorkspaces(locale)}</EmptyLine>}
        {places.map((row) => <Line key={`${row.source}/${row.workspace}`} title={workspaceName(row.workspace)} path={row.workspace} under={sourceName(row.source)} detail={copy.usageTokensTurns(locale, { tokens: tokenWords(totalTokens(row)), turns: row.turns })} end={money(row.costUsd)} />)}
        {places.length > 0 && <Line isTotal title={byWorkspace.length > MOST_PLACES ? copy.usageTotalWorkspacesTop(locale, { count: byWorkspace.length, limit: MOST_PLACES }) : copy.usageTotalWorkspaces(locale, { count: byWorkspace.length })} detail={copy.usageTokensTurns(locale, { tokens: tokenWords(totalTokens(summary)), turns: summary.turns })} end={money(summary.costUsd)} />}
      </RowGroup>
      {priced && <PriceDialog key={priced.model} usage={usage} model={priced.model} isOverridden={priced.overridden === true} catalog={catalogModels} close={() => setPriced(undefined)} />}
    </>
  );
}
