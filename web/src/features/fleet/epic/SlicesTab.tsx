import { CheckIcon, CircleIcon, ListTreeIcon } from '@/components/icons';
import { useState } from 'react';
import { EmptyState } from '@/components/EmptyState';
import { Meter } from '@/components/Meter';
import { RowGroup } from '@/components/Rows';
import { Tile } from '@/components/Tile';
import { WebLink } from '@/components/WebLink';
import { Spinner } from '@/components/ui/spinner';
import { ToggleGroup, ToggleGroupItem } from '@/components/ui/toggle-group';
import * as copy from '../../../core/copy/copy.generated.ts';
import type { EpicDetail } from '../../../core/fleet/epics/pipeline.ts';
import { pullRequestUrl, type EpicRow } from '../../../core/fleet/epics/rows.ts';
import { epicSlices, type SliceRow, type SliceState } from '../../../core/fleet/epics/slices.ts';

const locale = navigator.language;
const groups: Record<SliceState, string> = { merged: copy.epicsGroupMerged(locale), inProgress: copy.epicsGroupInProgress(locale), pending: copy.epicsGroupPending(locale) };
const states = Object.keys(groups) as SliceState[];
const marks: Record<SliceState, React.ReactNode> = { merged: <CheckIcon className="text-green-600" />, inProgress: <Spinner role="presentation" />, pending: <CircleIcon /> };

/** The slices of an epic: how many are merged, and each one; a count shows only its own. */
export function SlicesTab({ row, detail }: { row: EpicRow; detail?: EpicDetail }) {
  const { rows, counts, missing } = epicSlices(row, detail);
  const [only, setOnly] = useState<SliceState>();
  const total = counts.merged + counts.inProgress + counts.pending;
  if (total === 0) return <EmptyState icon={<ListTreeIcon />} title={copy.emptyNoSlicesTitle(locale)} line={copy.emptyNoSlicesLine(locale)} />;
  const words = { notAnswered: [copy.epicsSlicesUnavailableTitle(locale), copy.epicsSlicesUnavailableLine(locale)], notRead: [copy.epicsSlicesReadingTitle(locale), copy.epicsSlicesReadingLine(locale)] };
  const shown = only !== undefined && counts[only] > 0 ? rows.filter(({ state }) => state === only) : rows;
  return (
    <div className="flex flex-col gap-4">
      <div className="flex items-center gap-3 px-1 text-sm"><span className="font-medium tabular-nums">{copy.epicsDetailsOf(locale, { done: counts.merged, total })}</span><span className="text-xs text-muted-foreground">{counts.merged === total ? copy.epicsSlicesAllMerged(locale) : copy.epicsSlicesMerged(locale)}</span><Meter solid={counts.merged / total} /></div>
      <ToggleGroup aria-label={copy.epicsTabSlices(locale)} variant="outline" size="sm" className="w-full" value={only ? [only] : []} onValueChange={([next]) => setOnly(next as SliceState | undefined)}>
        {states.map((state) => <ToggleGroupItem key={state} value={state} disabled={missing !== undefined || counts[state] === 0} className="h-auto min-w-0 flex-1 flex-col gap-0 py-1.5"><span className="text-base font-semibold tabular-nums">{counts[state]}</span><span className="w-full truncate text-xs text-muted-foreground">{groups[state]}</span></ToggleGroupItem>)}
      </ToggleGroup>
      {missing ? <EmptyState isLoading={missing === 'notRead'} title={words[missing][0]} line={words[missing][1]} /> : <RowGroup>{shown.map((slice) => <SliceLine key={slice.slice.number} repo={row.repo} {...slice} />)}</RowGroup>}
    </div>
  );
}

function SliceLine({ repo, slice: { number, title, prNumber, state: known, lane, activity }, state, after }: SliceRow & { repo: string }) {
  const line = state === 'inProgress' ? [lane != null && copy.epicsSliceLaneHint(locale, { number: lane }), activity].filter(Boolean).join(' · ')
    : after.length > 0 ? copy.epicsSliceAfter(locale, { blockers: after.map((one) => `#${one.number}`).join(', ') }) : known === 'ready' ? copy.epicsSliceReady(locale) : '';
  return (
    <div className="flex items-start gap-2.5 px-3 py-2.5 text-sm">
      <Tile>{marks[state]}<span className="sr-only">{groups[state]}</span></Tile>
      <div className="flex min-w-0 flex-1 flex-col gap-1">
        <p className="wrap-anywhere">{title}</p>
        {line && <p className="truncate text-xs text-muted-foreground" title={after.map((one) => `#${one.number} ${one.title ?? ''}`).join('\n') || line}>{line}</p>}
        <span className="flex flex-wrap gap-1.5"><WebLink asTag to={`https://github.com/${repo}/issues/${number}`} title={copy.epicsOpenIssueHelp(locale)}>#{number}</WebLink>{prNumber !== null && <WebLink asTag to={pullRequestUrl(repo, prNumber)} title={copy.epicsOpenPullRequestHelp(locale)}>PR #{prNumber}</WebLink>}</span>
      </div>
    </div>
  );
}
