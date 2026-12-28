import { EllipsisIcon } from '@/components/icons';
import { RowButton } from '@/components/RowButton';
import { Badge } from '@/components/ui/badge';
import { Button } from '@/components/ui/button';
import { Item, ItemActions, ItemContent, ItemDescription, ItemMedia, ItemTitle } from '@/components/ui/item';
import * as copy from '../../core/copy/copy.generated.ts';
import type { Preferences } from '../../core/preferences/preferences.generated.ts';
import { timeWords } from '../../core/preferences/time.ts';
import { archiveNote } from '../../core/sessions/archive.ts';
import { pendingWork } from '../../core/sessions/activity.ts';
import type { SessionRow, SessionStatus } from '../../core/sessions/rows.ts';
import type { ListedSession } from '../../core/sessions/sessions.ts';
import { RowActions } from './RowActions.tsx';
import { SessionContextMenu, SessionMenuButton } from './SessionMenu.tsx';
import { comesBackWords, placeWords, stateWords, titleOf } from './session-words.ts';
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
const backWords = ({ session: { snoozedUntil } }: SessionRow, chosen: Preferences, now: number) => copy.sessionSnoozedBack(locale, { when: comesBackWords(snoozedUntil!, now, chosen) });

/** What it is doing, or the last thing the agent said. */
const sayingWords = (session: ListedSession, status: SessionStatus) => (pendingWork(session) ? stateWords(session, status) : session.lastMessage || copy.sessionNoReplyYet(locale));

/** A session in a page of them, with more said of it than in the sidebar. */
export function SessionLine({ row, deeds, hostName, chosen, now }: Props) {
  const { session, status, snoozed, project } = row;
  const { archived } = session;
  const menu = { row, deeds, looking: false, inList: archived === false, now };
  const details = [project || copy.sessionScratch(locale), session.scratch ? undefined : placeWords(row), session.turns > 0 ? copy.sessionTurns(locale, { count: session.turns }) : undefined, session.agent, hostName, noteWords(row, now), snoozed ? backWords(row, chosen, now) : undefined];
  return (
    <SessionContextMenu {...menu} trigger={<Item size="sm" className="group/row relative hover:bg-muted/50" />}>
      <ItemMedia><StatusMark status={status} /></ItemMedia>
      <ItemContent className="min-w-0">
        <ItemTitle className="max-w-full">
          <RowButton data-row onClick={deeds.open}><span className="truncate">{titleOf(session)}</span></RowButton>
          {session.pinned && archived === false && <Badge variant="outline">{copy.sessionPinned(locale)}</Badge>}
          {archived && <Badge variant="outline">{copy.sessionArchivedTag(locale)}</Badge>}
        </ItemTitle>
        <ItemDescription className="line-clamp-2 text-foreground/80">{sayingWords(session, status)}</ItemDescription>
        <ItemDescription className="truncate text-xs">{details.filter(Boolean).join(' · ')}</ItemDescription>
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
