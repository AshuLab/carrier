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
import { settingsPages, type Platform } from '../../core/preferences/capabilities.ts';
import type { PreferencesStore } from '../../core/preferences/preferences.ts';
import { shortcutTable } from '../../core/preferences/shortcuts.ts';
import { PaletteBox } from './PaletteBox.tsx';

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
type Step = { is: 'browse' } | { is: 'projects' } | { is: 'message'; of: PaletteProject };

/** With no design yet: goes to places and runs actions from the keyboard. */
export function Palette({ hosts, all, fleet, where, preferences, platform, commands, goTo, close }: Omit<PaletteProps, 'epics'>) {
  const { rows, now } = useSyncExternalStore(all.subscribe, all.state);
  const link = useSyncExternalStore(fleet.subscribe, fleet.state);
  const { value: snapshot } = useSyncExternalStore(fleet.snapshot.subscribe, fleet.snapshot.state);
  const [typed, type] = useState('');
  const [step, setStep] = useState<Step>();
  const [problem, setProblem] = useState('');
  const [starting, setStarting] = useState(false);
  const table = shortcutTable(preferences, platform);
  const ofHosts = shownHosts(hosts.state().hosts).map(({ id, catalog }) => ({ id, home: catalog.state().info?.home, projects: catalog.state().projects }));
  const projects = paletteProjects(ofHosts, rows);
  const entries = paletteEntries({
    sessions: rows,
    projects,
    pages: settingsPages(platform),
    fleet: fleetWork(link, snapshot).is,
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
    else goTo(entry.does === 'view' ? entry.view : 'settings');
  };
  const start = async ({ hostId, project }: PaletteProject) => {
    const host = hosts.find(hostId)!;
    if (typed.trim() === '') {
      close();
      where.chooseHost(hostId);
      return host.newSession.chooseFolder(project.path);
    }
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
  const itemOf = (entry: PaletteEntry) => ({
    id: entry.id,
    words: <>{titleOf(entry)} {entry.does === 'command' && <kbd>{table.comboFor(entry.command)}</kbd>}</>,
    pick: () => run(entry),
  });
  const textsOf = (entry: PaletteEntry) => [titleOf(entry), ...(entry.does === 'session' ? [entry.row.project] : [])];
  const box = { typed, type, close, ...(step && { back: () => go(step.is === 'message' ? { is: 'projects' } : undefined) }) };

  if (step?.is === 'message') {
    const { project } = step.of;
    const does = typed.trim() === '' ? 'Write it in the new session page' : starting ? 'Starting…' : 'Start';
    const items = [{ id: 'start', words: `${does} · ${project.name ?? project.path}`, pick: () => void start(step.of) }];
    return <PaletteBox {...box} label="First message" busy={starting} problem={problem} items={items} />;
  }
  if (step?.is === 'projects') {
    const items = narrowed(projectsToStart(projects), typed, ({ project }) => [project.name ?? project.path]).map((of) => ({
      id: `${of.hostId}|${of.project.path}`,
      words: `${of.project.name ?? ''} ${of.project.path}`,
      pick: () => go({ is: 'message', of }),
    }));
    return <PaletteBox {...box} label="Which project?" items={items} />;
  }
  if (step?.is === 'browse') {
    const items = browsedSessions(rows, now).flatMap((group) => narrowed(group.entries, typed, textsOf)).map(itemOf);
    return <PaletteBox {...box} label="Filter sessions" items={items} />;
  }
  const empty = emptyBox(entries, localStorage);
  const offered = new Set([...empty.recent, ...empty.suggested, ...entries.filter(({ does }) => does === 'view')]);
  const shown = typed.trim() === '' ? [...offered] : narrowed(entries, typed, textsOf);
  return <PaletteBox {...box} label="Go to something or run an action" items={shown.map(itemOf)} into={(id) => id === 'view.sessions' && go({ is: 'browse' })} />;
}

const isDark = (preferences: PreferencesStore) => {
  const chosen = preferences.state()['appearance.colorScheme'];
  return chosen === 'system' ? matchMedia('(prefers-color-scheme: dark)').matches : chosen === 'dark';
};

function titleOf(entry: PaletteEntry): string {
  if (entry.does === 'view') return entry.view;
  if (entry.does === 'session') return entry.row.session.title ?? 'Untitled';
  if (entry.does === 'settings') return entry.page;
  if (entry.does === 'project') return entry.of.project.name ?? entry.of.project.path;
  if (entry.does === 'command') return entry.command;
  return { newSession: 'New session', dictate: 'Dictate now', switchTheme: 'Switch light and dark theme' }[entry.does];
}
