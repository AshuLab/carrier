import { expect, test, vi } from 'vitest';
import { preferencesStore } from '../../../../src/client/preferences/preferences.ts';
import type { SessionRow } from '../sessions/rows.ts';
import { appCommands } from './commands.ts';
import { navigation } from './navigation.ts';

const memory = () => {
  const kept = new Map<string, string>();
  return { getItem: (key: string) => kept.get(key) ?? null, setItem: (key: string, value: string) => void kept.set(key, value) };
};
const row = (id: string, sortedAt: number) => ({ hostId: 'local', answers: true, base: '/w', project: 'w', sortedAt, status: 'idle', snoozed: false, session: { id, archived: false, pinned: false, scratch: false, background: [], state: 'idle', lastActiveAt: sortedAt } }) as unknown as SessionRow;

test('back and forward through the places, and the next session in the order of the sidebar', () => {
  const where = navigation({ state: () => ({ hosts: [] }) }, memory(), memory());
  const rows = [row('b', 2), row('a', 3), row('c', 1)];
  const all = { state: () => ({ rows, hosts: [{ id: 'local', name: 'x', answers: true }], now: 5 }) };
  const run = appCommands({ hosts: { find: () => undefined }, all, where, preferences: preferencesStore(memory()), fleet: { subscribe: () => () => {} } } as unknown as Parameters<typeof appCommands>[0], { archive: async () => true, stopFleet: async () => 'now' }, () => {});
  const open = () => where.state().session?.sessionId;
  run.nextSession!();
  run.nextSession!();
  expect(open()).toBe('b');
  run.back!();
  expect(open()).toBe('a');
  run.previousSession!(); // the first one
  expect(open()).toBe('a');
  run.forward!();
  run.forward!();
  expect(open()).toBe('b');
  run.back!();
  where.openEpic({ repo: 'a/b', issue: 1 });
  run.forward!(); // going elsewhere drops what was ahead
  expect(where.state()).toEqual({ hostId: 'local', session: undefined, view: 'fleet', epic: { repo: 'a/b', issue: 1 } });
  run.back!();
  expect(open()).toBe('a');
});

test('a tab that is loaded again goes on where it was; a new one begins with a new session', () => {
  const [kept, tab] = [memory(), memory()];
  const begin = (of: ReturnType<typeof memory>) => navigation({ state: () => ({ hosts: [] }) }, kept, of);
  begin(tab).started('far', { sessionId: 'a', message: 'hello' });
  expect(begin(tab).state()).toEqual({ hostId: 'far', session: { sessionId: 'a' } });
  expect(begin(memory()).state()).toEqual({ hostId: 'far' });
  begin(tab).settings.show('roles/author');
  expect([begin(tab).state(), begin(tab).settings.state()]).toEqual([{ hostId: 'far', session: { sessionId: 'a' } }, { isOpen: true, path: 'roles/author' }]);
  tab.setItem('carrier.place', '{"hostId":"far","view":"other"}');
  expect(begin(tab).state()).toEqual({ hostId: 'far' });
  tab.setItem('carrier.place', '{"hostId":1}');
  expect(begin(tab).state()).toEqual({ hostId: 'far' });
});

test('one that was archived is not gone back to, and on screen a new one takes its place', () => {
  const where = navigation({ state: () => ({ hosts: [] }) }, memory(), memory());
  for (const sessionId of ['a', 'b', 'a', 'c']) where.open('local', { sessionId });
  where.forget('local', 'b');
  where.back();
  expect(where.state().session?.sessionId).toBe('a');
  where.back();
  expect(where.state().session).toBeUndefined();
  where.open('local', { sessionId: 'd' });
  where.forget('local', 'd');
  expect(where.state()).toEqual({ hostId: 'local' });
});

test('Settings opens over the place, goes back through its own pages, and closes when the person goes somewhere else', () => {
  const where = navigation({ state: () => ({ hosts: [] }) }, memory(), memory());
  where.open('local', { sessionId: 'a' });
  where.settings.show('roles');
  where.settings.show('about');
  where.back();
  expect([where.state().session?.sessionId, where.settings.state()]).toEqual(['a', { isOpen: true, path: 'roles' }]);
  where.forward();
  expect(where.settings.state().path).toBe('about');
  where.show('usage');
  expect(where.settings.state().isOpen).toBe(false);
  where.back();
  expect(where.state().session?.sessionId).toBe('a');
  where.settings.show();
  expect([where.settings.state(), where.settings.hasBack()]).toEqual([{ isOpen: true, path: 'about' }, false]);
});

test('Fleet is stopped after asking while it works on epics, and started only when it does not run', async () => {
  const [stopFleet, startFleet] = [vi.fn(async () => {}), vi.fn(async () => {})];
  let status = 'connected';
  const preferences = preferencesStore(memory());
  const fleet = { state: () => ({ status, answers: [] }), snapshot: { state: () => ({ value: { epics: [{ status: 'running' }], sessions: [{}] } }) }, stopFleet, startFleet };
  const press = (agrees: boolean) => appCommands({ fleet, preferences, where: {} } as unknown as Parameters<typeof appCommands>[0], { archive: async () => true, stopFleet: async () => (agrees ? 'now' : undefined) }, () => {}).startOrStop!();
  const settled = () => new Promise((resolve) => setTimeout(resolve));
  press(false);
  await settled();
  expect(stopFleet).not.toHaveBeenCalled();
  press(true);
  await settled();
  expect(stopFleet).toHaveBeenCalledOnce();
  preferences.set('stop.confirm', false); // the person does not want to be asked
  press(false);
  await settled();
  expect(stopFleet).toHaveBeenCalledTimes(2);
  status = 'lost';
  press(true);
  await settled();
  expect(startFleet).not.toHaveBeenCalled();
  status = 'noService';
  press(true);
  await settled();
  expect(startFleet).toHaveBeenCalledOnce();
});
