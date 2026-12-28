import { expect, test, vi } from 'vitest';
import type { Ask } from '../../../../src/client/connection/service.ts';
import { agentsOf } from './agents.ts';
import { accessesOf, agentShown, choicesStore } from './choices.ts';

const account = (name: string, harness: string, state = 'ready') => ({ name, harness, state, found: state !== 'missing' });
const providers = (accounts: object[], unadded: object[] = []) => ({ accounts, unadded, fileExists: true, servers: [{ kind: 'ollama', running: true, models: ['qwen3:8b'] }, { kind: 'lmstudio', running: true, models: [] }] }) as unknown as Parameters<typeof agentsOf>[0];

function setUp(newSession: object, { chat = [] as object[], fails = false } = {}) {
  const asked: [string, unknown][] = [];
  const written = vi.fn();
  const ask = (async (cmd: string, fields: unknown) => {
    if (cmd === 'getSessionsSettings') return { settings: { newSession: { agent: '', model: '', effort: '', access: {}, workIn: 'baseFolder', ...newSession } } };
    if (cmd === 'offers') return { agents: chat };
    asked.push([cmd, fields]);
    if (fails) throw new Error('no room');
    return {};
  }) as unknown as Ask;
  return { asked, written, choices: choicesStore({ ask, written }) };
}

test('the step says what the person has to do, and each agent is in one place', () => {
  const situation = (from: Parameters<typeof agentsOf>[0]) => agentsOf(from).situation;
  expect([situation(undefined), situation('noAnswer'), situation(providers([account('claude', 'claude', 'signedOut')])), situation(providers([account('claude', 'claude', 'missing')]))]).toEqual(['looking', 'noAnswer', 'signIn', 'install']);
  const agents = agentsOf(providers([account('claude', 'claude', 'unknown'), account('codex', 'codex', 'signedOut')], [{ harness: 'grok', path: '/bin/grok' }]));
  expect([agents.situation, agents.ready.map(({ harness }) => harness), agents.signedOut.map(({ harness }) => harness), agents.servers.map(({ kind }) => kind)]).toEqual(['choose', ['claude', 'grok'], ['codex'], ['ollama']]);
  expect(agents.others.slice(0, 2).map(({ harness }) => harness)).toEqual(['agy', 'opencode']);
});

test('the agent is saved with the ones found, and the rest of what the host has stays', async () => {
  const { asked, written, choices } = setUp({ agent: 'claude', model: 'opus', effort: 'high', workIn: 'newWorktree', access: { other: 'x' } }, { chat: [{ name: 'helper', harness: 'codex', account: 'codex' }] });
  const agents = agentsOf(providers([account('claude', 'claude'), account('codex', 'codex')], [{ harness: 'grok', path: '/bin/grok' }]));
  await choices.load();
  expect(agentShown(choices.state(), agents)).toBe('claude');
  choices.choose({ agent: 'codex' });
  expect(await choices.saveAgent(agents)).toBe(true);
  expect(asked).toEqual([
    ['setAccounts', { accounts: [{ name: 'grok', harness: 'grok' }] }],
    ['editSessionsSettings', { changes: { newSession: { agent: 'helper', workIn: 'newWorktree', access: { other: 'x' } } } }],
  ]);
  expect(written).toHaveBeenCalledOnce();
});

test('another account of the agent that shows is left as it is', async () => {
  const { asked, choices } = setUp({ agent: 'work', model: 'opus' });
  expect(await choices.saveAgent(agentsOf(providers([account('claude', 'claude'), account('work', 'claude')])))).toBe(true);
  expect(asked).toEqual([]);
});

test('no access is marked until the person or the host says one', async () => {
  const { asked, choices } = setUp({ agent: 'claude' });
  await choices.load();
  expect(choices.state().access).toBeUndefined();
  expect(await choices.saveAccess()).toBe(false);
  choices.choose({ access: 'free' });
  expect(await choices.saveAccess()).toBe(true);
  expect(asked).toEqual([['editSessionsSettings', { changes: { newSession: { agent: 'claude', access: { permissionMode: 'free' }, workIn: 'baseFolder' } } }]]);

  const { choices: had } = setUp({ access: { permissionMode: 'auto' } });
  expect(accessesOf(had.state())).not.toContain('auto');
  await had.load();
  expect(had.state().access).toBe('auto');
  expect(accessesOf(had.state())).toContain('auto');
});

test('a save that fails says so once, and then lets the person go on', async () => {
  vi.spyOn(console, 'error').mockImplementation(() => {});
  const { choices } = setUp({}, { fails: true });
  choices.choose({ access: 'plan' });
  expect(await choices.saveAccess()).toBe(false);
  expect(choices.state()).toMatchObject({ problem: { message: 'no room' }, isSaving: false });
  expect(await choices.saveAccess()).toBe(true);
  expect(choices.state().problem).toBeUndefined();
});
