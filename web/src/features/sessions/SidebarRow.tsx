import { RowButton } from '@/components/RowButton';
import { SidebarMenuButton, SidebarMenuItem } from '@/components/ui/sidebar';
import type { Host } from '../../core/app/hosts.ts';
import type { Preferences } from '../../../../src/client/preferences/preferences.generated.ts';
import type { SessionRow } from '../../core/sessions/rows.ts';
import { RowActions } from './RowActions.tsx';
import { RowFace } from './RowFace.tsx';
import { SessionContextMenu } from './SessionMenu.tsx';
import { SessionPeek } from './SessionPeek.tsx';
import { draftWords, titleOf } from './session-words.ts';
import type { SessionDeeds } from './useSessionDeeds.ts';

type Props = { row: SessionRow; host: Host; deeds: SessionDeeds; looking: boolean; chosen: Preferences; now: number; showsProject: boolean };

/** The look of a row of the sidebar with more than one line. */
export const rowLook = 'relative h-auto items-start overflow-visible px-[calc(var(--session-space)-2px)] py-(--session-space) [&_svg]:size-3';

/** A session in the sidebar; its actions show when it is pointed at. */
export function SidebarRow({ row, deeds, looking, now, ...face }: Props) {
  const hasDraft = looking === false && draftWords(row.session) !== undefined;
  const title = <RowButton aria-current={looking || undefined} className="block truncate font-[inherit]" onClick={deeds.open}>{titleOf(row.session)}</RowButton>;
  return (
    <SessionContextMenu row={row} deeds={deeds} looking={looking} inList now={now} trigger={<SidebarMenuItem className="group/row" />}>
      <SessionPeek row={row} host={face.host} home={deeds.place().home} now={now} trigger={<SidebarMenuButton isActive={looking} className={rowLook} render={<div />} />}><RowFace {...face} row={row} now={now} hasDraft={hasDraft} title={title} /></SessionPeek>
      <div className="absolute top-[calc(var(--session-space)-0.25rem)] right-[calc(var(--session-space)-0.25rem)] z-10 flex gap-0.5 opacity-0 transition-opacity group-focus-within/row:opacity-100 group-hover/row:opacity-100 has-data-popup-open:opacity-100"><RowActions row={row} deeds={deeds} now={now} hasDraft={hasDraft} /></div>
    </SessionContextMenu>
  );
}
