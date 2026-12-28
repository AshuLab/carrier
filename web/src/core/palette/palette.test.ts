import { expect, test } from 'vitest';
import type { SessionRow } from '../sessions/rows.ts';
import { paletteEntries, paletteProjects, projectsToStart, type PaletteEntry } from './entries.ts';
import { narrowed } from './match.ts';
import { emptyBox, picked } from './recent.ts';

const find = (typed: string, ...names: string[]) => narrowed(names, typed, (name) => [name]);
const row = (id: string, sortedAt: number, base = '/home/me/web', archived = false) => ({ hostId: 'local', base, sortedAt, status: 'idle', session: { id, archived, lastActiveAt: sortedAt } }) as SessionRow;

test('a name by its start, by a word of it, by a part and by its letters, whatever the accents', () => {
  expect(find('ses', 'Close sessions', 'Obsession', 'Sessions')).toEqual(['Sessions', 'Close sessions', 'Obsession']);
  expect(find('sesion nu', 'Nueva sesión', 'Sesión')).toEqual(['Nueva sesión']);
  expect(find('home', 'Switch to the light theme', 'Home')).toEqual(['Home']);
  expect(find('stg', 'Settings')).toEqual(['Settings']);
  expect(find('sg', 'Settings')).toEqual([]);
  expect(find('  ', 'b', 'a')).toEqual(['b', 'a']);
});

test('what the palette lists, by what is open and by what Fleet does', () => {
  const base = { sessions: [row('old', 1), row('new', 2), row('gone', 3, '/x', true)], projects: [], pages: ['chat' as const], runs: new Set(['startOrStop', 'checkNow', 'stopAgent']) };
  const ids = (entries: PaletteEntry[]) => entries.map(({ id }) => id);
  const stopped = ids(paletteEntries({ ...base, fleet: 'stopped', inSession: false }));
  expect(stopped.filter((id) => id.startsWith('session.'))).toEqual(['session.local/new', 'session.local/old']);
  expect(stopped.filter((id) => id.startsWith('command.'))).toEqual(['command.startOrStop']);
  const entries = paletteEntries({ ...base, fleet: 'idle', inSession: true });
  expect(ids(entries).filter((id) => id.startsWith('command.'))).toEqual(['command.checkNow', 'command.startOrStop', 'command.stopAgent']);

  const kept = new Map<string, string>();
  const memory = { getItem: (key: string) => kept.get(key) ?? null, setItem: (key: string, value: string) => void kept.set(key, value) };
  for (const id of ['view.usage', 'gone', 'create.newSession', 'view.usage']) picked(memory, id);
  const { recent, suggested } = emptyBox(entries, memory);
  expect([ids(recent), ids(suggested)]).toEqual([['view.usage', 'create.newSession'], ['command.stopAgent']]);
});

test('a new session starts in the project used last, never in a hidden one', () => {
  const project = (path: string, hidden = false) => ({ path, name: path, hidden }) as Parameters<typeof paletteProjects>[0][number]['projects'][number];
  const projects = paletteProjects([{ id: 'local', home: '/home/me', projects: [project('~/new'), project('~/web'), project('~/api'), project('~/old', true)] }], [row('a', 5), row('b', 9, '/home/me/api', true), row('c', 99, '/home/me/old')]);
  expect(projectsToStart(projects).map(({ project: { path }, sessions }) => [path, sessions])).toEqual([['~/api', 0], ['~/web', 1], ['~/new', 0]]);
});
