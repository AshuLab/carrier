import { expect, test, vi } from 'vitest';
import { preferencesStore } from '../preferences/preferences.ts';
import type { SessionRow } from '../sessions/rows.ts';
import { appCommands } from './commands.ts';
import { navigation } from './navigation.ts';

const memory = () => {
  const kept = new Map<string, string>();
  return { getItem: (key: string) => kept.get(key) ?? null, setItem: (key: string, value: string) => void kept.set(key, value) };
};
const row = (id: string, sortedAt: number) => ({ hostId: 'local', answers: true, base: '/w', project: 'w', sortedAt, status: 'idle', snoozed: false, session: { id, archived: false, pinned: false, scratch: false, background: [], state: 'idle', lastActiveAt: sortedAt } }) as unknown as SessionRow;

test('back and forward through the places, and the next session in the order of the sidebar', () => {
  const where = navigation({ state: () => ({ hosts: [] }) }, memory());
  const rows = [row('b', 2), row('a', 3), row('c', 1)];
  const all = { state: () => ({ rows, hosts: [{ id: 'local', name: 'x', answers: true }], now: 5 }) };
  const run = appCommands({ hosts: { find: () => undefined }, all, where, preferences: preferencesStore(memory()), fleet: { subscribe: () => () => {} } } as unknown as Parameters<typeof appCommands>[0], () => true);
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
  expect(where.state()).toEqual({ hostId: 'local', session: undefined, epic: { repo: 'a/b', issue: 1 } });
  run.back!();
  expect(open()).toBe('a');
});

test('stopping Fleet asks first while it works on epics', () => {
  const stopFleet = vi.fn(async () => {});
  const fleet = { state: () => ({ status: 'connected' }), snapshot: { state: () => ({ value: { epics: [{ status: 'running' }] } }) }, stopFleet };
  const app = { fleet } as unknown as Parameters<typeof appCommands>[0];
  appCommands({ ...app, where: {} as never }, () => false).startOrStop!();
  expect(stopFleet).not.toHaveBeenCalled();
  appCommands({ ...app, where: {} as never }, () => true).startOrStop!();
  expect(stopFleet).toHaveBeenCalledOnce();
});
