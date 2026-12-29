import { afterEach, beforeEach, expect, test, vi } from 'vitest';
import { conversations } from './conversations.ts';
import { fakeService, settled } from '../../../../src/client/base/fake.ts';
import { hostConnection } from '../../../../src/client/host/host.ts';

beforeEach(() => void vi.useFakeTimers());
afterEach(() => void vi.useRealTimers());

const idle = { state: 'idle', turn: false, live: true, archived: false, preparation: null, agent: 'claude', background: [], draft: null };
const working = { ...idle, state: 'working', turn: true };
const listed = { options: [{ id: 'model', label: 'Model', current: 'a', values: [{ id: 'a', label: 'a' }, { id: 'b', label: 'b' }] }], commands: [{ id: 'c1', name: 'commit', description: '', kind: 'command' }] };

async function open(session: object, lists: object = listed) {
  const { open, opened } = fakeService();
  const host = hostConnection(open);
  const kept = new Map<string, string>();
  const memory = { getItem: (key: string) => kept.get(key) ?? null, setItem: (key: string, value: string) => void kept.set(key, value), removeItem: (key: string) => void kept.delete(key) };
  const all = conversations(host, memory, () => {});
  host.start();
  const service = opened[0]!;
  service.hello();
  const { box, conversation } = all.show('s');
  const read = async (now: object, events: object[] = []) =>
    service.reply(service.take('events'), { events, cursor: 99, more: false, dbId: 'db', summaryRev: JSON.stringify(now), listsRev: 'l', streaming: { id: 0, from: 0, text: '' }, progress: null, approvals: [], session: now, ...lists });
  /** The host says that the session changed, and answers what it is now. */
  const becomes = async (now: object, events: object[] = []) => {
    service.say({ event: 'changed', topic: 'session', sessionId: 's', cursor: 0 });
    await read(now, events);
    if (events.length > 0) await read(now);
  };
  await read(session);
  const submit = async (...args: Parameters<typeof box.submit>) => {
    void box.submit(...args);
    await settled();
  };
  return { all, box, conversation, service, read, becomes, submit, asked: (cmd: string) => service.sent.some((request) => request.cmd === cmd) };
}

test('a message leaves the box at once, shows as on its way, and comes back when it is refused', async () => {
  const { box, service, submit, read } = await open(idle);
  box.setText('hello');
  await submit('steer');
  expect(box.state()).toMatchObject({ text: '', sending: 'hello' });
  await service.refuse(service.take('send'), 'session.answering');
  expect(box.state()).toMatchObject({ text: 'hello', sending: undefined, problem: { code: 'session.answering' } });
  await submit('steer');
  await service.reply(service.take('send'), {});
  expect(box.state().sending).toBe('hello'); // until the conversation has it
  await read(working);
  expect(box.state()).toMatchObject({ text: '', sending: undefined, problem: undefined });
});

test('a session that went to sleep is woken, and the message sent again', async () => {
  const { box, service, submit } = await open(idle);
  box.setText('hi');
  await submit('steer');
  await service.refuse(service.take('send'), 'session.closed');
  await service.reply(service.take('resume'), {});
  expect(service.take('send')).toMatchObject({ text: 'hi' });
});

test('what is chosen with no lists goes after the wake and before the message', async () => {
  const { box, service, submit } = await open({ ...idle, live: false }, { options: [], commands: [] });
  await service.reply(service.take('agentOptions'), listed);
  await box.chooseOption('model', 'b');
  expect(box.options()).toMatchObject([{ current: 'b' }]);
  box.setText('/commit all');
  await submit('steer');
  await service.reply(service.take('resume'), {});
  const set = service.take('setOption');
  expect(set).toMatchObject({ option: 'model', value: 'b' });
  await service.reply(set, listed);
  expect(service.take('send')).toMatchObject({ text: 'all', command: 'c1' });
});

test('while the agent works a message steers; one that cannot waits, joins the next and goes when the turn ends', async () => {
  const { all, box, service, submit, becomes, asked } = await open(working);
  box.setText('one');
  expect(box.action('steer')).toBe('steer');
  await submit('steer');
  const steer = service.take('send');
  expect(steer).toMatchObject({ steer: true });
  await service.refuse(steer, 'session.notSteerable');
  expect(box.state()).toMatchObject({ queued: 'one', problem: undefined });
  box.setText('two');
  await submit('queue');
  expect(box.state()).toMatchObject({ queued: 'one\n\ntwo', text: '' });
  box.setText('/commit');
  await submit('queue');
  expect(box.state()).toMatchObject({ queued: 'one\n\ntwo', text: '/commit' });
  expect(box.state().problem).toBeDefined();
  box.setText('');

  all.hide('s'); // the message still goes, and then the session is let go
  expect(asked('send')).toBe(false);
  await becomes(idle);
  expect(service.take('send')).toMatchObject({ text: 'one\n\ntwo' });
});

