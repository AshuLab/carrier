import { expect, test } from 'vitest';
import { broughtBy, changeOf, sessionCall, stepKind } from './call-steps.ts';
import type { Call } from './feed/rows.ts';

const call = (tool: string, kind: Call['kind'], more: Partial<Call> = {}): Call => ({ id: 'a', tool, kind, arg: '', status: 'ok', startedAt: 1, output: [], ...more });
const own = (what: string) => `mcp__carrier-sessions__${what}`;

test('a call on another session says which, even when the host cut its argument', () => {
  expect(sessionCall({ tool: own('session_send'), arg: '{"sessionId":"s1","message":"go on wi' })).toEqual({ does: 'send', id: 's1', message: 'go on wi' });
  expect(sessionCall({ tool: own('session_read'), arg: '{}' })).toBeUndefined();
  expect(sessionCall({ tool: own('session_create'), arg: '{"sessionId":"s1"}' })).toBeUndefined();
  expect([stepKind(call(own('session_list'), 'mcp')), stepKind(call('mcp__x__y', 'mcp')), stepKind(call('WebFetch', 'other')), stepKind(call('TodoWrite', 'other'))]).toEqual(['session-list', 'mcp', 'web', 'other']);
});

test('what a read and a list brought; an answer that was cut brings nothing', () => {
  const read = JSON.stringify({ events: [{ kind: 'user', text: 'hi' }, { kind: 'tool_start' }, { kind: 'assistant', text: 'hello' }] });
  expect(broughtBy({ status: 'ok', output: [read] }, { does: 'read' })).toEqual({ said: [{ mine: true, text: 'hi' }, { mine: false, text: 'hello' }] });
  expect(broughtBy({ status: 'ok', output: ['{"sessions":[{"title":null,"state":"working"}]}'] }, { does: 'list' })).toEqual({ listed: [{ title: undefined, state: 'working' }] });
  expect(broughtBy({ status: 'ok', output: [read.slice(0, 20)] }, { does: 'read' })).toBeUndefined();
});

test('the change of an edit, and none when it answered with words', () => {
  expect(changeOf({ kind: 'edit', output: ['@@ -1 +1 @@', '-a', '+b', ' c'] })).toEqual([{ sign: '@', text: '@@ -1 +1 @@' }, { sign: '-', text: 'a' }, { sign: '+', text: 'b' }, { sign: ' ', text: ' c' }]);
  expect(changeOf({ kind: 'edit', output: ['The file was updated'] })).toEqual([]);
  expect(changeOf({ kind: 'shell', output: ['+b'] })).toEqual([]);
});
