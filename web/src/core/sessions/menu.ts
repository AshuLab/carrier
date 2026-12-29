import type { ListedProject } from '../../../../src/client/connection/protocol.ts';
import { projectAt } from '../projects/workspace.ts';
import { pendingWork } from '../../../../src/client/sessions/activity.ts';
import type { SessionRow } from './rows.ts';
import { snoozeOffers, type SnoozeOption } from './snooze.ts';

/** Why something of the menu cannot be done now: what the session still has to do, or that it is the one on screen, which opening marks as read. */
export type MenuBlock = NonNullable<ReturnType<typeof pendingWork>> | 'looking';
export type SessionMenuItem = { off?: MenuBlock } & (
  | { do: 'stop' | 'pin' | 'unpin' | 'bringBack' | 'markRead' | 'markUnread' | 'sleep' | 'rename' | 'newTitle' | 'filterBy' | 'archive' | 'restore' | 'delete' }
  | { do: 'snooze'; offers: { option: SnoozeOption; until: number }[] }
  /** On its branch, or in its project when it works in the folder itself. */
  | { do: 'newSession'; branch?: string }
  | { do: 'projectSettings'; path: string }
  | { do: 'copy'; of: { what: 'path' | 'branch' | 'id'; words: string }[] }
);
type Where = {
  /** It is the one on screen. */
  looking: boolean;
  /** Where one can be begun and marked: the list and the sidebar, and not the Archive. */
  inList: boolean;
  canFilter: boolean;
  /** The ones of its host. */
  projects: ListedProject[];
  home?: string;
};

const when = (is: boolean, item: SessionMenuItem): SessionMenuItem[] => (is ? [item] : []);

/** What can be done with a session, in the parts the Mac app's menu has (`apple/Sources/CarrierCore/Chat/ChatArchive.swift`), but for opening a terminal. */
export function sessionMenu({ session, status, snoozed, base }: SessionRow, { looking, inList, canFilter, projects, home = '' }: Where, now: number): SessionMenuItem[][] {
  const { archived, pinned, scratch, workspace, folder, id, live } = session;
  const pending = pendingWork(session);
  const off = pending && { off: pending };
  const branch = workspace.kind === 'worktree' ? workspace.branch : undefined;
  const project = scratch ? undefined : projectAt(projects, base, home);
  const listed: SessionMenuItem[] = [
    { do: pinned ? 'unpin' : 'pin' },
    snoozed ? { do: 'bringBack' } : { do: 'snooze', offers: snoozeOffers(now), ...off },
    ...when(inList, { do: status === 'unread' ? 'markRead' : 'markUnread', ...(looking && { off: 'looking' }) }),
    ...when(live && pending === undefined, { do: 'sleep' }),
  ];
  const parts: SessionMenuItem[][] = [
    [...when(pending === 'working' || pending === 'background', { do: 'stop' }), ...(archived ? [] : listed)],
    [{ do: 'rename' }, { do: 'newTitle' }],
    [
      ...when(inList && archived === false && scratch === false, { do: 'newSession', ...(branch !== undefined && { branch }) }),
      ...(project ? when(true, { do: 'projectSettings', path: project.path }) : []),
      { do: 'copy', of: [{ what: 'path', words: folder }, ...(branch === undefined ? [] : [{ what: 'branch', words: branch } as const]), { what: 'id', words: id }] },
      ...when(canFilter, { do: 'filterBy' }),
    ],
    [archived ? { do: 'restore' } : { do: 'archive', ...off }, { do: 'delete', ...off }],
  ];
  return parts.filter((part) => part.length > 0);
}
