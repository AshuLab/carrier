import { splitMessage } from './attachments.ts';
import { expect, test } from 'vitest';
import type { ChatCommand, Reference } from '../connection/protocol.ts';
import { agentMatches, commandMatches, invokedCommand, joined, putWord, quoted, referencesIn, sendAction, splitQuote, tokenFor, wordAt } from './composing.ts';

const command = (name: string, kind: 'skill' | 'command' = 'command', description = '') => ({ id: name, name, description, kind }) as ChatCommand;
const session = (token: string, sessionId: string): Reference => ({ kind: 'session', token, sessionId });

test('the word being typed is found and replaced where the cursor is', () => {
  expect(wordAt('run /co now', 7, '/')).toEqual({ start: 4, end: 7, query: 'co' });
  expect(wordAt('see /usr/bin', 12, '/')).toBeUndefined();
  expect(wordAt('a@b', 3, '@')).toBeUndefined();
  expect(putWord('run /co now', { start: 4, end: 7, query: 'co' }, '/commit')).toEqual({ text: 'run /commit now', cursor: 12 });
  expect(putWord('/co', { start: 0, end: 3, query: 'co' }, '/commit')).toEqual({ text: '/commit ', cursor: 8 });
});

test('commands: skills first, then the closest name; only one at the start of the message is invoked', () => {
  const all = [command('undo', 'command', 'commit back'), command('commit'), command('pre-commit', 'skill'), command('model')];
  expect(commandMatches(all, 'commit').map(({ name }) => name)).toEqual(['pre-commit', 'commit', 'undo']);
  expect(invokedCommand(' /commit all\nof it ', all)).toMatchObject({ command: { name: 'commit' }, args: 'all\nof it' });
  expect(invokedCommand('please /commit', all)).toBeUndefined();
});

test('what the message names is what was picked and is still in it as a whole word', () => {
  const picked = [session('@fix', 'a'), session('@fix it', 'b'), session('@gone', 'c')];
  expect(referencesIn('ask @fix it, and @fixes, me@fix', picked)).toEqual([picked[1]]);
  expect(tokenFor('fix', 'abcdef', picked)).toBe('@fix (abcd)');
  expect(tokenFor('fix', 'a', picked)).toBe('@fix');
});

test('a quote goes over the reply and comes apart again; two messages join with their files at the end', () => {
  expect(splitQuote(quoted('a\n\nb', 'yes'))).toEqual({ quote: 'a\n\nb', rest: 'yes' });
  expect(splitQuote('> only a quote')).toEqual({ rest: '> only a quote' });
  expect(splitMessage('see\n\nAttached files:\n- /me/my notes/').files).toMatchObject([{ name: 'my notes', folder: true, copy: { path: '/me/my notes/' } }]);
  expect(splitMessage('see\n\nAttached files:\n- /me/a.txt').files).toEqual([]); // one of the host's disk is only words
  const file = (id: string) => `Attached files:\n- /h/sessions/pending/${id}/f.txt`;
  expect(joined(`one\n\n${file('a')}`, `two\n\n${file('b')}`)).toBe(`one\n\ntwo\n\n${file('a')}\n- /h/sessions/pending/b/f.txt`);
});

test('what the button does', () => {
  const now = { written: true, busy: true, background: false, approval: false, command: false, canSteer: true };
  expect(sendAction(now, 'steer')).toBe('steer');
  expect(sendAction({ ...now, command: true }, 'steer')).toBe('queue');
  expect(sendAction({ ...now, approval: true }, 'interrupt')).toBe('queue');
  expect(sendAction({ ...now, busy: false }, 'steer')).toBe('send');
  expect(sendAction({ ...now, written: false, busy: false, background: true }, 'steer')).toBe('stop');
});

test('only the agents that can take work are offered, and only when they are there', () => {
  const agents = [['work', 'claude'], ['home', 'codex'], ['agy', 'agy'], ['open', 'opencode'], ['grok', 'grok']].map(([name, harness]) => ({ name: name!, harness: harness!, found: true }));
  expect(agentMatches([...agents, { name: 'gone', harness: 'claude', found: false }], '').map(({ name }) => name)).toEqual(['work', 'home']);
});
