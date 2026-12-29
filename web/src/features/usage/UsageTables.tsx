import { useState, type ReactNode } from 'react';
import { MessagesSquareIcon, SendIcon, PencilIcon, SumIcon, TerminalIcon, TriangleAlertIcon } from '@/components/icons';
import { EmptyLine } from '@/components/EmptyState';
import { RowGroup } from '@/components/Rows';
import { Badge } from '@/components/ui/badge';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import { heaviestPlaces, totalTokens } from '../../core/usage/figures.ts';
import type { UsageState, UsageStore } from '../../core/usage/usage.ts';
import { tokenWords } from '../chat/figures.ts';
import { ProviderTile } from './ProviderTile.tsx';
import { PriceDialog } from './PriceDialog.tsx';
import { money, providerName, sourceName, workspaceName } from './usage-words.ts';

const locale = navigator.language;
const MOST_PLACES = 10;
type Value = NonNullable<UsageState['value']>;
type Model = Value['byModel'][number];

const tokenLine = ({ tokens }: Pick<Model, 'tokens'>) => copy.usageTokenDetail(locale, { input: tokenWords(tokens.input), cache: tokenWords(tokens.cachedInput + tokens.cacheWrite), output: tokenWords(tokens.output) });
const Line = ({ mark, title, path, under, detail, end }: { mark: ReactNode; title: string; path?: string; under: string; detail: string; end: ReactNode }) => (
  <div className="flex min-h-10 items-center gap-3 px-4 py-2.5">
    {mark}
    <span className="min-w-0 flex-1"><span className="block truncate text-xs font-medium" title={path}>{title}</span><span className="block text-[0.6875rem] text-muted-foreground">{under}</span></span>
    <span className="shrink-0 text-[0.6875rem] text-muted-foreground tabular-nums max-md:hidden">{detail}</span>
    <span className="flex w-37 shrink-0 items-center justify-end gap-1.5 text-xs font-medium tabular-nums">{end}</span>
  </div>
);
/** The foot of a table, on a band of its own so that it reads as a sum and not as one more row. */
const Total = ({ title, detail, cost }: { title: string; detail: string; cost: string }) => (
  <div className="p-2 before:hidden">
    <div className="flex min-h-10 items-center gap-3 rounded-lg bg-foreground/7 px-2 py-2.5">
      <Mark><SumIcon /></Mark><span className="min-w-0 flex-1 truncate text-xs font-semibold">{title}</span>
      <span className="shrink-0 text-[0.6875rem] text-muted-foreground tabular-nums max-md:hidden">{detail}</span>
      <span className="w-37 shrink-0 text-right text-[0.8125rem] font-semibold tabular-nums">{cost}</span>
    </div>
  </div>
);
const Mark = ({ children }: { children: ReactNode }) => <span aria-hidden className="flex w-5.5 shrink-0 justify-center text-muted-foreground [&_svg]:size-3.5">{children}</span>;
const sources: Record<string, ReactNode> = { epic: <SendIcon />, chat: <MessagesSquareIcon /> };

/** What each model and each place used. */
export function UsageTables({ usage, value }: { usage: UsageStore; value: Value }) {
  const [priced, setPriced] = useState<Model>();
  const { byModel, summary, byWorkspace, catalogModels } = value;
  const unpriced = byModel.filter(({ costStatus }) => costStatus === 'unpriced').length;
  const places = heaviestPlaces(value).slice(0, MOST_PLACES);
  const cost = (row: Model) => {
    const { model, costStatus, overridden, costUsd } = row;
    if (costStatus === 'unpriced') return <Badge variant="warning" render={<button type="button" title={copy.usageUnpricedHelp(locale)} aria-label={copy.usageUnpricedLabel(locale, { model })} onClick={() => setPriced(row)} />}><TriangleAlertIcon />{copy.usageUnpricedMap(locale)}</Badge>;
    return (
      <>
        {costStatus === 'local' ? copy.usageCostLocal(locale, { cost: money(costUsd) }) : money(costUsd)}
        {overridden && <Badge variant="secondary" render={<button type="button" title={copy.usageCustomHelp(locale)} aria-label={copy.usageCustomLabel(locale, { model })} onClick={() => setPriced(row)} />}><PencilIcon />{copy.usageCustom(locale)}</Badge>}
      </>
    );
  };
  return (
    <>
      <RowGroup isSection title={copy.usageByModel(locale)}>
        {byModel.length === 0 && <EmptyLine>{copy.usageNoModels(locale)}</EmptyLine>}
        {byModel.map((row) => <Line key={`${row.provider}/${row.model}`} mark={<ProviderTile provider={row.provider} />} title={row.model} under={providerName(row.provider)} detail={tokenLine(row)} end={cost(row)} />)}
        {byModel.length > 0 && <Total title={unpriced > 0 ? copy.usageTotalModelsUnpriced(locale, { count: byModel.length, unpriced }) : copy.usageTotalModels(locale, { count: byModel.length })} detail={tokenLine(summary)} cost={money(summary.costUsd)} />}
      </RowGroup>
      <RowGroup isSection title={copy.usageByWorkspace(locale)}>
        {places.length === 0 && <EmptyLine>{copy.usageNoWorkspaces(locale)}</EmptyLine>}
        {places.map((row) => <Line key={`${row.source}/${row.workspace}`} mark={<Mark>{sources[row.source] ?? <TerminalIcon />}</Mark>} title={workspaceName(row.workspace)} path={row.workspace} under={sourceName(row.source)} detail={copy.usageTokensTurns(locale, { tokens: tokenWords(totalTokens(row)), turns: row.turns })} end={money(row.costUsd)} />)}
        {places.length > 0 && <Total title={byWorkspace.length > MOST_PLACES ? copy.usageTotalWorkspacesTop(locale, { count: byWorkspace.length, limit: MOST_PLACES }) : copy.usageTotalWorkspaces(locale, { count: byWorkspace.length })} detail={copy.usageTokensTurns(locale, { tokens: tokenWords(totalTokens(summary)), turns: summary.turns })} cost={money(summary.costUsd)} />}
      </RowGroup>
      {priced && <PriceDialog key={priced.model} usage={usage} model={priced.model} isOverridden={priced.overridden === true} catalog={catalogModels} close={() => setPriced(undefined)} />}
    </>
  );
}
