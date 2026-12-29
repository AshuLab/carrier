import { readFileSync } from 'node:fs';
import { expect, test } from 'vitest';
import type { TranscriptEvent } from '../../../../../src/client/connection/protocol.ts';
import { contextUse, endedProcesses, sentBefore } from './around.ts';
import { toolKind } from './calls.ts';
import { feedRows } from './feed.ts';
import { preparations } from './preparations.ts';
import type { FeedRow } from './rows.ts';

// The transcripts are the ones the apps' tests read, so both clients show the same of each.
const fixture = (name: string) => (JSON.parse(readFileSync(new URL(`../../../../../apple/Tests/Fixtures/chat-events-${name}.json`, import.meta.url), 'utf8')) as { events: TranscriptEvent[] }).events;
const names = ['approval', 'background', 'everything', 'finished', 'fork-handoff', 'fork-no-files', 'fork-preparing', 'forkable', 'hand-backs', 'preparing', 'question', 'running', 'stopped', 'streaming', 'subagents-launches', 'subagents', 'tools-all', 'tools', 'unread'];

const event = (id: number, more: object) => ({ id, at: id * 1000, ...more }) as unknown as TranscriptEvent;
const kindsOf = (rows: FeedRow[]) => rows.map(({ row }) => row);

test('no transcript leaves two rows with one id, a call running after its turn, or an agent message out', () => {
  for (const name of names) {
    const events = fixture(name);
    const rows = feedRows(events, { working: false });
    expect(new Set(rows.map(({ id }) => id)).size, name).toBe(rows.length);
    const said = events.filter((one) => one.kind === 'assistant' && one.parentCallId === undefined).length;
    expect(rows.filter(({ row }) => row === 'agent').length, name).toBe(said);
    if (events.at(-1)?.kind === 'turn_end') expect(rows.flatMap((row) => (row.row === 'tools' ? row.calls : [])).filter(({ status }) => status === 'running'), name).toEqual([]);
  }
});

test('calls and thoughts in a row are one group, and what a stop cut says so', () => {
  const rows = feedRows([
    event(1, { kind: 'user', text: 'go' }),
    event(2, { kind: 'reasoning', text: 'hm' }),
    event(3, { kind: 'tool_start', callId: 'a', tool: 'Read', arg: 'x.ts' }),
    event(4, { kind: 'tool_end', callId: 'a', tool: 'Read', output: ['1', ''] }),
    event(5, { kind: 'reasoning', text: 'and' }),
    event(6, { kind: 'tool_start', callId: 'b', tool: 'mcp__linear__get', arg: '' }),
    event(7, { kind: 'turn_end', outcome: 'interrupted', usage: { inputTokens: 5, context_tokens: 90, context_window: 200 }, model: 'm' }),
  ]);
  expect(kindsOf(rows)).toEqual(['user', 'tools', 'turnEnd', 'stopped']);
  expect(rows[1]).toMatchObject({
    id: 'e2', since: 1000, thoughts: [{ text: 'hm', before: 0 }, { text: 'and', before: 1 }],
    calls: [{ kind: 'read', status: 'ok', output: ['1'], endedAt: 4000 }, { kind: 'mcp', status: 'stopped' }],
  });
  expect(rows[2]).toMatchObject({ summary: { input: 5, context: 90, ms: 6000, model: 'm' } });
  expect(contextUse(rows)).toEqual({ tokens: 90, window: 200 });
});

test('a subagent holds its own calls, and stops with the session', () => {
  const events = [
    event(1, { kind: 'tool_start', callId: 'a', tool: 'Task' }),
    event(2, { kind: 'task', callId: 'a', taskId: 't', state: 'started', text: 'look', agentType: 'Explore' }),
    event(3, { kind: 'tool_start', callId: 'in', tool: 'Grep', parentCallId: 'a' }),
  ];
  const [row] = feedRows(events);
  expect(row).toMatchObject({ row: 'tools', calls: [], subagents: [{ title: 'look', type: 'Explore', status: 'running', steps: 1, step: { call: { tool: 'Grep' } } }] });
  expect(feedRows(events, { working: false })[0]).toMatchObject({ subagents: [{ status: 'stopped', calls: [{ status: 'stopped' }] }] });
  const done = feedRows([...events, event(4, { kind: 'task', callId: 'a', taskId: 't', state: 'completed', summary: ' found ' })]);
  expect(done[0]).toMatchObject({ subagents: [{ status: 'completed', report: 'found' }] });
});

test('an approval waits, is answered, or ended with no answer', () => {
  const asked = event(1, { kind: 'approval', approvalId: 'x', tool: 'Bash', choices: [] });
  expect(feedRows([asked], { waiting: ['x'] })).toMatchObject([{ state: 'waiting' }]);
  expect(feedRows([asked])).toMatchObject([{ state: 'gone' }]);
  expect(feedRows([asked, event(2, { kind: 'approval_answered', approvalId: 'x', choiceId: 'yes' })])).toMatchObject([{ state: 'answered', choiceId: 'yes' }]);
});

