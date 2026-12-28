import { expect, test } from 'vitest';
import type { ListedSession } from '../sessions/sessions.ts';
import { callDays, callLength, callLog, callName, callsBeside, callTitle } from './log.ts';

const christmas = new Date(2026, 11, 25, 17, 44).getTime();
const call = (id: string, createdAt: number, title: string | null = null, callSeconds?: number) => ({ id, agent: 'claude', createdAt, title, callSeconds, lastMessage: null }) as unknown as ListedSession;
const log = callLog({ calls: [call('old', christmas - 86_400_000, '¿Cómo va la sesión del login?', 192), call('new', christmas, 'Operador'), call('mid', christmas - 60_000, 'Operator')] });

test('the history has the newest first, and a call with no name yet says nothing the person said', () => {
  expect(log.map(({ id, said }) => [id, said])).toEqual([['new', undefined], ['mid', undefined], ['old', '¿Cómo va la sesión del login?']]);
  expect(callsBeside('mid', log)).toMatchObject({ older: { id: 'old' }, newer: { id: 'new' } });
  expect([callsBeside('new', log).newer, callsBeside('old', log).older, callsBeside('gone', log)]).toEqual([undefined, undefined, {}]);
  expect(callDays(log, ' ').map(({ calls }) => calls.map(({ id }) => id))).toEqual([['new', 'mid'], ['old']]);
  expect(callDays(log, 'SESION').flatMap(({ calls }) => calls.map(({ id }) => id))).toEqual(['old']);
});

test('a call is titled by its day, its time and how long it lasted, with the year when it is another', () => {
  const [entry] = callLog({ calls: [call('a', christmas, null, 192)] });
  expect(callTitle(entry!, christmas, 'en-US')).toMatch(/^Friday, December 25 .*5:44.* · 3m 12s$/);
  expect(callTitle(entry!, christmas, 'es-ES')).toMatch(/^Viernes, 25 de diciembre.*17:44/);
  expect(callTitle({ ...entry!, seconds: undefined }, christmas + 30 * 86_400_000, 'en-US')).toMatch(/2026(?!.*·)/);
  expect([12, 192, 3900].map(callLength)).toEqual(['12s', '3m 12s', '1h 05m']);
});

test('a call is named by the first sentence with something in it', () => {
  expect([[], ['hola'], ['hola', '¿cómo va el login?', 'bien']].map(callName)).toEqual([undefined, 'hola', '¿cómo va el login?']);
});
