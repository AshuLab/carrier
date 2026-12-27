import { GitBranchIcon, FolderIcon, PinIcon } from '@/components/icons';
import { SidebarMenuButton, SidebarMenuItem } from '@/components/ui/sidebar';
import type { Preferences } from '../../core/preferences/preferences.generated.ts';
import { timeWords } from '../../core/preferences/time.ts';
import * as copy from '../../core/copy/copy.generated.ts';
import type { SessionRow } from '../../core/sessions/rows.ts';
import { RowActions } from './RowActions.tsx';
import { SessionContextMenu } from './SessionMenu.tsx';
import { placeWords, titleOf } from './session-words.ts';
import { StatusMark } from './StatusMark.tsx';
import type { SessionDeeds } from './useSessionDeeds.ts';

type Props = { row: SessionRow; deeds: SessionDeeds; looking: boolean; chosen: Preferences; now: number; showsProject: boolean };

/** A session in the sidebar: what it does, its title and where it works; its actions show when it is pointed at. */
export function SidebarRow({ row, deeds, looking, chosen, now, showsProject }: Props) {
  const { session, status } = row;
  const locale = navigator.language;
  const age = status === 'needsYou' ? copy.sessionStatusNeedsYou(locale) : status === 'unread' ? copy.sessionDone(locale) : chosen['sidebar.row.age'] ? timeWords(session.lastActiveAt, now, chosen, locale) : '';
  const details = [...(showsProject && row.project ? [row.project] : []), ...(chosen['sidebar.row.branch'] ? [placeWords(row)] : [])];
  const Place = session.workspace.kind === 'worktree' ? GitBranchIcon : FolderIcon;
  return (
    <SessionContextMenu row={row} deeds={deeds} looking={looking} inList now={now} trigger={<SidebarMenuItem className="group/row" />}>
      <SidebarMenuButton isActive={looking} aria-current={looking || undefined} className="h-auto items-start py-(--row-space) [&_svg]:size-3" onClick={deeds.open}>
        <span className="flex h-5 items-center"><StatusMark status={status} /></span>
        <span className="flex min-w-0 flex-1 flex-col">
          <span className="flex h-5 items-center gap-2">
            <span className="truncate">{titleOf(session)}</span>
            {session.pinned && <PinIcon className="shrink-0 text-muted-foreground" />}
            <span className="ml-auto shrink-0 text-xs text-muted-foreground group-focus-within/row:invisible group-hover/row:invisible">{age}</span>
          </span>
          {details.length > 0 && <span className="flex items-center gap-1 text-xs text-muted-foreground"><Place className="shrink-0" /><span className="truncate">{details.join(' · ')}</span></span>}
        </span>
      </SidebarMenuButton>
      <div className="absolute top-1 right-1 flex rounded-md bg-sidebar-accent opacity-0 group-focus-within/row:opacity-100 group-hover/row:opacity-100 has-data-popup-open:opacity-100"><RowActions row={row} deeds={deeds} now={now} /></div>
    </SessionContextMenu>
  );
}