test('what was handed over says who has it, and what came back whether the agent read it', () => {
  const start = 'mcp__carrier-sessions__provider_run_start';
  const rows = feedRows([
    event(1, { kind: 'tool_start', callId: 'a', tool: start, arg: '{"account":"codex","task":"say \\"hi\\" and' }), // the host cuts a long argument
    event(2, { kind: 'tool_end', callId: 'a', tool: start, output: ['{"runId": "r1"}'] }),
    event(3, { kind: 'tool_start', callId: 'w', tool: 'mcp__carrier-sessions__provider_run_wait' }),
    event(4, { kind: 'handback', session: 'r1', title: 'T', run: true, outcome: 'ok', answer: 'done' }),
    event(5, { kind: 'notice', text: '', code: 'session.notice.runFinished', session: 'r1' }),
  ]);
  expect(rows).toMatchObject([{ row: 'handedOver', made: 'run', agent: 'codex', task: 'say "hi" and', to: 'r1', status: 'ok' }, { row: 'handedBack', reading: 'unread' }]);
  expect(feedRows([event(1, { kind: 'page', page: 'p', title: 'Sales' }), event(2, { kind: 'page', page: 'q', title: '' })])).toMatchObject([{ row: 'page', page: 'p', title: 'Sales' }, { row: 'page', title: 'HTML' }]);
  const back = [event(1, { kind: 'handback', session: 's', title: 'T', run: false, outcome: 'ok', answer: 'done' })];
  const readings = (more: TranscriptEvent[]) => feedRows([...back, ...more]).flatMap((row) => (row.row === 'handedBack' ? [row.reading] : []));
  expect(readings([])).toEqual(['pending']);
  expect(readings([event(2, { kind: 'wake', session: 's' })])).toEqual(['read']);
  const ended = event(2, { kind: 'notice', text: '', code: 'session.notice.createdFinished', session: 's' });
  expect(readings([ended, event(3, { kind: 'user', text: '"T" answered:\n\ndone' })])).toEqual(['sent']);
});

test('a session made on another host names it, and is not one to open here', () => {
  const tool = 'mcp__carrier-sessions__session_create';
  const [row] = feedRows([
    event(1, { kind: 'tool_start', callId: 'a', tool, arg: '{"host":"studio","task":"index"}' }),
    event(2, { kind: 'tool_end', callId: 'a', tool, output: ['{"sessionId": "s1", "host": "Mac Studio", "serverId": "x"}'] }),
  ]);
  expect(row).toMatchObject({ row: 'handedOver', host: 'Mac Studio', status: 'ok' });
  expect(row).not.toHaveProperty('to');
});

test('a session made by naming its own host opens here like any other', () => {
  const tool = 'mcp__carrier-sessions__session_create';
  const [row] = feedRows([
    event(1, { kind: 'tool_start', callId: 'a', tool, arg: '{"host":"this-one","task":"index"}' }),
    event(2, { kind: 'tool_end', callId: 'a', tool, output: ['{"sessionId": "s1"}'] }),
  ]);
  expect(row).toMatchObject({ row: 'handedOver', to: 's1', host: undefined, status: 'ok' });
});

test('a fork is offered on the answer that ends its turn while nothing works, and /clear says what it freed', () => {
  const events = [
    event(1, { kind: 'user', text: 'a' }), event(2, { kind: 'assistant', text: 'b' }), event(3, { kind: 'assistant', text: 'c' }),
    event(4, { kind: 'turn_end', outcome: 'ok', forkable: true, usage: { context_tokens: 70 } }),
    event(5, { kind: 'user', text: '/clear' }), event(6, { kind: 'turn_end', outcome: 'ok' }),
  ];
  const rows = feedRows(events, { working: false });
  expect(feedRows(events).some((row) => row.row === 'agent' && row.forkAt !== undefined)).toBe(false);
  expect(rows.flatMap((row) => (row.row === 'agent' ? [row.forkAt] : []))).toEqual([undefined, 4]);
  expect(rows.at(-1)).toMatchObject({ row: 'cleared', freed: 70 });
  expect(contextUse(rows)).toBeUndefined();
});

test('the first preparation goes under the first message, and a worktree brought back under the one that asked for it', () => {
  const step = (id: number, name: string, status: string) => event(id, { kind: 'step', step: name, status });
  const events = [
    step(1, 'worktree', 'running'), step(2, 'worktree', 'done'), step(3, 'agent', 'done'), event(4, { kind: 'user', text: 'a' }), event(5, { kind: 'assistant', text: 'b' }),
    event(6, { kind: 'user', text: 'c' }), step(7, 'worktree', 'running'),
  ];
  expect(preparations(events, { preparation: 'running', complete: true })).toMatchObject([
    { kind: 'start', after: 'e4', live: false, ms: 2000, steps: [{ step: 'worktree', status: 'done' }, { step: 'agent' }] },
    { kind: 'restore', after: 'e6', live: true, steps: [{ status: 'running' }] },
  ]);
  expect(preparations(events, { preparation: null, complete: true })[1]).toMatchObject({ live: false, steps: [{ status: 'failed' }] });
  expect(preparations(fixture('fork-preparing'), { preparation: 'running', complete: true })).toMatchObject([{ kind: 'fork', live: true }]);
});

test('the kinds of tool, the processes that ended and what was sent before', () => {
  expect(['view_file', 'Glob', 'apply_patch', 'command', 'mcp__a__b', 'WebFetch'].map(toolKind)).toEqual(['read', 'search', 'edit', 'shell', 'mcp', 'other']);
  expect(endedProcesses(fixture('subagents-launches')).length).toBeGreaterThan(0);
  expect(sentBefore([event(1, { kind: 'user', text: 'a' }), event(2, { kind: 'user', text: 'a' }), event(3, { kind: 'user', text: 'b' }), event(4, { kind: 'user', text: 'c', from: { sessionId: 's', title: '' } })])).toEqual(['b', 'a', 'a']);
});
