import { mkdirSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { expect, test } from 'vitest';
import { conversations } from '../src/core/chat/conversations.ts';
import { readSent, sentMessage } from '../src/core/message/sent.ts';
import { explorerRows, fileExplorer } from '../src/core/files/explorer.ts';
import { conversationStore } from '../../src/client/chat/conversation.ts';
import { activityOf } from '../../src/client/sessions/activity.ts';
import { sessionsStore } from '../../src/client/sessions/sessions.ts';
import { conversation, eventually } from './carrier.fixture.ts';

test('a message, its answer as it is written, an approval, a stop and a cut connection, as the person sees them', async () => {
  const { host, sessionId, agent, cut } = await conversation();
  const list = sessionsStore(host);
  const chat = conversationStore(host, sessionId);
  list.start();
  chat.start();
  const rowState = () => list.state().sessions.find((session) => session.id === sessionId)?.state;
  let begun = 0;
  const texts = () => chat.state().events.slice(begun).map((event) => `${event.kind}${'text' in event ? `:${event.text}` : ''}`);
  await eventually(() => expect([chat.state().loaded, rowState()]).toEqual([true, 'idle']));
  begun = chat.state().events.length;

  await chat.send('hello');
  expect(agent().sent).toEqual(['begin', 'hello']);
  await eventually(() => expect([activityOf(chat.state().session), rowState()]).toEqual(['working', 'working']));
  agent().emit({ kind: 'delta', text: 'Hi ' });
  await eventually(() => expect(chat.state().streaming).toBe('Hi '));
  agent().emit({ kind: 'delta', text: 'there' });
  await eventually(() => expect(chat.state().streaming).toBe('Hi there'));

  agent().emit({ kind: 'approval', approvalId: 'x', tool: 'Bash', arg: 'ls', choices: [{ id: 'yes', label: 'Allow', allow: true }] });
  await eventually(() => expect([activityOf(chat.state().session), rowState(), chat.state().approvals.map((approval) => approval.approvalId)]).toEqual(['waiting', 'waiting_approval', ['x']]));
  await chat.answer('x', 'yes');
  expect(agent().answers).toEqual([{ approvalId: 'x', choiceId: 'yes' }]);
  await eventually(() => expect(chat.state().approvals).toEqual([]));

  // what happens while the connection is cut is there when it is back, once
  cut();
  await eventually(() => expect(host.state().status).toBe('lost'));
  agent().emit({ kind: 'assistant', text: 'Hi there' });
  await eventually(() => expect(texts()).toEqual(['user:hello', 'approval', 'approval_answered', 'assistant:Hi there']));
  expect(chat.state().streaming).toBe('');

  await expect(chat.send('and now?')).rejects.toMatchObject({ code: expect.stringMatching(/^session\./) }); // a turn is open
  await chat.interrupt();
  expect(agent().interrupts).toBe(1);
  await eventually(() => expect([activityOf(chat.state().session), rowState(), texts().at(-1)]).toEqual(['idle', 'idle', 'turn_end']));
});

test('a long transcript opens at its end and is read backwards to its first event with none missing or repeated', async () => {
  const { host, sessionId, agent } = await conversation();
  const chat = conversationStore(host, sessionId);
  const heavy = 'x'.repeat(4000);
  for (let n = 0; n < 450; n++) agent().emit({ kind: 'assistant', text: `${n} ${heavy}` });
  chat.start();
  await eventually(() => expect(chat.state().loaded).toBe(true));
  while (chat.state().hasOlder) await chat.loadOlder();
  const numbers = chat.state().events.flatMap((event) => (event.kind === 'assistant' ? [Number(event.text.split(' ')[0])] : []));
  expect(numbers).toEqual(Array.from({ length: 450 }, (_, n) => n));
});

test('the message box: a steer, a message that waits for the turn with its session off the screen, a draft another client finds, and the files', async () => {
  const { host, sessionId, agent, work } = await conversation();
  const kept = new Map<string, string>();
  const memory = { getItem: (key: string) => kept.get(key) ?? null, setItem: (key: string, value: string) => void kept.set(key, value), removeItem: (key: string) => void kept.delete(key) };
  const all = conversations(host, memory, () => {});
  const { box, conversation: chat } = all.show(sessionId);
  await eventually(() => expect([chat.state().loaded, activityOf(chat.state().session)]).toEqual([true, 'idle']));

  box.setText('hello');
  await box.submit('steer');
  expect(agent().sent.at(-1)).toBe('hello');
  expect([box.state().sending, activityOf(chat.state().session)]).toEqual([undefined, 'working']);
  box.setText('look here too');
  await box.submit('steer');
  expect(agent().steered).toEqual(['look here too']);
  box.setText('and this');
  await box.submit('queue');
  expect(box.state()).toMatchObject({ text: '', queued: 'and this', problem: undefined });
  all.hide(sessionId);
  agent().emit({ kind: 'turn_end', outcome: 'ok' });
  await eventually(() => expect(agent().sent.at(-1)).toBe('and this'));
  agent().emit({ kind: 'turn_end', outcome: 'ok' });

  const mine = all.show(sessionId);
  await eventually(() => expect(mine.conversation.state().loaded).toBe(true));
  mine.box.setText('half a thought');
  all.hide(sessionId);
  const list = sessionsStore(host);
  list.start();
  await eventually(() => expect(list.state().sessions.find(({ id }) => id === sessionId)?.draft?.text).toBe('half a thought'));
  const other = conversations(host, memory, () => {}).show(sessionId);
  await eventually(() => expect(other.box.state().text).toBe('half a thought'));

  writeFileSync(join(work, 'a.txt'), 'one');
  mkdirSync(join(work, 'src'));
  writeFileSync(join(work, 'src', 'b.txt'), 'in a folder');
  const files = fileExplorer(host, sessionId, memory);
  files.start();
  await files.show('a.txt');
  const paths = () => explorerRows(files.state()).map((row) => row.path);
  await eventually(() => expect([paths(), files.state().file]).toMatchObject([['src', 'a.txt'], { state: 'text', text: 'one' }]));
  writeFileSync(join(work, 'a.txt'), 'two');
  await eventually(() => expect(files.state().file).toMatchObject({ text: 'two' }));
  await files.reveal('src/b.txt', { line: 1 });
  expect([paths(), files.state().file, files.state().isOpen]).toMatchObject([['src', 'src/b.txt', 'a.txt'], { text: 'in a folder' }, true]);
  await files.back();
  expect(files.state()).toMatchObject({ selected: 'a.txt', file: { text: 'two' } });
  await files.forward();
  files.stop();

  const again = fileExplorer(host, sessionId, memory);
  again.start();
  await eventually(() => expect(again.state()).toMatchObject({ isOpen: true, expanded: ['src'], file: { text: 'in a folder' } }));
  again.stop();
});

test('the files and folders of a message: kept with what is not sent, and read again once it is', async () => {
  const { host, sessionId, agent, work } = await conversation();
  const memory = { getItem: () => null, setItem: () => {}, removeItem: () => {} };
  const { box, conversation: chat } = conversations(host, memory, () => {}).show(sessionId);
  await eventually(() => expect(chat.state().loaded).toBe(true));
  const attach = (name: string, bytes: Uint8Array) => box.files.attach([{ name, size: bytes.length, read: async (from, to) => bytes.slice(from, to) }]);
  const picture = Uint8Array.from({ length: 40_000 }, (_, at) => at % 251);

  attach('a picture.png', picture);
  attach('.env', new TextEncoder().encode('KEY=1'));
  box.files.attachFolder(work);
  box.files.attachFolder(`${work}/`); // the same one
  box.setText('look');
  await box.files.settle();
  await box.saveDraft();
  const other = conversations(host, memory, () => {}).show(sessionId).box;
  await eventually(() => expect(other.state().files.map(({ name, folder }) => [name, folder])).toEqual([['a picture.png', undefined], ['.env', undefined], ['work', true]]));
  expect([other.canLeave(), other.state().text]).toEqual([true, 'look']);

  await box.submit('steer');
  expect(agent().sent.at(-1)).toMatch(/^look\n\nAttached files:\n- .*a picture\.png\n- .*\.env\n- .*work\/$/);
  await eventually(() => expect(chat.state().events.findLast((event) => event.kind === 'user')?.text).toMatch(/^look/));
  const said = chat.state().events.findLast((event) => event.kind === 'user')!;
  const { text, files } = sentMessage(said.text);
  expect([text, files.map(({ name, folder, kept }) => [name, folder, kept?.sessionId])]).toEqual(['look', [['a picture.png', false, sessionId], ['.env', false, sessionId], ['work', true, undefined]]]);
  const [image, secret] = files.map(({ kept }) => kept!);
  expect(await readSent(host, image!, 'a picture.png')).toMatchObject({ state: 'image', mime: 'image/png', data: Buffer.from(picture).toString('base64') });
  expect(await readSent(host, secret!, '.env')).toEqual({ state: 'secret', size: 5 });
  expect(await readSent(host, secret!, '.env', true)).toMatchObject({ state: 'text', text: 'KEY=1' });
  await expect(readSent(host, image!, '../../../../sessions.db')).rejects.toMatchObject({ code: 'files.climbs' });
  expect(await readSent(host, { ...image!, attachment: crypto.randomUUID() }, 'a picture.png')).toEqual({ state: 'missing' });
});
