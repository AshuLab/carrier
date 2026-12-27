import { EllipsisIcon } from 'lucide-react';
import { Badge } from '@/components/ui/badge';
import { Button } from '@/components/ui/button';
import { Item, ItemActions, ItemContent, ItemDescription, ItemMedia, ItemTitle } from '@/components/ui/item';
import * as copy from '../../core/copy/copy.generated.ts';
import type { Preferences } from '../../core/preferences/preferences.generated.ts';
import { clockWords, timeWords } from '../../core/preferences/time.ts';
import { archiveNote } from '../../core/sessions/archive.ts';
import type { SessionRow } from '../../core/sessions/rows.ts';
import { RowActions } from './RowActions.tsx';
import { SessionContextMenu, SessionMenuButton } from './SessionMenu.tsx';
import { placeWords, titleOf } from './session-words.ts';
import { StatusMark } from './StatusMark.tsx';
import type { SessionDeeds } from './useSessionDeeds.ts';

type Props = { row: SessionRow; deeds: SessionDeeds; hostName?: string; chosen: Preferences; now: number };
const locale = navigator.language;

const noteWords = ({ session }: SessionRow, now: number) => {
  const note = session.archived ? archiveNote(session, now) : undefined;
  if (note === undefined) return undefined;
  if ('kept' in note) return copy.archiveNoteKept(locale);
  return note.deletedIn === 0 ? copy.archiveNoteDeletesSoon(locale) : copy.archiveNoteDeletesIn(locale, { days: note.deletedIn });
};
const backWords = ({ session: { snoozedUntil } }: SessionRow, chosen: Preferences) => {
  const day = new Intl.DateTimeFormat(locale, { weekday: 'short', day: 'numeric', month: 'short' }).format(snoozedUntil!);
  return copy.sessionSnoozedBack(locale, { when: `${day} ${clockWords(snoozedUntil!, chosen, locale)}` });
};

/** A session in a page of them, with more said of it than in the sidebar. */
export function SessionLine({ row, deeds, hostName, chosen, now }: Props) {
  const { session, status, snoozed, project } = row;
  const { archived } = session;
  const menu = { row, deeds, looking: false, inList: archived === false, now };
  const details = [project || copy.sessionScratch(locale), session.scratch ? undefined : placeWords(row), session.agent, hostName, noteWords(row, now), snoozed ? backWords(row, chosen) : undefined];
  return (
    <SessionContextMenu {...menu} trigger={<Item size="sm" className="group/row relative hover:bg-muted/50" />}>
      <ItemMedia><StatusMark status={status} /></ItemMedia>
      <ItemContent className="min-w-0">
        <ItemTitle className="max-w-full">
          <button className="truncate outline-none after:absolute after:inset-0 after:rounded-md focus-visible:after:ring-3 focus-visible:after:ring-ring/50" onClick={deeds.open}>{titleOf(session)}</button>
          {session.pinned && archived === false && <Badge variant="outline">{copy.sessionPinned(locale)}</Badge>}
          {archived && <Badge variant="outline">{copy.sessionArchivedTag(locale)}</Badge>}
        </ItemTitle>
        <ItemDescription className="truncate">{details.filter(Boolean).join(' · ')}</ItemDescription>
      </ItemContent>
      <ItemActions className="relative">
        <span className="flex opacity-0 group-focus-within/row:opacity-100 group-hover/row:opacity-100 has-data-popup-open:opacity-100">
          {archived ? <Button variant="outline" size="sm" onClick={deeds.restore}>{copy.sessionResume(locale)}</Button> : <RowActions row={row} deeds={deeds} now={now} />}
        </span>
        <span className="text-xs text-muted-foreground tabular-nums">{timeWords(session.lastActiveAt, now, chosen, locale)}</span>
        <SessionMenuButton {...menu} trigger={<Button variant="ghost" size="icon-sm" aria-label={copy.hostMore(locale)} />}><EllipsisIcon /></SessionMenuButton>
      </ItemActions>
    </SessionContextMenu>
  );
}
