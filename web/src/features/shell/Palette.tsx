import { useState, useSyncExternalStore } from 'react';
import type { AllSessions } from '../../core/app/all-sessions.ts';
import type { Commands } from '../../core/app/commands.ts';
import { shownHosts, type Hosts } from '../../core/app/hosts.ts';
import type { Navigation } from '../../core/app/navigation.ts';
import type { EpicActions } from '../../core/fleet/epics/actions.ts';
import type { Fleet } from '../../core/fleet/fleet.ts';
import { fleetWork } from '../../core/fleet/standing.ts';
import { browsedSessions, paletteEntries, paletteProjects, projectsToStart, type PaletteEntry, type PaletteProject } from '../../core/palette/entries.ts';
import { narrowed } from '../../core/palette/match.ts';
import { emptyBox, picked } from '../../core/palette/recent.ts';
import { settingsPath } from '../../core/settings/place.ts';
import { settingsPages, type Platform } from '../../core/preferences/capabilities.ts';
import type { PreferencesStore } from '../../../../src/client/preferences/preferences.ts';
import { shortcutTable } from '../../core/preferences/shortcuts.ts';
import { comboWords } from '../../core/preferences/global-keys.ts';
import { EmptyLine } from '@/components/EmptyState';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import { groupTitle } from '../sessions/session-words.ts';
import { FolderIcon } from '@/components/icons';
import { LOCAL } from '../../core/app/hosts.ts';
import { lookOf, projectName } from './palette-looks.tsx';
import { PaletteBox, type PaletteRow } from './PaletteBox.tsx';
import { PaletteMessage } from './PaletteMessage.tsx';

export type PaletteProps = {
  hosts: Hosts;
  all: AllSessions;
  fleet: Fleet;
  epics: EpicActions;
  where: Navigation;
  preferences: PreferencesStore;
  platform: Platform;
  commands: Commands;
  goTo(place: string): void;
  close(): void;
};
const locale = navigator.language;
type Step = { is: 'browse' } | { is: 'projects' } | { is: 'message'; of: PaletteProject };

