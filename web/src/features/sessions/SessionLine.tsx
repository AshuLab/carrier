import { cn } from 'cn';
import { Fragment, type ReactNode } from 'react';
import { EllipsisIcon, PinIcon } from '@/components/icons';
import { LineCounts } from '@/components/LineCounts';
import { RowButton } from '@/components/RowButton';
import { Badge } from '@/components/ui/badge';
import { Button } from '@/components/ui/button';
import { Item, ItemActions, ItemContent, ItemDescription, ItemMedia, ItemTitle } from '@/components/ui/item';
import type { Host } from '../../core/app/hosts.ts';
import * as copy from '../../core/copy/copy.generated.ts';
import type { Preferences } from '../../core/preferences/preferences.generated.ts';
import { archiveNote } from '../../core/sessions/archive.ts';
import { pendingWork } from '../../core/sessions/activity.ts';
import type { SessionRow, SessionStatus } from '../../core/sessions/rows.ts';
import type { ListedSession } from '../../core/sessions/sessions.ts';
import { modelWords } from '../fleet/epic/timeline-agents.ts';
import { ProjectIcon } from '../projects/ProjectIcon.tsx';
import { PlaceName } from './PlaceName.tsx';
import { ProviderMarks } from './ProviderMarks.tsx';
import { RowActions } from './RowActions.tsx';
import { SessionContextMenu, SessionMenuButton } from './SessionMenu.tsx';
import { stateWords, statusWords, titleOf } from './session-words.ts';
import { TimeLabel } from './TimeLabel.tsx';
import type { SessionDeeds } from './useSessionDeeds.ts';
import { useTurning } from './useTurning.ts';
import { PullRequestBadge } from './WorkPill.tsx';

type Props = { row: SessionRow; host: Host; deeds: SessionDeeds; /** The groups are not the projects. */ showsProject: boolean; hostName?: string; chosen: Preferences; now: number };
const locale = navigator.language;

const noteWords = ({ session }: SessionRow, now: number) => {
  const note = session.archived ? archiveNote(session, now) : undefined;
  if (note === undefined) return undefined;
  if ('kept' in note) return copy.archiveNoteKept(locale);
  return note.deletedIn === 0 ? copy.archiveNoteDeletesSoon(locale) : copy.archiveNoteDeletesIn(locale, { days: note.deletedIn });
};

const sayingLook = { needsYou: 'font-medium text-amber-700 dark:text-amber-400', working: 'text-violet-700 dark:text-violet-300', background: 'text-sky-700 dark:text-sky-300' };
/** What it is doing, or the last thing the agent said. */
const sayingWords = (session: ListedSession, status: SessionStatus) => (pendingWork(session) ? stateWords(session, status) : session.lastMessage || copy.sessionNoReplyYet(locale));

/** A session in a page of them, with more said of it than in the sidebar. */
export function SessionLine({ row, host, deeds, showsProject, hostName, chosen, now }: Props) {
  const { session, status, snoozed, project, listed, base, answers } = row;
  const { archived, scratch, pinned, turns, model } = session;
  const turning = useTurning(row);
  const menu = { row, deeds, looking: false, inList: archived === false, now };
  const details: ReactNode[] = [<PlaceName key="place" row={row} />, turns > 0 && copy.sessionTurns(locale, { count: turns }), model && modelWords(model), hostName, noteWords(row, now)].filter(Boolean);
  const saying = status === 'needsYou' ? sayingLook.needsYou : turning && turning !== 'finished' ? sayingLook[turning] : undefined;
  const atRest = 'group-focus-within/row:invisible group-hover/row:invisible group-has-data-popup-open/row:invisible';
  return (
    <SessionContextMenu {...menu} trigger={<Item size="sm" className={cn('group/row relative items-start py-2 hover:bg-muted/50', (answers === false || archived || snoozed) && 'opacity-60')} />}>
      <ItemMedia><ProjectIcon host={host} project={listed} path={base} name={project} scratch={scratch} isQuiet turning={turning} /></ItemMedia>
      <ItemContent className="min-w-0">
        <ItemTitle className="max-w-full">
          {pinned && archived === false && <PinIcon aria-label={copy.sessionPinned(locale)} className="size-3 shrink-0 text-muted-foreground" />}
          <RowButton data-row onClick={deeds.open}><span className="truncate">{titleOf(session)}</span></RowButton>
          <span className="sr-only">{statusWords[status]}</span>
          {showsProject && <Badge variant="outline" className="text-muted-foreground">{project || copy.sessionScratch(locale)}</Badge>}
          {archived ? <Badge variant="outline">{copy.sessionArchivedTag(locale)}</Badge> : snoozed && <Badge variant="outline">{copy.sessionSnoozedTag(locale)}</Badge>}
        </ItemTitle>
        <ItemDescription className={cn('line-clamp-2', saying)}>{sayingWords(session, status)}</ItemDescription>
        <div className="flex min-w-0 flex-wrap items-center gap-1.5 text-xs text-muted-foreground">
          {details.map((detail, at) => <Fragment key={at}>{at > 0 && '·'}{typeof detail === 'string' ? <span>{detail}</span> : detail}</Fragment>)}
          {session.pr && <PullRequestBadge pr={session.pr} />}
          {session.diff && <LineCounts {...session.diff} />}
        </div>
      </ItemContent>
      <div className={cn('flex flex-col items-end gap-1.5 text-xs text-muted-foreground tabular-nums', atRest)}><TimeLabel row={row} chosen={chosen} now={now} /><ProviderMarks names={session.providers} host={host} /></div>
      <ItemActions className="absolute top-1/2 right-3 z-10 -translate-y-1/2 gap-1 opacity-0 transition-opacity group-focus-within/row:opacity-100 group-hover/row:opacity-100 has-data-popup-open:opacity-100">
        <RowActions row={row} deeds={deeds} now={now} isFilled />
        <SessionMenuButton {...menu} trigger={<Button variant="secondary" size="icon-xs" className="rounded-full" aria-label={copy.hostMore(locale)} />}><EllipsisIcon /></SessionMenuButton>
      </ItemActions>
    </SessionContextMenu>
  );
}