test('the host keeps what is not sent, the message that waits too, and gives it back', async () => {
  const { box, service, submit } = await open(working);
  box.setText('waits');
  await submit('queue');
  box.setText('typing');
  await vi.advanceTimersByTimeAsync(500);
  expect(service.take('setDraft')).toMatchObject({ draft: { text: 'waits\n\ntyping' } });
  const other = await open({ ...idle, draft: { text: 'waits\n\ntyping', files: [], references: [{ kind: 'agent', agent: 'codex', label: '@codex' }], updatedAt: 1 } });
  expect(other.box.state()).toMatchObject({ text: 'waits\n\ntyping', references: [{ kind: 'agent', agent: 'codex', token: '@codex' }] });
  await vi.advanceTimersByTimeAsync(500);
  expect(other.asked('setDraft')).toBe(false); // it is what the host has
});

test('what comes back to the box has what it quotes over the text again, unless something is quoted already', async () => {
  const { box, submit } = await open(working);
  box.setQuote('the plan');
  box.setText('why?');
  await submit('queue');
  expect(box.state()).toMatchObject({ queued: '> the plan\n\nwhy?', quote: undefined, text: '' });
  box.editQueued();
  expect(box.state()).toMatchObject({ queued: undefined, quote: 'the plan', text: 'why?' });
  await submit('queue');
  box.setQuote('another');
  box.editQueued();
  expect(box.state()).toMatchObject({ quote: 'another', text: '> the plan\n\nwhy?' });
  const other = await open({ ...idle, draft: { text: '> the plan\n\nwhy?', files: [], references: [], updatedAt: 1 } });
  expect(other.box.state()).toMatchObject({ quote: 'the plan', text: 'why?' });
});

test('another agent gets the session with the next message; escape gives back a message the agent did nothing with', async () => {
  const { box, service, submit, read } = await open(idle);
  box.chooseAgent('codex');
  await service.reply(service.take('agentOptions'), listed);
  box.setText('go on');
  await submit('steer');
  const change = service.take('switchAgent');
  expect(change).toMatchObject({ agent: 'codex' });
  await service.reply(change, {});
  await service.reply(service.take('send'), {});
  await read({ ...working, agent: 'codex' }, [{ id: 1, at: 1, kind: 'user', text: 'go on' }]);
  await read({ ...working, agent: 'codex' });
  expect(box.state()).toMatchObject({ agent: undefined, text: '', sending: undefined });

  void box.escape();
  await settled();
  const stop = service.take('interrupt');
  expect(stop).toMatchObject({ keepBackground: true });
  await service.reply(stop, {});
  await read(idle, [{ id: 2, at: 2, kind: 'turn_end', outcome: 'interrupted' }]);
  await read(idle);
  expect(box.state().text).toBe('go on');
});

test('a message refused after its conversation left the screen is there when it comes back', async () => {
  const { all, box, service, submit, becomes } = await open(working);
  box.setText('waits');
  await submit('queue');
  all.hide('s');
  await settled();
  await becomes(idle);
  await service.refuse(service.take('send'), 'session.answering');
  const again = all.show('s').box;
  expect(again.state()).toMatchObject({ text: 'waits', problem: { code: 'session.answering' } });
});

test('what is written with no connection stays until it can be saved', async () => {
  const { all, box, service } = await open(idle);
  service.end('lost');
  box.setText('typed');
  all.hide('s');
  await settled();
  expect(all.show('s').box.state().text).toBe('typed');
});

test('while the agent is woken the message is still in what the page saves as it goes', async () => {
  const { all, box, service, submit } = await open(idle);
  box.chooseAgent('codex');
  await service.reply(service.take('agentOptions'), listed);
  box.setText('go');
  await submit('steer');
  box.setText('more');
  void all.saveDrafts();
  expect(service.take('setDraft')).toMatchObject({ draft: { text: 'go\n\nmore' } });
});

test('Esc takes the waiting message back before it stops the turn, and a provider run takes no message', async () => {
  const { box, submit, asked } = await open(working);
  box.setText('waits');
  await submit('queue');
  await box.escape();
  expect(box.state()).toMatchObject({ text: 'waits', queued: undefined });
  expect(asked('interrupt')).toBe(false);
  const run = await open({ ...idle, parentSessionId: 'p' });
  run.box.setText('hi');
  await run.submit('steer');
  expect([run.box.takesMessages(), run.asked('send'), run.box.state().text]).toEqual([false, false, 'hi']);
});
