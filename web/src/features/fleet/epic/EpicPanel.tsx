import { cn } from 'cn';
import { ArrowUpRightIcon, CheckIcon, XIcon } from '@/components/icons';
import type { ReactNode } from 'react';
import { RowGroup } from '@/components/Rows';
import { Slots } from '@/components/Slots';
import { webAddress } from '@/components/WebLink';
import { Item, ItemActions, ItemContent, ItemDescription, ItemTitle } from '@/components/ui/item';
import { Spinner } from '@/components/ui/spinner';
import * as copy from '../../../../../src/client/copy/copy.generated.ts';
import type { EpicPanel as Panel, PanelRow } from './panel-words.ts';

const locale = navigator.language;
const round = 'flex size-4.5 shrink-0 items-center justify-center rounded-full [&_svg]:size-3';
const marks: Record<NonNullable<PanelRow['mark']>, ReactNode> = {
  good: <span className={cn(round, 'bg-green-600 text-white')}><CheckIcon /></span>, bad: <span className={cn(round, 'bg-destructive text-white')}><XIcon /></span>,
  running: <Spinner role="presentation" className="size-4.5 text-blue-600" />, waiting: <span className={cn(round, 'border-2 border-muted-foreground/60')} />,
};
const Aside = ({ children }: { children: ReactNode }) => <span className="text-xs text-muted-foreground tabular-nums">{children}</span>;

function Line({ row: { mark, title, detail, value, url } }: { row: PanelRow }) {
  const href = webAddress(url);
  return (
    <Item size="sm" render={href ? <a href={href} target="_blank" rel="noreferrer noopener" title={href} /> : undefined} className="flex-nowrap rounded-none px-4">
      {mark && <span aria-hidden className="flex">{marks[mark]}</span>}
      <ItemContent className="min-w-0 gap-0.5"><ItemTitle className="line-clamp-2 font-normal wrap-anywhere">{title}</ItemTitle>{detail && <ItemDescription className="text-xs wrap-anywhere">{detail}</ItemDescription>}</ItemContent>
      <ItemActions>{value && <Aside>{value}</Aside>}{href && <ArrowUpRightIcon aria-hidden className="size-3.5 text-muted-foreground" />}</ItemActions>
    </Item>
  );
}
const lines = (rows: PanelRow[]) => rows.map((row, at) => <Line key={at} row={row} />);

/** Beside an epic: how its pull request, the comments left on it and its slices are on GitHub. */
export const EpicPanel = ({ panel: { state, pullRequest, line, comments, isPartial, slices, readAt } }: { panel: Panel }) => (
  <div className="flex min-h-0 flex-1 flex-col gap-6 overflow-y-auto p-4 pt-2">
    <RowGroup title={copy.epicsPanelPullRequest(locale)} action={state && <Aside>{state}</Aside>}>{line && <p className="px-4 py-3 text-sm text-muted-foreground">{line}</p>}{lines(pullRequest)}</RowGroup>
    {comments.length > 0 && <RowGroup title={copy.epicsPanelComments(locale)} action={<Aside>{comments.length}</Aside>} note={isPartial && copy.epicsPanelCommentsPartial(locale)}>{lines(comments)}</RowGroup>}
    {comments.length === 0 && isPartial && <section className="flex flex-col gap-2 px-1"><h2 className="text-sm font-medium">{copy.epicsPanelComments(locale)}</h2><p className="text-xs text-muted-foreground">{copy.epicsPanelCommentsPartial(locale)}</p></section>}
    {slices && (
      <section className="flex flex-col gap-2">
        <div className="flex min-h-7 items-center justify-between px-1"><h2 className="text-sm font-medium">{copy.epicsPanelSlices(locale)}</h2><Aside>{copy.epicsPanelOf(locale, slices)}</Aside></div>
        <Slots busy={slices.done} total={slices.total} next={slices.rows.some(({ mark }) => mark === 'running') ? 'current' : undefined} />
        {slices.rows.length > 0 && <RowGroup>{lines(slices.rows)}</RowGroup>}
      </section>
    )}
    {readAt && <p className="px-1 text-xs text-muted-foreground">{readAt}</p>}
  </div>
);
