import { spawnSync } from 'node:child_process';
import { chmodSync, existsSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { connect } from 'node:net';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { afterAll, beforeAll, expect, test, vi } from 'vitest';

// Two real sessions services, each a detached process of its own Carrier folder with its own providers.json (ADR 0079): what each says it offers is its own, and a change to one is the other's business never.
const main = join(import.meta.dirname, '..', 'terminal', 'cli', 'main.ts');
const folders: string[] = [];
const closers: (() => void)[] = [];

const carrier = (folder: string, ...args: string[]) => spawnSync(process.execPath, [main, ...args], { encoding: 'utf8', env: { ...process.env, CARRIER_HOME: folder } });
const socketOf = (folder: string) => join(folder, 'sessions', 'state', 'sessions.sock');

/** A raw line client of one host's socket: every line it is sent, in order, notices and replies alike. */
async function lines(folder: string) {
  const socket = connect(socketOf(folder));
  socket.setEncoding('utf8');
  const got: any[] = [];
  let buffer = '';
  socket.on('data', (chunk: string) => {
    buffer += chunk;
    for (let at = buffer.indexOf('\n'); at >= 0; at = buffer.indexOf('\n')) {
      got.push(JSON.parse(buffer.slice(0, at)));
      buffer = buffer.slice(at + 1);
    }
  });
  closers.push(() => void socket.destroy());
  await vi.waitFor(() => expect(got[0]).toMatchObject({ event: 'hello' }), { timeout: 10_000 });
  let next = 1;
  const ask = async (cmd: string, fields: object = {}) => {
    const id = next++;
    socket.write(`${JSON.stringify({ id, cmd, ...fields })}\n`);
    await vi.waitFor(() => expect(got.some((line) => line.id === id)).toBe(true));
    return got.find((line) => line.id === id);
  };
  return { got, ask, hello: got[0] };
}

/** A fake `agy` that counts its runs in `<script>.runs` and lists the models it is given; the host runs it as the account's `command`. */
function fakeAgy(folder: string, name: string, models: string[]) {
  const script = join(folder, name);
  writeFileSync(script, `#!/bin/sh\necho run >> "${script}.runs"\n[ "$1" = models ] || exit 3\nprintf 'Fetching available models...\\n'\n${models.map((id) => `printf '${id}\\tLabel of ${id}\\n'`).join('\n')}\n`);
  chmodSync(script, 0o755);
  return { script, runs: () => (existsSync(`${script}.runs`) ? readFileSync(`${script}.runs`, 'utf8').trim().split('\n').length : 0) };
}

const providers = (folder: string, accounts: object) => writeFileSync(join(folder, 'providers.json'), JSON.stringify({ providers: accounts }));
let studio: string;
let laptop: string;

beforeAll(() => {
  // short folders: a socket path holds 103 bytes on macOS
  studio = mkdtempSync(join(tmpdir(), 'o1-'));
  laptop = mkdtempSync(join(tmpdir(), 'o2-'));
  folders.push(studio, laptop);
  providers(studio, { claude: { harness: 'claude', label: 'Studio', icon: 'briefcase', color: 'purple' } });
  providers(laptop, { claude: { harness: 'claude', label: 'Lap', icon: 'house', color: 'green' }, codex: { harness: 'codex' } });
  for (const folder of folders) expect(carrier(folder, 'chat', '--list').status).toBe(0);
});

afterAll(() => {
  closers.forEach((close) => close());
  // only the hosts this file started: each is stopped through its own folder
  for (const folder of folders) {
    carrier(folder, 'chat', '--stop');
    rmSync(folder, { recursive: true, force: true });
  }
});

test('each real host says its own accounts for the same agent name, and changing one host providers.json moves only its revision and notices only its subscribers', async () => {
  const a = await lines(studio);
  const b = await lines(laptop);
  const first = { a: (await a.ask('offers')).data, b: (await b.ask('offers')).data };
  // the agent `claude` runs on an account named `claude` on both hosts, and each host's account looks as its own file says
  expect(first.a.accounts).toEqual([{ name: 'claude', harness: 'claude', found: expect.any(Boolean), label: 'Studio', icon: 'briefcase', color: 'purple' }]);
  expect(first.b.accounts).toEqual([
    { name: 'claude', harness: 'claude', found: expect.any(Boolean), label: 'Lap', icon: 'house', color: 'green' },
    { name: 'codex', harness: 'codex', found: expect.any(Boolean) },
  ]);
  // each host says it has scratch sessions (ADR 0105)
  expect([first.a.scratch, first.b.scratch]).toEqual([true, true]);
  expect(first.a.rev).toMatch(/^[0-9a-f]{16}$/);
  expect(first.a.rev).not.toBe(first.b.rev);
  expect(first.a.agents.find((agent: any) => agent.name === 'claude')).toMatchObject({ account: 'claude' });
  for (const client of [a, b]) await client.ask('subscribe', { offers: true });

  // an edit through host one changes its revision and says so to its own subscriber alone
  await a.ask('editAccount', { name: 'claude', changes: { label: 'Mac Studio' } });
  await vi.waitFor(() => expect(a.got.filter((line) => line.topic === 'offers')).toHaveLength(1));
  const second = { a: (await a.ask('offers')).data, b: (await b.ask('offers')).data };
  expect(a.got.find((line) => line.topic === 'offers')).toEqual({ event: 'changed', topic: 'offers', rev: second.a.rev });
  expect(second.a.rev).not.toBe(first.a.rev);
  expect(second.a.accounts[0].label).toBe('Mac Studio');
  expect(second.b).toEqual(first.b);
  expect(b.got.filter((line) => line.topic === 'offers')).toHaveLength(0);

  // a hand edit of host two's file, with no notice, is found the next time it is asked: its revision moves and host one's does not
  providers(laptop, { claude: { harness: 'claude', label: 'Lap2', icon: 'house', color: 'green' }, codex: { harness: 'codex' } });
  const third = { a: (await a.ask('offers')).data, b: (await b.ask('offers')).data };
  expect(third.b.rev).not.toBe(second.b.rev);
  expect(third.b.accounts[0].label).toBe('Lap2');
  expect(third.a).toEqual(second.a);

  // a client that predates `offers` still reads the agents of each host with `agents`
  expect((await a.ask('agents')).data).toEqual(second.a.agents);
}, 60_000);

test('each real host lists the models of its own agy CLI, keeps them for its revision, and an edit of one host account changes only that host', async () => {
  const studioAgy = fakeAgy(studio, 'agy-studio', ['studio-low', 'studio-high']);
  const laptopAgy = fakeAgy(laptop, 'agy-laptop', ['laptop-medium']);
  providers(studio, { claude: { harness: 'claude' }, agy: { harness: 'agy', command: studioAgy.script } });
  providers(laptop, { claude: { harness: 'claude' }, agy: { harness: 'agy', command: laptopAgy.script } });
  const a = await lines(studio);
  const b = await lines(laptop);
  // the accounts say the binary of the agy account is found, which is what a client warms the models on
  expect((await a.ask('offers')).data.accounts.find((account: any) => account.harness === 'agy')).toMatchObject({ name: 'agy', found: true });

  const first = { a: (await a.ask('harnessModels', { harness: 'agy' })).data, b: (await b.ask('harnessModels', { harness: 'agy' })).data };
  expect(first.a.models.map((model: any) => model.id)).toEqual(['studio-low', 'studio-high']);
  expect(first.b.models).toEqual([{ id: 'laptop-medium', label: 'Label of laptop-medium' }]);
  await a.ask('harnessModels', { harness: 'agy' });
  expect([studioAgy.runs(), laptopAgy.runs()]).toEqual([1, 1]); // asking twice is one run on each host

  // an edit through host one moves its revision: its CLI is asked again, the other host is not touched and its answer is the same
  await a.ask('editAccount', { name: 'agy', changes: { label: 'Mine' } });
  expect((await a.ask('harnessModels', { harness: 'agy' })).data).toEqual(first.a);
  expect([studioAgy.runs(), laptopAgy.runs()]).toEqual([2, 1]);
  expect((await b.ask('harnessModels', { harness: 'agy' })).data).toEqual(first.b);
  expect(laptopAgy.runs()).toBe(1);

  // pointing host one's account at another binary lists that one's models, never the ones kept
  const other = fakeAgy(studio, 'agy-other', ['other-max']);
  await a.ask('editAccount', { name: 'agy', changes: { command: other.script } });
  expect((await a.ask('harnessModels', { harness: 'agy' })).data.models).toEqual([{ id: 'other-max', label: 'Label of other-max' }]);

  // a host with no agy account whose binary is found refuses with a code and runs nothing
  providers(laptop, { claude: { harness: 'claude' }, agy: { harness: 'agy', command: join(laptop, 'gone') } });
  expect(await b.ask('harnessModels', { harness: 'agy' })).toMatchObject({ ok: false, code: 'models.noAccount' });
  expect(laptopAgy.runs()).toBe(1);
}, 60_000);
