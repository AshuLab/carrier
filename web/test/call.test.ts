import { expect, test } from 'vitest';
import type { FakeConversation } from '../../src/sessions/fake.ts';
import { callStore, downloadWords } from '../../src/client/call/call.ts';
import { SILENCE } from '../../src/client/audio/bands.ts';
import type { CallEngine, Heard, MissingModel } from '../../src/client/call/engine.ts';
import { callLog } from '../../src/client/call/log.ts';
import { conversationStore } from '../../src/client/chat/conversation.ts';
import { preferencesStore } from '../../src/client/preferences/preferences.ts';
import { sessionsStore } from '../../src/client/sessions/sessions.ts';
import { conversation, ends, eventually } from './carrier.fixture.ts';

/** Ears and a voice with no sound: what is said is a list, and a sentence lasts until the test ends it. */
function silentEngine({ missing = [] as MissingModel[] } = {}) {
  let ears!: Heard;
  let soundsSince: number | undefined;
  const said: string[] = [];
  const done: string[] = [];
  const engine: CallEngine = {
    missing: async () => missing,
    ready: async () => void done.push('ready'),
    open: async (_how, heard) => {
      ears = heard;
      return {
        mute: () => {},
        say: async (text, began) => {
          said.push(text);
          soundsSince = Date.now() - 1000;
          began();
          return Date.now() + 60_000;
        },
        hush: () => (soundsSince = undefined),
        duck: () => {},
        soundingSince: () => soundsSince,
        voice: () => SILENCE,
        close: () => void done.push('closed'),
      };
    },
  };
  return { engine, said, done, ears: () => ears, silence: () => (soundsSince = undefined) };
}

const one = (id: string, value: string) => ({ id, label: id, values: [{ id: value, label: value }], current: value });
async function calling() {
  const all = await conversation(); // the session the person has, which is idle
  const sessions = sessionsStore(all.host);
  sessions.start();
  await eventually(() => expect(sessions.state().sessions).toHaveLength(1));
  const other = all.agent();
  let operator!: FakeConversation;
  all.claude.setup = (agent) => {
    agent.options = [{ ...one('permissionMode', 'auto'), values: ['default', 'auto'].map((id) => ({ id, label: id })) }, one('model', 'a-haiku')];
    operator = agent;
  };
  const voice = silentEngine();
  const calls = callStore({ host: { connection: all.host, sessions, catalog: all.catalog }, preferences: preferencesStore({ getItem: () => null, setItem: () => {} }), locale: 'es-AR', engine: voice.engine, isShown: () => false });
  ends.push(calls.hangUp);
  await calls.start(() => true);
  await eventually(() => expect(operator?.sent).toHaveLength(1));
  const answers = (text: string) => operator.emit({ kind: 'assistant', text }, { kind: 'turn_end', outcome: 'ok' });
  answers('Hola, te escucho.');
  await eventually(() => expect(voice.said).toEqual(['Hola, te escucho.']));
  await eventually(() => expect(calls.state()).toMatchObject({ phase: 'speaking', caption: { text: 'Hola, te escucho.' } }));
  return { ...all, sessions, other, operator, voice, calls, answers };
}

test('a call: its session is in no list, what is said goes to its agent, and talking over it tells what was not heard', async () => {
  const { sessions, sessionId, operator, voice, calls, answers } = await calling();
  expect(operator.sent[0]).toContain(`(id ${sessionId})`);
  expect(operator.sent[0]).toContain('speak: Spanish');
  expect(operator.sent[0]).toMatch(/<\/carrier-context>$/); // no words of the person, who said nothing yet
  expect([sessions.state().sessions.map(({ id }) => id), sessions.state().calls.map(({ id }) => id)]).toEqual([[sessionId], [calls.sessionId()]]);

  voice.ears().began();
  voice.ears().said('Ajá.'); // it only follows
  expect(operator.sent).toHaveLength(1);
  voice.ears().began();
  voice.ears().talking('Esperá');
  voice.ears().said('Esperá, contame de la otra');
  await eventually(() => expect(operator.sent).toHaveLength(2));
  expect(operator.sent[1]).toBe('<carrier-context kind="interrupted">\nnot_heard_from: "Hola, te escucho."\nThe person talked over you: they did not hear that sentence nor what came after it.\n</carrier-context>\n\nEsperá, contame de la otra');

  operator.emit({ kind: 'delta', text: 'Va bien. Está por' });
  await eventually(() => expect(voice.said.at(-1)).toBe('Va bien.'));
  answers('Va bien. Está por terminar.');
  await eventually(() => expect(voice.said.at(-1)).toBe('Está por terminar.'));
  voice.ears().said('Pará');
  await eventually(() => expect(voice.said.at(-1)).toBe('Listo, paré.'));

  expect(callLog(sessions.state())).toMatchObject([{ seconds: undefined, said: undefined }]);
  calls.hangUp();
  await eventually(() => expect(callLog(sessions.state())).toMatchObject([{ seconds: 0, said: 'Esperá, contame de la otra', answered: 'Va bien. Está por terminar.' }]));
});

