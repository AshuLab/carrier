import { useMemo, type ReactNode } from 'react';
import { MessageScroller, MessageScrollerContent, MessageScrollerItem, MessageScrollerProvider, MessageScrollerViewport } from '@/components/ui/message-scroller';
import type { TranscriptEvent } from '../../connection/protocol.ts';
import type { FeedRow } from '../../core/chat/feed/rows.ts';
import { shownRows } from '../../core/chat/look.ts';
import type { Preferences } from '../../core/preferences/preferences.generated.ts';
import { Timeline } from './Timeline.tsx';
import { LEAST_TURNS, turnMarkers } from '../../core/chat/turn-markers.ts';
import { Older, ToEnd } from './feed-ends.tsx';
import { FeedItem, type ItemActions, type Turn } from './FeedItem.tsx';

const widths: Record<Preferences['appearance.messageWidth'], string> = { narrow: 'max-w-160', medium: 'max-w-190', wide: 'max-w-220', ultraWide: 'max-w-260', widest: 'max-w-320' };
export const gaps: Record<Preferences['chat.messageSpacing'], string> = { compact: 'gap-3', comfortable: 'gap-6', spacious: 'gap-9' };
export const widthOf = (chosen: Preferences) => `mx-auto w-full ${widths[chosen['appearance.messageWidth']]}`;

export type FeedProps = {
  rows: FeedRow[];
  events: TranscriptEvent[];
  chosen: Preferences;
  actions: ItemActions;
  /** Reads what came before; absent when there is nothing. */
  older?: { reading: boolean; load(): void };
  before?: ReactNode;
  /** What goes under a row, by its id. */
  under?: Record<string, ReactNode>;
  after?: ReactNode;
};
type Shown = { row: FeedRow; turn?: Turn };

/** The rows, with what a turn took beside the answer it ended with. */
function withTurns(rows: FeedRow[], events: TranscriptEvent[]): Shown[] {
  const at = new Map(events.map((event) => [`e${event.id}`, event.at]));
  return rows.flatMap((row, index): Shown[] => {
    if (row.row === 'turnEnd') return rows[index - 1]?.row === 'agent' ? [] : [{ row, turn: { summary: row.summary, at: at.get(row.id) } }];
    const next = rows[index + 1];
    return [{ row, ...(row.row === 'agent' && next?.row === 'turnEnd' && { turn: { summary: next.summary, at: at.get(next.id) } }) }];
  });
}

/** A conversation from top to bottom. It opens at its end and stays there while the person does not go up. */
export function Feed({ rows, events, chosen, actions, older, before, under = {}, after }: FeedProps) {
  const shown = useMemo(() => withTurns(shownRows(rows, chosen), events), [rows, chosen, events]);
  const markers = useMemo(() => turnMarkers(rows), [rows]);
  const isAsked = shown.at(-1)?.row.row === 'approval' && actions.isBusy;
  const end = shown.at(isAsked ? -2 : -1)?.row;
  const last = shown.findLast(({ row }) => ['agent', 'stopped', 'error', 'user'].includes(row.row))?.row;
  return (
    <MessageScrollerProvider autoScroll={chosen['chat.followOutput']} defaultScrollPosition="end">
      <MessageScroller className="flex-1">
        <MessageScrollerViewport preserveScrollOnPrepend>
          <MessageScrollerContent className={`${widthOf(chosen)} ${gaps[chosen['chat.messageSpacing']]} px-6 py-6`}>
            {older && <Older first={events[0]?.id} isReading={older.reading} load={older.load} />}
            {before}
            {shown.map(({ row, turn }) => (
              <MessageScrollerItem key={row.id} messageId={row.id} className="flex flex-col gap-4">
                <FeedItem row={row} turn={turn} isLast={row === last} live={row === end && actions.isBusy ? (isAsked ? 'waiting' : 'working') : undefined} chosen={chosen} actions={actions} />
                {under[row.id]}
              </MessageScrollerItem>
            ))}
            {after}
          </MessageScrollerContent>
        </MessageScrollerViewport>
        {markers.length >= LEAST_TURNS && <Timeline markers={markers} />}
        <ToEnd rows={rows} />
      </MessageScroller>
    </MessageScrollerProvider>
  );
}
