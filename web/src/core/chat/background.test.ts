import { readFileSync } from 'node:fs';
import { expect, test } from 'vitest';
import type { TranscriptEvent } from '../../../../src/client/connection/protocol.ts';
import type { ListedSession } from '../../../../src/client/sessions/sessions.ts';
import { backgroundWork } from './background.ts';
import { answerMessage, readingsOf } from './feed/handed.ts';
import { subagentWork } from './feed/launched.ts';

const event = (id: number, kind: string, over: object) => ({ id, at: id * 1000, kind, ...over }) as unknown as TranscriptEvent;
const task = (id: number, callId: string, state: string, over: object = {}) => event(id, 'task', { callId, taskId: `t-${callId}`, state, ...over });
const events = [
  event(1, 'tool_start', { callId: 'a', tool: 'Agent', arg: '{"prompt":"Look at \\"it\\"\\nwell, cut he' }),
  task(2, 'a', 'started', { text: 'Explore', agentType: 'Explore' }),
  event(3, 'tool_start', { callId: 'r', tool: 'Read', arg: 'x', parentCallId: 'a' }),
  task(4, 'b', 'started', { text: 'Inner', parentCallId: 'a' }),
  event(5, 'assistant', { text: 'inner says', parentCallId: 'b' }),
  task(6, 'c', 'started', { text: 'Other' }),
  task(7, 'c', 'failed', { summary: 'no' }),
  event(8, 'process', { taskId: 'p1', text: 'pnpm dev', state: 'completed', ms: 5 }),
  event(9, 'process', { taskId: 'p2', text: 'inner', state: 'failed', ms: 5, parentTaskId: 't-a' }),
];
const running = [{ id: 'p3', agentWork: false, description: 'tsc' }, { id: 'p4', agentWork: false, description: 'x', parentTaskId: 't-a' }, { id: 't-a', agentWork: true, description: 'Explore' }] as never;
const read = (over: object = {}) => backgroundWork({ sessionId: 's', events, working: true, background: running, sessions: [], cleared: [], ...over });
const ids = ({ subagents, processes }: ReturnType<typeof read>) => [subagents.running.map(({ id }) => id), subagents.finished.map(({ id }) => id), processes.running.map(({ id }) => id), processes.ended.map(({ taskId }) => taskId)];

test('the subagents and processes of the main agent, and of the subagent that is looked at', () => {
  expect(ids(read())).toEqual([['a'], ['c'], ['p3'], ['p1']]);
  expect(ids(read({ scope: 't-a' }))).toEqual([['b'], [], ['p4'], ['p2']]);
  expect(ids(read({ working: false }))[1]).toEqual(['a', 'c']);
  expect(ids(read({ cleared: ['c', 'p1'] }))).toEqual([['a'], [], ['p3'], []]);
});

test('the work of one subagent, with what it was asked as far as it is kept', () => {
  const work = subagentWork(events, 'a', true)!;
  expect(work).toMatchObject({ brief: 'Look at "it"\nwell, cut he', subagent: { title: 'Explore', status: 'running' }, rows: [{ row: 'tools', calls: [{ id: 'r', status: 'running' }], subagents: [{ id: 'b' }] }] });
  expect(subagentWork(events, 'a', false)).toMatchObject({ subagent: { status: 'stopped' }, rows: [{ calls: [{ status: 'stopped' }] }] });
  expect(subagentWork(events, 'c', true)!.subagent).toMatchObject({ status: 'failed', report: 'no' });
  expect(subagentWork(events, 'none', true)).toBeUndefined();
});

test('the runs and the sessions it started, as the host says they go, and an answer that is given to it', () => {
  const { sessions } = JSON.parse(readFileSync(new URL('../../../../apple/Tests/Fixtures/chat-list.json', import.meta.url), 'utf8')) as { sessions: ListedSession[] };
  const first = sessions[0]!;
  const made = { ...sessions[1]!, createdBySessionId: first.id, state: 'idle', lastOutcome: null, preparation: 'failed' } as ListedSession;
  const { runs, created } = read({ sessionId: first.id, sessions: [first, made] });
  expect(runs.map(({ state }) => state)).toEqual(['working', 'needsYou', 'failed']);
  expect(created).toMatchObject([{ id: made.id, state: 'failed' }]);
  const back = event(1, 'handback', { session: 'x', title: 'Do', outcome: 'ok', answer: 'Done.' });
  const told = [back, event(2, 'notice', { code: 'session.notice.createdFinished', session: 'x' })];
  expect(readingsOf(told).get(1)).toBe('unread');
  expect(readingsOf([...told, event(3, 'user', { text: answerMessage('"Do" answered:', back as never) })]).get(1)).toBe('sent');
});

test('a session made on another host goes as that host says, and with no way to read it only while its answer is waited for', () => {
  const { sessions } = JSON.parse(readFileSync(new URL('../../../../apple/Tests/Fixtures/chat-list.json', import.meta.url), 'utf8')) as { sessions: ListedSession[] };
  const made = (sessionId: string, awaited: boolean) => ({ serverId: 'x', host: 'Studio', sessionId, title: sessionId, awaited });
  const first = { ...sessions[0]!, createdElsewhere: [made('known', false), made('waited', true), made('lost', false)] };
  const known = { ...sessions[1]!, id: 'known', state: 'idle', lastOutcome: 'error', preparation: null } as ListedSession;
  const { created } = read({ sessionId: first.id, sessions: [first], there: (_: string, id: string) => (id === 'known' ? known : undefined) });
  const on = { serverId: 'x', name: 'Studio' };
  expect(created).toMatchObject([{ id: 'known', state: 'failed', on }, { id: 'waited', title: 'waited', state: 'working', on }]);
});
