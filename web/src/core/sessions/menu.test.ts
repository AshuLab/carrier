import { expect, test } from 'vitest';
import { sessionMenu, type SessionMenuItem } from './menu.ts';
import { sessionRows } from './rows.ts';
import type { ListedSession } from '../../../../src/client/sessions/sessions.ts';

const now = new Date(2026, 11, 23, 12).getTime();
const projects = [{ path: '~/api', name: 'The API' }] as never;
const rowOf = (over: object) => sessionRows()([{ id: 'local', name: 'Here', answers: true, projects, home: '/me', sessions: [{
  id: 'a', title: 'a', agent: 'claude', folder: '/me/api', workspace: { kind: 'folder' }, state: 'idle', live: true, turn: null, background: [], archived: false, pinned: false, scratch: false, seenAt: now, snoozedUntil: null, lastActiveAt: now, children: [], preparation: null, ...over,
} as unknown as ListedSession] }], now)[0]!;
const menu = (over: object, where: object = {}) => sessionMenu(rowOf(over), { looking: false, inList: true, canFilter: false, projects, home: '/me', ...where }, now).flat();
const names = (items: SessionMenuItem[]) => items.map((item) => (item.off ? `${item.do} (${item.off})` : item.do));

test('a session at rest can be begun from, marked and put away', () => {
  const items = menu({}, { canFilter: true });
  expect(names(items)).toEqual(['pin', 'snooze', 'markUnread', 'sleep', 'rename', 'newTitle', 'newSession', 'projectSettings', 'copy', 'filterBy', 'archive', 'delete']);
  expect(items.find((item) => item.do === 'projectSettings')).toMatchObject({ path: '~/api' });
  expect(items.find((item) => item.do === 'copy')).toMatchObject({ of: [{ what: 'path', words: '/me/api' }, { what: 'id', words: 'a' }] });
});

test('one that works can be stopped and not put away, and the one on screen is not marked', () => {
  expect(names(menu({ state: 'working', turn: { startedAt: now } }, { looking: true }))).toEqual(['stop', 'pin', 'snooze (working)', 'markUnread (looking)', 'rename', 'newTitle', 'newSession', 'projectSettings', 'copy', 'archive (working)', 'delete (working)']);
  expect(names(menu({ state: 'waiting_approval', turn: { startedAt: now } }))).not.toContain('stop');
});

test('a new one goes on its branch; a scratch one has no project, and the Archive offers little', () => {
  const branch = menu({ workspace: { kind: 'worktree', base: '/me/api', branch: 'fix' }, folder: '/trees/x' });
  expect(branch.find((item) => item.do === 'newSession')).toEqual({ do: 'newSession', branch: 'fix' });
  expect(branch.find((item) => item.do === 'copy')).toMatchObject({ of: [{ words: '/trees/x' }, { words: 'fix' }, { words: 'a' }] });
  expect(names(menu({ scratch: true, folder: '/s/1' }))).toEqual(['pin', 'snooze', 'markUnread', 'sleep', 'rename', 'newTitle', 'copy', 'archive', 'delete']);
  expect(names(menu({ archived: true, live: false }, { inList: false }))).toEqual(['rename', 'newTitle', 'projectSettings', 'copy', 'restore', 'delete']);
});
