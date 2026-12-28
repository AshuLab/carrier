import type { ListedProject } from '../../../../src/client/connection/protocol.ts';
import type { FleetWork } from '../fleet/standing.ts';
import type { SettingsPage } from '../preferences/capabilities.ts';
import type { ShortcutCommand } from '../preferences/shortcuts.ts';
import { expand } from '../projects/workspace.ts';
import { ordered } from '../sessions/groups.ts';
import { isListed, keyOf, type SessionRow } from '../sessions/rows.ts';

// What the command palette lists. An entry says where it goes or what it does; the page has its words, and runs it.

export type PaletteProject = { hostId: string; project: ListedProject; /** Its sessions that are not archived. */ sessions: number; lastActiveAt?: number };
export type PaletteEntry = { id: string } & (
  | { does: 'view'; view: 'sessions' | 'carrier' | 'archive' | 'usage' | 'settings' }
  | { does: 'newSession' }
  | { does: 'session'; row: SessionRow }
  | { does: 'settings'; page: SettingsPage }
  | { does: 'project'; of: PaletteProject }
  /** An action of the table of shortcuts, whose keys it shows. */
  | { does: 'command'; command: ShortcutCommand }
  | { does: 'dictate' | 'switchTheme' }
);
export type PaletteInput = {
  sessions: SessionRow[];
  projects: PaletteProject[];
  pages: SettingsPage[];
  fleet: FleetWork['is'];
  /** The actions there is a way to run now. */
  runs: ReadonlySet<string>;
  /** A session is on screen. */
  inSession: boolean;
};

/** The actions only an open session has. */
const ofSession: ShortcutCommand[] = ['stopAgent', 'archiveSession', 'search', 'focusBox', 'copyAnswer', 'foldTools'];
const ofFleet = (is: FleetWork['is']): ShortcutCommand[] => (is === 'stopped' || is === 'connecting' || is === 'stopping' ? ['startOrStop'] : ['pauseOrResume', 'checkNow', 'startOrStop']);
const commandEntry = (command: ShortcutCommand): PaletteEntry => ({ id: `command.${command}`, does: 'command', command });
const sessionEntry = (row: SessionRow): PaletteEntry => ({ id: `session.${keyOf(row)}`, does: 'session', row });
const views = ['sessions', 'carrier', 'archive', 'usage', 'settings'] as const;

export function paletteEntries({ sessions, projects, pages, fleet, runs, inSession }: PaletteInput): PaletteEntry[] {
  const open = sessions.filter(({ session }) => session.archived === false).sort((one, other) => other.sortedAt - one.sortedAt);
  return [
    ...views.map((view): PaletteEntry => ({ id: `view.${view}`, does: 'view', view })),
    { id: 'create.newSession', does: 'newSession' },
    ...open.map(sessionEntry),
    ...pages.map((page): PaletteEntry => ({ id: `settings.${page}`, does: 'settings', page })),
    ...projects.map((of): PaletteEntry => ({ id: `project.${of.hostId}|${of.project.path}`, does: 'project', of })),
    ...ofFleet(fleet).filter((command) => runs.has(command)).map(commandEntry),
    ...(runs.has('dictate') ? [{ id: 'action.dictate', does: 'dictate' } as const] : []),
    { id: 'action.switchTheme', does: 'switchTheme' },
    ...(inSession ? ofSession.filter((command) => runs.has(command)).map(commandEntry) : []),
  ];
}

/** The projects of every host, each with what its sessions say of it. */
export const paletteProjects = (hosts: { id: string; home?: string; projects: ListedProject[] }[], sessions: SessionRow[]): PaletteProject[] =>
  hosts.flatMap(({ id: hostId, home = '', projects }) =>
    projects.map((project) => {
      const mine = sessions.filter((row) => row.hostId === hostId && row.base === expand(project.path, home));
      const lastActiveAt = mine.length === 0 ? undefined : Math.max(...mine.map(({ session }) => session.lastActiveAt));
      return { hostId, project, sessions: mine.filter(({ session }) => session.archived === false).length, lastActiveAt };
    }),
  );

/** What → shows on Sessions: the ones of the sidebar by their status. */
export const browsedSessions = (sessions: SessionRow[], now: number) => ordered(sessions.filter(isListed), 'status', [], now).map(({ of, rows }) => ({ of, entries: rows.map(sessionEntry) }));

/** Where a new session can start: the projects used last, then the rest in their order, without the hidden ones. */
export function projectsToStart(projects: PaletteProject[]): PaletteProject[] {
  const shown = projects.filter(({ project }) => project.hidden !== true);
  const used = shown.filter(({ lastActiveAt }) => lastActiveAt !== undefined).sort((one, other) => other.lastActiveAt! - one.lastActiveAt!);
  return [...used, ...shown.filter(({ lastActiveAt }) => lastActiveAt === undefined)];
}
