import { ArchiveIcon, ChartBarIcon, CircleStopIcon, CopyIcon, FolderIcon, ListChevronsDownUpIcon, MessageCircleIcon, MessagesSquareIcon, MicIcon, PaintbrushIcon, PauseIcon, PlayIcon, PlusIcon, RefreshCwIcon, SearchIcon, SettingsIcon, SquareIcon, WorkflowIcon, type Icon } from '@/components/icons';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import type { FleetWork } from '../../core/fleet/standing.ts';
import type { PaletteEntry, PaletteProject } from '../../core/palette/entries.ts';
import type { ShortcutCommand } from '../../core/preferences/shortcuts.ts';
import { placeWords, statusWords, titleOf } from '../sessions/session-words.ts';
import { pageNames } from '../settings/page-names.ts';
import { commandNames } from './command-names.ts';

const locale = navigator.language;
type Look = { icon: Icon; title: string; aside?: string; detail?: string; kind?: string; /** The action whose keys it shows. */ command?: ShortcutCommand };

const views: Record<Extract<PaletteEntry, { does: 'view' }>['view'], Look> = {
  sessions: { icon: MessagesSquareIcon, title: commandNames.sessions, command: 'sessions' },
  carrier: { icon: WorkflowIcon, title: commandNames.carrier, command: 'carrier' },
  archive: { icon: ArchiveIcon, title: commandNames.archive, command: 'archive' },
  usage: { icon: ChartBarIcon, title: copy.sidebarUsage(locale) },
  settings: { icon: SettingsIcon, title: copy.sidebarSettings(locale) },
};
const actions: Partial<Record<ShortcutCommand, Look>> = {
  stopAgent: { icon: CircleStopIcon, title: copy.paletteActionStopAgent(locale) }, archiveSession: { icon: ArchiveIcon, title: copy.paletteActionArchiveSession(locale) },
  search: { icon: SearchIcon, title: copy.paletteActionSearchSessions(locale) }, focusBox: { icon: MessageCircleIcon, title: copy.paletteActionFocusBox(locale) },
  copyAnswer: { icon: CopyIcon, title: copy.paletteActionCopyAnswer(locale) }, foldTools: { icon: ListChevronsDownUpIcon, title: copy.paletteActionFoldTools(locale) },
  checkNow: { icon: RefreshCwIcon, title: copy.epicsToolbarCheckGithub(locale) },
};
const fleetLook = (command: ShortcutCommand, is: FleetWork['is']): Look | undefined => ({
  startOrStop: is === 'stopped' || is === 'connecting' ? { icon: PlayIcon, title: copy.lifecycleStart(locale) } : is === 'stopping' ? { icon: SquareIcon, title: copy.stopChoiceNow(locale) } : { icon: SquareIcon, title: copy.epicsToolbarStopCarrier(locale) },
  pauseOrResume: is === 'paused' ? { icon: PlayIcon, title: copy.epicsToolbarResumeIntake(locale) } : { icon: PauseIcon, title: copy.epicsToolbarPauseIntake(locale) },
}[command as 'startOrStop']);

export const projectName = ({ project }: PaletteProject) => project.name ?? project.path.split('/').filter(Boolean).at(-1) ?? project.path;

/** How each thing the palette lists is drawn. */
export function lookOf(entry: PaletteEntry, fleet: FleetWork['is'], hostName: (hostId: string) => string | undefined): Look {
  const told = (...parts: (string | undefined)[]) => parts.filter(Boolean).join(' · ');
  switch (entry.does) {
    case 'view': return views[entry.view];
    case 'newSession': return { icon: PlusIcon, title: commandNames.newSession, command: 'newSession' };
    case 'session': return { icon: MessagesSquareIcon, title: titleOf(entry.row.session), detail: told(entry.row.project, placeWords(entry.row), statusWords[entry.row.status], hostName(entry.row.hostId)), kind: copy.paletteThingSession(locale) };
    case 'settings': return { icon: SettingsIcon, title: pageNames[entry.page].title };
    case 'project': return { icon: FolderIcon, title: projectName(entry.of), aside: told(hostName(entry.of.hostId), entry.of.project.path, copy.sessionsCount(locale, { count: entry.of.sessions })) };
    case 'command': return { ...(fleetLook(entry.command, fleet) ?? actions[entry.command] ?? { icon: PlayIcon, title: commandNames[entry.command] }), command: entry.command };
    case 'dictate': return { icon: MicIcon, title: copy.statusDictateNow(locale) };
    case 'switchTheme': return { icon: PaintbrushIcon, title: copy.paletteActionSwitchTheme(locale) };
  }
}