/** Goes to places and runs actions from the keyboard. */
export function Palette({ hosts, all, fleet, where, preferences, platform, commands, goTo, close }: Omit<PaletteProps, 'epics'>) {
  const { rows: every, hosts: named, now } = useSyncExternalStore(all.subscribe, all.state);
  const link = useSyncExternalStore(fleet.subscribe, fleet.state);
  const { value: snapshot } = useSyncExternalStore(fleet.snapshot.subscribe, fleet.snapshot.state);
  const [typed, type] = useState('');
  const [step, setStep] = useState<Step>();
  const [problem, setProblem] = useState('');
  const [starting, setStarting] = useState(false);
  const table = shortcutTable(preferences, platform);
  const listed = shownHosts(hosts.state().hosts);
  const hostName = (hostId: string) => (named.length > 1 ? named.find(({ id }) => id === hostId)?.name : undefined);
  const ofHosts = listed.map(({ id, catalog }) => ({ id, home: catalog.state().info?.home, projects: catalog.state().projects }));
  const projects = paletteProjects(ofHosts, every);
  const work = fleetWork(link, snapshot).is;
  const entries = paletteEntries({
    sessions: every,
    projects,
    pages: settingsPages(platform),
    fleet: work,
    runs: new Set(Object.keys(commands)),
    inSession: where.state().session !== undefined,
  });
  const go = (next?: Step) => {
    setStep(next);
    setProblem('');
    type('');
  };
  const run = (entry: PaletteEntry) => {
    picked(localStorage, entry.id);
    if (entry.does === 'newSession') return go({ is: 'projects' });
    close(); // the keyboard goes back first, to where the action finds it
    if (entry.does === 'session') where.open(entry.row.hostId, { sessionId: entry.row.session.id });
    else if (entry.does === 'command') commands[entry.command]?.();
    else if (entry.does === 'switchTheme') preferences.set('appearance.colorScheme', isDark(preferences) ? 'light' : 'dark');
    else if (entry.does === 'settings') where.settings.show(settingsPath(entry.page));
    else if (entry.does === 'project') where.settings.show(settingsPath('projects', entry.of.project.path, ...(entry.of.hostId === LOCAL ? [] : [entry.of.hostId])));
    else if (entry.does === 'view') goTo(entry.view);
  };
  const openDraft = ({ hostId, project }: PaletteProject) => {
    close();
    where.chooseHost(hostId);
    void hosts.find(hostId)!.newSession.chooseFolder(project.path);
  };
  const start = async (of: PaletteProject) => {
    if (typed.trim() === '') return openDraft(of);
    const { hostId, project } = of;
    const host = hosts.find(hostId)!;
    setStarting(true);
    setProblem('');
    try {
      const session = await host.startNow(project.path, typed);
      close();
      where.started(hostId, session);
    } catch (error) {
      setProblem((error as Error).message);
      setStarting(false);
    }
  };
  const rowOf = (entry: PaletteEntry, group?: string): PaletteRow => {
    const { icon: Icon, command, ...look } = lookOf(entry, work, hostName);
    const combo = command && table.comboFor(command);
    return {
      ...look, id: entry.id, icon: <Icon />, group, pick: () => run(entry),
      ...(combo && { keys: comboWords(combo, platform.mac) }),
      ...(entry.id === 'view.sessions' && { into: () => go({ is: 'browse' }) }),
      ...(entry.does === 'project' && entry.of.project.hidden !== true && { also: () => go({ is: 'message', of: entry.of }) }),
    };
  };
  const textsOf = (entry: PaletteEntry) => [lookOf(entry, work, hostName).title, ...(entry.does === 'session' ? [entry.row.project] : [])];
  const back = step && (() => go(step.is === 'message' ? { is: 'projects' } : undefined));
  const box = { typed, type, close, back, label: copy.shortcutPalette(locale) };
  const nothing = <EmptyLine>{typed.trim() === '' ? copy.paletteEmptyList(locale) : copy.paletteNoMatch(locale, { query: typed.trim() })}</EmptyLine>;

  if (step?.is === 'message') {
    const { of } = step;
    const rows = [{ id: 'start', icon: null, title: '', pick: () => void start(of), also: () => openDraft(of) }];
    return (
      <PaletteBox {...box} field={copy.paletteMessageField(locale)} rows={rows} busy={starting} footer={() => copy.paletteMessageHint(locale)}>
        <PaletteMessage of={of} settings={hosts.find(of.hostId)?.catalog.state().settings} hasText={typed.trim() !== ''} isStarting={starting} problem={problem} />
      </PaletteBox>
    );
  }
  if (step?.is === 'projects') {
    const offered = projectsToStart(projects);
    const rows = narrowed(offered, typed, (of) => [projectName(of)]).map((of): PaletteRow => ({
      id: `${of.hostId}|${of.project.path}`,
      icon: <FolderIcon />,
      title: projectName(of),
      aside: [hostName(of.hostId), of.project.path].filter(Boolean).join(' · '),
      kind: of === offered[0] && of.lastActiveAt !== undefined ? copy.paletteLastUsed(locale) : undefined,
      pick: () => go({ is: 'message', of }),
    }));
    return <PaletteBox {...box} field={copy.paletteProjectField(locale)} rows={rows} footer={() => copy.paletteBackHint(locale)}>{rows.length === 0 && nothing}</PaletteBox>;
  }
  if (step?.is === 'browse') {
    const rows = browsedSessions(every, now).flatMap((group) => narrowed(group.entries, typed, textsOf).map((entry) => ({ ...rowOf(entry, groupTitle({ of: group.of, rows: [] })), kind: undefined })));
    return <PaletteBox {...box} field={copy.paletteBrowseSessionsField(locale)} rows={rows} footer={() => copy.paletteBrowseBackHint(locale)}>{rows.length === 0 && nothing}</PaletteBox>;
  }
  const empty = emptyBox(entries, localStorage);
  const offered = [...empty.recent, ...empty.suggested];
  const rows = typed.trim() === ''
    ? [...empty.recent.map((entry) => rowOf(entry, copy.paletteGroupRecent(locale))), ...[...empty.suggested, ...entries.filter((entry) => entry.does === 'view' && offered.includes(entry) === false)].map((entry) => rowOf(entry, copy.paletteGroupSuggested(locale)))]
    : narrowed(entries, typed, textsOf).map((entry) => rowOf(entry));
  const footer = (row?: PaletteRow) => (row?.into ? copy.paletteBrowseHint(locale) : row?.also ? copy.paletteCreateHint(locale) : copy.paletteCloseHint(locale));
  return <PaletteBox {...box} field={copy.paletteField(locale)} rows={rows} footer={footer}>{rows.length === 0 && nothing}</PaletteBox>;
}

const isDark = (preferences: PreferencesStore) => {
  const chosen = preferences.state()['appearance.colorScheme'];
  return chosen === 'system' ? matchMedia('(prefers-color-scheme: dark)').matches : chosen === 'dark';
};