test('the news of another session are given to its agent once nobody talks, and a hang up stops a turn that asks', async () => {
  const { host, sessions, sessionId, other, operator, voice, calls } = await calling();
  const chat = conversationStore(host, sessionId);
  chat.start();
  ends.push(chat.stop);
  await chat.send('fix the login');
  await eventually(() => expect(chat.state().session?.turn).toBe(true));
  await new Promise((resolve) => setTimeout(resolve, 100)); // the list says that it works
  other.emit({ kind: 'assistant', text: 'The login works.' }, { kind: 'turn_end', outcome: 'ok' });
  await eventually(() => expect(chat.state().session?.turn).toBe(false));
  expect(operator.sent).toHaveLength(1); // the voice still sounds
  voice.silence();
  await eventually(() => expect(operator.sent).toHaveLength(2));
  expect(operator.sent[1]).toContain('The login works.');

  operator.emit({ kind: 'approval', approvalId: 'x', tool: 'Bash', arg: 'ls', choices: [{ id: 'yes', label: 'Allow', allow: true }, { id: 'no', label: 'Deny', allow: false }] });
  await eventually(() => expect(calls.state().request?.approvalId).toBe('x'));
  calls.hangUp();
  expect(calls.state().phase).toBe('off');
  expect(voice.done.at(-1)).toBe('closed');
  await eventually(() => expect(operator.interrupts).toBe(1));

  const last = calls.sessionId();
  await calls.start(() => true); // each call has a session of its own, and the one before is archived
  await eventually(() => expect(calls.sessionId()).not.toBe(last));
  await eventually(() => expect(sessions.state().calls.map(({ id, archived }) => [id, archived])).toEqual([[calls.sessionId(), false], [last, true]]));
  expect(sessions.state().archived).toEqual([]);
});

test('a download that is not wanted starts nothing, and an engine that fails says why until the person hangs up', async () => {
  const all = await conversation();
  const sessions = sessionsStore(all.host);
  sessions.start();
  const parts = { host: { connection: all.host, sessions, catalog: all.catalog }, preferences: preferencesStore({ getItem: () => null, setItem: () => {} }), locale: 'en', isShown: () => false };
  const before = all.claude.opened.length;
  const calls = callStore({ ...parts, engine: silentEngine({ missing: [{ name: 'Ears', does: 'hears', bytes: 631_200_000 }, { name: 'Voice', does: 'speaks', bytes: 90_000_000 }] }).engine });
  let asked = '';
  await calls.start((question) => {
    asked = downloadWords(question);
    return false;
  });
  expect(asked).toMatch(/^Download the call models\?\n\nFor calls in \w+, one time only\.\n• Ears · To hear you · 631 MB\n• Voice · To speak to you · 90 MB\n\nYour voice /);
  expect(calls.state().phase).toBe('off');
  expect(all.claude.opened).toHaveLength(before);

  all.claude.refuseWith = 'signed out';
  const refused = callStore({ ...parts, engine: silentEngine().engine });
  await refused.start(() => true);
  await eventually(() => expect(refused.state()).toMatchObject({ phase: 'stopped', problem: { message: 'signed out' } }));
  refused.hangUp();

  const problem = new Error('no microphone');
  const broken = callStore({ ...parts, engine: { ...silentEngine().engine, open: () => Promise.reject(problem) } });
  await broken.start(() => true);
  expect(broken.state()).toMatchObject({ phase: 'stopped', problem });
  broken.hangUp();
  expect(broken.state()).toMatchObject({ phase: 'off', problem: undefined });
});
