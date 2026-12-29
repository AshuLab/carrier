import { cn } from 'cn';
import type { ReactNode } from 'react';
import { PencilIcon, PinIcon } from '@/components/icons';
import { Badge } from '@/components/ui/badge';
import type { Host } from '../../core/app/hosts.ts';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import type { Preferences } from '../../../../src/client/preferences/preferences.generated.ts';
import type { SessionRow } from '../../core/sessions/rows.ts';
import { ProjectIcon } from '../projects/ProjectIcon.tsx';
import { PlaceName } from './PlaceName.tsx';
import { ProcessMark } from './ProcessMark.tsx';
import { ProviderMarks } from './ProviderMarks.tsx';
import { draftWords, statusWords } from './session-words.ts';
import { CallingWords, TimeLabel } from './TimeLabel.tsx';
import { useTurning } from './useTurning.ts';
import { WorkPill } from './WorkPill.tsx';

type Props = { row: SessionRow; host: Host; chosen: Preferences; now: number; showsProject: boolean; /** What was written in it and not sent shows. */ hasDraft: boolean; /** The title, which can be what opens it. */ title: ReactNode };

/** Something was written and not sent. */
export const DraftBadge = () => <Badge variant="warning" className="h-4 px-1.5 text-[0.625rem]"><PencilIcon />{copy.sessionDraftBadge(navigator.language)}</Badge>;

/** What a session of the sidebar says: its project and whether it works, its title and its age, where it works, and its pull request with the lines it changed. */
export function RowFace({ row, host, chosen, now, showsProject, hasDraft, title }: Props) {
  const { session, status, base, project, listed, answers } = row;
  const turning = useTurning(row);
  const { pinned, scratch } = session;
  const hasAge = chosen['sidebar.row.age'];
  const hasProject = showsProject && project !== '';
  const hasPlace = chosen['sidebar.row.branch'];
  const isCalling = hasAge === false && (status === 'needsYou' || status === 'unread'); // with no time to stand in for, its words are the second line
  const pr = chosen['sidebar.row.pullRequest'] ? session.pr : null;
  const diff = chosen['sidebar.row.diff'] ? session.diff : null;
  const hasProcess = session.background.some(({ agentWork }) => agentWork === false);
  const hasProviders = chosen['sidebar.row.providers'] && session.providers.length > 0;
  const marks = (hasProcess || hasProviders) && <span className="ml-auto flex shrink-0 items-center gap-1 pl-1"><ProcessMark session={session} />{hasProviders && <ProviderMarks names={session.providers} host={host} />}</span>;
  const hasThird = pr !== null || diff !== null;
  return (
    <div className={cn('flex min-w-0 flex-1 items-start gap-3', answers || 'opacity-50')}>
      {chosen['sidebar.row.icon'] && <ProjectIcon host={host} project={listed} path={base} name={project} scratch={scratch} isQuiet turning={turning} />}
      <div className="flex min-w-0 flex-1 flex-col gap-(--session-line-gap)">
        <div className="flex h-4.25 items-center gap-1">
          {title}
          <span className="sr-only">{statusWords[status]}</span>
          {pinned && <PinIcon className="shrink-0 text-muted-foreground" />}
          <span className="ml-auto flex min-w-19 shrink-0 justify-end pl-1 text-xs text-muted-foreground tabular-nums group-focus-within/row:invisible group-hover/row:invisible">{hasDraft && status !== 'needsYou' && status !== 'unread' ? <DraftBadge /> : hasAge && <TimeLabel row={row} chosen={chosen} now={now} />}</span>
        </div>
        {(isCalling || hasDraft || hasProject || hasPlace || (marks && hasThird === false)) && (
          <div className="flex h-3.75 items-center gap-1 text-xs text-muted-foreground">
            {isCalling ? <CallingWords status={status} /> : hasDraft ? <span className="truncate">{draftWords(session)}</span> : <>{hasProject && <span className="shrink-0">{project}</span>}{hasProject && hasPlace && '·'}{hasPlace && <PlaceName row={row} />}</>}
            {hasThird || marks}
          </div>
        )}
        {hasThird && <div className="flex h-4.25 items-center gap-2"><WorkPill pr={pr} diff={diff} />{marks}</div>}
      </div>
    </div>
  );
}
