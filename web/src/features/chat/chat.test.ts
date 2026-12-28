import { expect, test } from 'vitest';
import type { Call, Row } from '../../core/chat/feed/rows.ts';
import { answersOf } from './answers.ts';
import { linkFiles } from './file-names.ts';
import { durationWords } from './figures.ts';
import { callLabel, callSubject, doingWords, runMs, runSummary, resultWords, runTitle, sessionDetail, stepsOf } from './tool-words.ts';

const call = (id: string, kind: Call['kind'], more: Partial<Call> = {}): Call => ({ id, tool: 'Read', kind, arg: id, status: 'ok', startedAt: 1000, endedAt: 3000, output: [], ...more });
const run = (calls: Call[], more: Partial<Row<'tools'>> = {}): Row<'tools'> => ({ id: 'r', row: 'tools', calls, thoughts: [], subagents: [], erred: false, ...more });

test('a run says what it did', () => {
  expect(runTitle(run([call('a', 'read'), call('b', 'search')]))).toBe('Explored');
  expect(runTitle(run([call('a', 'read'), call('b', 'edit')]))).toBe('Changed');
  expect(runTitle(run([call('a', 'shell')]))).toBe('Worked');
  expect(runTitle(run([], { thoughts: [{ id: 't', text: 'x', at: 1, before: 0 }] }))).toBe('Thought');
  expect(runTitle(run([call('a', 'shell', { status: 'running' })]))).toBe('Working');
  expect(runSummary(run([call('a', 'edit'), call('c', 'edit', { arg: 'a' }), call('b', 'shell')]))).toBe('1 file changed · 1 command');
});

test('what it does now, and how long it took', () => {
  const going = run([call('a', 'read'), call('src/a.ts', 'read', { status: 'running' })]);
  expect(doingWords(going)).toBe('Reading src/a.ts');
  expect(runMs(going)).toBeUndefined();
  expect(runMs(run([call('a', 'read')]))).toBe(2000);
  expect([durationWords(26_000), durationWords(125_000), durationWords(4_320_000)]).toEqual(['26s', '2m 5s', '1h 12m']);
});

test('a call of an MCP server is named by its tool', () => {
  const mcp = call('a', 'mcp', { tool: 'mcp__linear__create_issue', arg: '{}' });
  expect([callLabel(mcp), callSubject(mcp)]).toEqual(['create_issue', 'linear']);
});

test('a call on another session is said by its title, with what it brought', () => {
  const own = (what: string, more: Partial<Call>) => call('a', 'mcp', { tool: `mcp__carrier-sessions__session_${what}`, arg: '{"sessionId":"s1"}', ...more });
  const titleOf = (id: string) => (id === 's1' ? 'The login' : undefined);
  const read = own('read', { output: ['{"events":[{"kind":"user","text":"hi"},{"kind":"assistant","text":"hello"}]}'] });
  expect([callLabel(read), callSubject(read, titleOf), callSubject(read), resultWords(read)]).toEqual(['Read', 'The login', 'a session that is gone', '2 messages']);
  expect(sessionDetail(read)).toEqual(['> hi', '', 'hello']);
  expect(doingWords(run([own('send', { status: 'running' })]), titleOf)).toBe('Sending to The login');
  expect(runSummary(run([read, call('b', 'other', { tool: 'WebSearch' })]))).toBe('1 session read · 1 web lookup');
  expect(resultWords(call('c', 'edit', { output: ['-a', '+b', '+c'] }))).toBe('+2 −1');
});

test('the thoughts go between the calls they came between, and none is lost', () => {
  const thought = (id: string, before: number) => ({ id, text: id, at: 1, before });
  const steps = stepsOf(run([call('a', 'read'), call('b', 'read')], { thoughts: [thought('0', 0), thought('1', 1), thought('9', 9)] }));
  expect(steps.map((step) => ('call' in step ? step.call.id : step.thought.id))).toEqual(['0', 'a', '1', 'b', '9']);
});

test('the files a message names are links, in its words and its code spans, but not in what is a link already', () => {
  const text = (value: string) => ({ type: 'text', value });
  const tree = { type: 'root', children: [{ type: 'paragraph', children: [text('See src/a.ts and lib/src/a.ts.'), { type: 'inlineCode', value: 'src/a.ts' }, { type: 'link', url: 'https://x.y', children: [text('src/a.ts')] }] }] };
  linkFiles(['src/a.ts'])()(tree);
  const [paragraph] = tree.children;
  expect(paragraph!.children.map(({ type }) => type)).toEqual(['text', 'link', 'text', 'link', 'link']);
  expect(paragraph!.children[1]).toEqual({ type: 'link', url: 'carrier-file:src%2Fa.ts', children: [{ type: 'inlineCode', value: 'src/a.ts' }] });
  expect(paragraph!.children[2]).toEqual(text(' and lib/src/a.ts.'));
});

test('the answers go by the text of their question, and one with none is not said', () => {
  const question = (text: string) => ({ question: text, header: '', options: [], multiSelect: true });
  const form = new FormData();
  for (const said of ['a', 'b', ' ']) form.append('0', said);
  expect(answersOf([question('Which?'), question('Why?')], form)).toEqual({ 'Which?': 'a, b' });
});
