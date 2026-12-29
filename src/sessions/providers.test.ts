import { mkdtempSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { afterEach, beforeEach, expect, test, vi } from 'vitest';
import type { Machine } from '../doctor/detect.ts';
import { FakeClock } from '../orchestration/fake.ts';
import { fileURLToPath } from 'node:url';
import { readFileSync } from 'node:fs';
import { createProviders } from './providers.ts';
import { chatHarnessNames } from '../harnesses/names.ts';

let home: string;
beforeEach(() => {
  home = mkdtempSync(join(tmpdir(), 'pv-'));
  vi.stubEnv('CARRIER_HOME', home);
});
afterEach(() => {
  rmSync(home, { recursive: true, force: true });
  vi.unstubAllEnvs();
});
const writeFile = (contents: string) => writeFileSync(join(home, 'providers.json'), contents);
const writeProviders = (providers: object) => writeFile(JSON.stringify({ providers }));

/** A Mac with only claude and codex on the PATH, and Ollama serving one model. */
const machine = (over: Partial<Machine> = {}): Machine => ({
  resolveBinary: (name) => {
    if (name !== 'claude' && name !== 'codex') throw new Error('not on the PATH');
    return `/opt/bin/${name}`;
  },
  version: async (command) => `${command} 1.0`,
  login: async () => 'in',
  localModels: async (local) => (local === 'ollama' ? ['qwen3:8b'] : Promise.reject(new Error('down'))),
  ...over,
});
const providers = (over?: Partial<Machine>, clock = new FakeClock(), binaryFound = (command: string) => command !== '/opt/gone') => createProviders({ clock, machine: machine(over), binaryFound });

test('each account has its state, found by its own binary and judged by its own login folder', async () => {
  writeProviders({ claude: { harness: 'claude' }, 'claude-work': { harness: 'claude', configDir: '/logins/work', displayName: 'Work' }, mine: { harness: 'codex', command: '/opt/mine/codex' }, gone: { harness: 'codex', command: '/opt/gone' } });
  const asked: unknown[] = [];
  const reply = await providers({ login: async (harness, configDir) => (asked.push([harness, configDir]), configDir === '/logins/work' ? 'out' : 'in') })();
  expect(reply.accounts).toEqual([
    { name: 'claude', harness: 'claude', uses: ['Chat agent claude'], found: true, path: '/opt/bin/claude', version: '/opt/bin/claude 1.0', state: 'ready' },
    { name: 'claude-work', harness: 'claude', displayName: 'Work', configDir: '/logins/work', uses: [], found: true, path: '/opt/bin/claude', version: '/opt/bin/claude 1.0', state: 'signedOut' },
    { name: 'mine', harness: 'codex', command: '/opt/mine/codex', uses: [], found: true, path: '/opt/mine/codex', version: '/opt/mine/codex 1.0', state: 'ready' },
    { name: 'gone', harness: 'codex', command: '/opt/gone', uses: [], found: false, state: 'missing' },
  ]);
  expect(asked).toContainEqual(['claude', '/logins/work']);
  expect(asked).toContainEqual(['claude', undefined]);
});

test('an account carries its label, icon and color when set and none of them when not', async () => {
  writeProviders({ claude: { harness: 'claude' }, 'claude-work': { harness: 'claude', label: 'Work', icon: 'briefcase', color: 'blue' } });
  const reply = await providers()();
  expect(reply.accounts[0]).not.toHaveProperty('label');
  expect(reply.accounts[0]).not.toHaveProperty('icon');
  expect(reply.accounts[0]).not.toHaveProperty('color');
  expect(reply.accounts[1]).toMatchObject({ name: 'claude-work', label: 'Work', icon: 'briefcase', color: 'blue' });
});

test('a harness found with no account is unadded, and the servers say what answers', async () => {
  writeProviders({ claude: { harness: 'claude' } });
  const reply = await providers()();
  expect(reply.unadded).toEqual([{ harness: 'codex', path: '/opt/bin/codex', version: '/opt/bin/codex 1.0' }]); // agy is not found, claude has an account
  expect(reply.servers).toEqual([{ kind: 'lmstudio', running: false, models: [] }, { kind: 'ollama', running: true, models: ['qwen3:8b'] }]);
  expect(reply.problem).toBeUndefined();
});

test('a harness only a chat runs is offered when it is found, also with no providers.json', async () => {
  const reply = await providers({ resolveBinary: (name) => `/opt/bin/${name}` })();
  expect(reply.unadded.map(({ harness }) => harness)).toEqual(chatHarnessNames.filter((harness) => harness !== 'acp')); // `acp` has no binary to find
});

test('without a providers.json the accounts are the default ones', async () => {
  const reply = await providers()();
  expect(reply.accounts.map(({ name }) => name)).toEqual(['claude', 'codex', 'agy']);
  expect(reply.accounts.find((account) => account.name === 'agy')).toMatchObject({ found: false, state: 'missing' });
  expect(reply.unadded).toEqual([]);
});

test('a version that cannot be read is absent, not empty', async () => {
  writeProviders({ claude: { harness: 'claude' }, mine: { harness: 'codex', command: '/opt/mine/codex' } });
  for (const version of [async () => undefined, async () => '  ', async () => Promise.reject(new Error('no'))]) {
    const reply = await providers({ version })();
    for (const account of reply.accounts) expect(account).not.toHaveProperty('version');
    expect(reply.accounts.map((account) => account.state)).toEqual(['ready', 'ready']);
  }
});

test('a login that does not answer in five seconds is unknown, and so is one that cannot tell', async () => {
  writeProviders({ claude: { harness: 'claude' }, codex: { harness: 'codex' } });
  const clock = new FakeClock();
  const answer = providers({ login: (harness) => (harness === 'claude' ? new Promise(() => {}) : Promise.reject(new Error('cannot tell'))) }, clock)();
  await new Promise((resolve) => setImmediate(resolve)); // the probes have started and their limits are set
  await clock.advance(5_000);
  expect((await answer).accounts.map(({ name, state }) => [name, state])).toEqual([['claude', 'unknown'], ['codex', 'unknown']]);
});

test('a providers.json that does not match answers the problem with the key and no accounts', async () => {
  writeFile(JSON.stringify({ providers: { claude: { harness: 'claude', autoCompact: '300000' } } }));
  const reply = await providers()();
  expect(reply).toMatchObject({ accounts: [], unadded: [], servers: [], problem: { path: 'providers.claude.autoCompact' } });
  expect(reply.problem?.message).toBeTruthy();
  expect(reply.problem).toMatchObject({ code: 'providers.keyInvalid', params: { path: 'providers.claude.autoCompact' } });
  writeFile('{ not json');
  expect((await providers()()).problem).toMatchObject({ path: '(file)', code: 'providers.keyInvalid', params: { path: '(file)' } });
});

test('the text generator the file names is in the reply with its name, kind and model, and absent when it names none', async () => {
  writeFile(JSON.stringify({ textGenerators: { local: { kind: 'ollama', model: 'qwen3:8b' }, studio: { kind: 'lmstudio', model: 'gemma' } }, textGenerator: 'local' }));
  expect((await providers()()).textGenerator).toEqual({ name: 'local', kind: 'ollama', model: 'qwen3:8b' });
  writeFile(JSON.stringify({ textGenerators: { local: { kind: 'ollama', model: 'qwen3:8b' } } }));
  expect(await providers()()).not.toHaveProperty('textGenerator');
  writeProviders({ claude: { harness: 'claude' } });
  expect(await providers()()).not.toHaveProperty('textGenerator');
});

test('a file whose textGenerator is not declared answers the problem with no generator', async () => {
  writeFile(JSON.stringify({ textGenerators: {}, textGenerator: 'local' }));
  const reply = await providers()();
  expect(reply).toMatchObject({ accounts: [], problem: { path: 'textGenerator' } });
  expect(reply).not.toHaveProperty('textGenerator');
});

// What the Providers editor shows of an account (the fields of providers.json it edits, and who uses it), which the app used to read from the file. The reply is the golden chat-providers-fields.json (UPDATE_FIXTURES=1 rewrites it).
test('an account carries the editor\'s fields as the file has them and who uses it, and the reply equals chat-providers-fields.json', async () => {
  writeFile(
    JSON.stringify({
      providers: {
        claude: { harness: 'claude', autoCompact: 300000, launchArgs: ['--chrome'], idleCompaction: false, model: 'opus' },
        'claude-work': { harness: 'claude', configDir: '/logins/work', displayName: 'Work', label: 'Work', icon: 'briefcase', color: 'blue', autoCompact: 'auto' },
        codex: { harness: 'codex', provider: 'ollama', model: 'qwen3:8b' },
      },
      textGenerators: { ollama: { kind: 'ollama', model: 'qwen3:8b' } },
      textGenerator: 'ollama',
    }),
  );
  writeFileSync(join(home, 'engine.json'), JSON.stringify({ agents: { author: { provider: 'claude' }, reviewer: { provider: 'codex' }, extraReviewers: { ux: { provider: 'claude-work', failover: [{ provider: 'codex' }] } } }, repos: [{ name: 'acme/web', agents: { author: { provider: 'claude-work' } } }], failover: { roles: { author: [{ provider: 'codex' }] } } }));
  writeFileSync(join(home, 'sessions.json'), JSON.stringify({ agents: { work: { account: 'claude-work' } } }));
  const reply = await providers()();
  expect(reply.fileExists).toBe(true);
  expect(reply.accounts.map(({ name, uses }) => [name, uses])).toEqual([
    ['claude', ['Author']],
    ['claude-work', ['Extra reviewer ux', 'Author in acme/web', 'Chat agent work']],
    ['codex', ['Reviewer', 'Failover of extra reviewer ux', 'Failover of Author']],
  ]);
  expect(reply.accounts[0]).toMatchObject({ autoCompact: 300000, launchArgs: ['--chrome'], idleCompaction: false, model: 'opus' });
  expect(reply.accounts[1]).toMatchObject({ autoCompact: 'auto', label: 'Work', icon: 'briefcase', color: 'blue', configDir: '/logins/work' });
  expect(reply.accounts[2]).toMatchObject({ provider: 'ollama', model: 'qwen3:8b' });
  const request = { cmd: 'providers' };
  const json = `${JSON.stringify({ request, reply: { ok: true, data: reply } }, null, 2)}\n`;
  const file = fileURLToPath(new URL('../../apple/Tests/Fixtures/chat-providers-fields.json', import.meta.url));
  if (process.env.UPDATE_FIXTURES === '1') writeFileSync(file, json);
  expect(json).toBe(readFileSync(file, 'utf8'));
});

test('fileExists says whether providers.json is there, the uses are left out when engine.json cannot be read, and nothing but the schema\'s keys leaves', async () => {
  expect((await providers()()).fileExists).toBe(false);
  writeProviders({ claude: { harness: 'claude' } });
  writeFileSync(join(home, 'engine.json'), '{ nope');
  const reply = await providers()();
  expect(reply.fileExists).toBe(true);
  expect(reply.accounts[0]).not.toHaveProperty('uses');
  // a key the schema does not know is refused (the file is strict), so the reply is the problem and no account
  writeProviders({ claude: { harness: 'claude', env: { TOKEN: 'secret' } } });
  expect(JSON.stringify(await providers()())).not.toContain('secret');
});
