import { spawn } from 'node:child_process';
import { once } from 'node:events';
import { mkdirSync, mkdtempSync, realpathSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { createInterface } from 'node:readline';
import { fileURLToPath } from 'node:url';
import { expect, test, vi } from 'vitest';
import { sessionsSocketIn, sessionsPlacesOf } from '../config/places.ts';
import { connectControl } from '../terminal/cli/control-client.ts';
import { FakeChatRunner, FakeGit, FakeTextGenerator } from './fake.ts';
import { startSessionsHost } from './host.ts';
import { hostConnector } from './remote-host.ts';

/** Two Carrier folders with a project registered in the second, and `other`, which starts the second host's process. */
function folders() {
  const root = realpathSync(mkdtempSync(join(tmpdir(), 'th-')));
  const [here, there, project, work] = [join(root, 'a'), join(root, 'b'), join(root, 'app'), join(root, 'w')];
  for (const folder of [here, there, join(project, '.git'), work]) mkdirSync(folder, { recursive: true });
  writeFileSync(join(there, 'projects.json'), JSON.stringify({ projects: [{ path: project, name: 'App', origin: 'added' }] }));
  writeFileSync(join(there, 'sessions.json'), JSON.stringify({ newSession: { access: { permissionMode: 'acceptEdits' } } }));
  const closers: (() => unknown)[] = [];
  const other = async (port = 0) => {
    const child = spawn(process.execPath, [fileURLToPath(new URL('./other-host.fixture.ts', import.meta.url)), project, String(port)], { env: { ...process.env, CARRIER_HOME: there }, stdio: ['pipe', 'pipe', 'inherit'] });
    const ended = once(child, 'exit');
    const stop = async () => {
      child.stdin.end();
      const late = setTimeout(() => child.kill('SIGKILL'), 10_000);
      await ended;
      clearTimeout(late);
    };
    closers.push(stop);
    const lines = createInterface({ input: child.stdout })[Symbol.asyncIterator]();
    const next = async () => {
      const line = await lines.next();
      if (line.done === true) throw new Error('the other host ended');
      return JSON.parse(line.value) as unknown;
    };
    const reach = (await next()) as { address: string; serverId: string; token: string; port: number };
    const tell = async (command: 'finish' | 'cut' | 'open' | 'clients') => {
      child.stdin.write(`${command}\n`);
      return (await next()) as { clients: number };
    };
    const connected = (clients: number) => vi.waitFor(async () => expect(await tell('clients')).toEqual({ clients }), { timeout: 20_000, interval: 50 });
    return { ...reach, tell, connected, stop };
  };
  const cleanUp = async () => {
    for (const close of closers.reverse()) await close();
    vi.unstubAllEnvs();
    rmSync(root, { recursive: true, force: true });
  };
  return { project, work, here, other, closers, cleanUp };
}

/** What an agent's call of a sessions tool answers. */
async function callTool(mcp: { url: string; token: string }, name: string, args: object) {
  const res = (await (await fetch(mcp.url, { method: 'POST', headers: { authorization: `Bearer ${mcp.token}` }, body: JSON.stringify({ jsonrpc: '2.0', id: 1, method: 'tools/call', params: { name, arguments: args } }) })).json()) as any;
  return { isError: res.result.isError as boolean, text: res.result.content[0].text as string };
}

test('an agent of one sessions service creates a session on another over loopback, at the other\'s permissions, and the other keeps where it came from', async () => {
  const { project, work, here, other, closers, cleanUp } = folders();
  try {
    const mini = await other();

    vi.stubEnv('CARRIER_HOME', here);
    const claude = new FakeChatRunner();
    claude.setup = (conversation) => {
      const current = claude.opened.at(-1)!.options?.permissionMode ?? 'default';
      conversation.options = [{ id: 'permissionMode', label: 'Permission mode', values: ['default', 'acceptEdits', 'plan', 'auto'].map((id) => ({ id, label: id })), current }];
    };
    const git = new FakeGit();
    git.repos.set(work, { head: 'main', branches: ['main'], origin: 'https://github.com/acme/app' });
    const host = await startSessionsHost({ installLogging: () => {}, signals: false, exit: () => {}, runners: { claude }, git, binaryFound: () => true, textGenerator: new FakeTextGenerator() });
    closers.push(host.stop);
    const client = await connectControl(sessionsSocketIn(sessionsPlacesOf().state));
    closers.push(() => client.close());
    await client.request('allowHost', { name: 'Mini', address: mini.address, serverId: mini.serverId, token: mini.token });

    /** A session of this host at `permissionMode` whose turn the person started, and its agent's call of `session_create` on the other. */
    const creator = async (permissionMode: string) => {
      const { session } = (await client.request('open', { agent: 'claude', folder: work, options: { permissionMode } })) as { session: { id: string } };
      const { mcp } = claude.opened.at(-1)!;
      await client.request('send', { sessionId: session.id, text: 'hand it over' });
      return { id: session.id, call: (name: string, args: object) => callTool(mcp!, name, args) };
    };

    const below = await creator('plan');
    const above = await creator('auto');
    const made: { id: string; from: string }[] = [];
    // the second names no project: the other host finds its own of the same repository
    for (const [from, named] of [[below, { project: 'App' }], [above, {}]] as const) {
      const args = { task: 'Build it', host: 'Mini', ...named, requestId: 'r1' };
      const { isError, text } = await from.call('session_create', args);
      expect(isError, text).toBe(false);
      expect(JSON.parse(text)).toEqual({ sessionId: expect.any(String), host: 'Mini', serverId: expect.any(String) });
      expect(await from.call('session_create', args)).toEqual({ isError, text });
      made.push({ id: JSON.parse(text).sessionId, from: from.id });
    }
    expect((await below.call('session_read', { sessionId: made[0]!.id })).text).toContain('That session is on another host, "Mini"');

    const remote = await hostConnector()({ address: mini.address, token: mini.token });
    closers.push(remote.close);
    const rows = async () => ((await remote.request('list')) as { sessions: any[] }).sessions;
    await vi.waitFor(async () => expect((await rows()).map((row) => [row.preparation, row.turns])).toEqual([[null, 1], [null, 1]]), { timeout: 10_000 });
    for (const { id, from } of made) {
      expect((await rows()).find((row) => row.id === id)).toMatchObject({ folder: expect.not.stringMatching(project), workspace: { kind: 'worktree', base: project }, origin: { sessionId: from } });
      expect(((await remote.request('events', { sessionId: id, limit: 50 })) as { events: any[] }).events.find((event) => event.kind === 'user')).toMatchObject({ text: 'Build it', from: { sessionId: from, title: 'another host', serverId: expect.any(String) } });
      expect((await remote.request('resume', { sessionId: id }) as { options: any[] }).options[0].current).toBe('acceptEdits');
    }
  } finally {
    await cleanUp();
  }
}, 60_000);

test('the answer of a session on another host wakes its creator once, after a cut, after either service restarted and when the other cuts it short, and leaves no client connected', async () => {
  const { work, here, other, closers, cleanUp } = folders();
  try {
    let mini = await other();
    vi.stubEnv('CARRIER_HOME', here);
    const start = async () => {
      const claude = new FakeChatRunner();
      const host = await startSessionsHost({ installLogging: () => {}, signals: false, exit: () => {}, runners: { claude }, git: new FakeGit(), binaryFound: () => true, textGenerator: new FakeTextGenerator() });
      closers.push(host.stop);
      const client = await connectControl(sessionsSocketIn(sessionsPlacesOf().state));
      closers.push(() => client.close());
      return { claude, host, client };
    };
    let near = await start();
    await near.client.request('allowHost', { name: 'Mini', address: mini.address, serverId: mini.serverId, token: mini.token });
    const { session } = (await near.client.request('open', { agent: 'claude', folder: work })) as { session: { id: string } };
    const { mcp } = near.claude.opened.at(-1)!;
    const conversation = near.claude.conversations.at(-1)!;
    const idle = () => near.claude.conversations.at(-1)!.emit({ kind: 'turn_end', outcome: 'ok' });
    /** A turn of the person in which the agent creates a session on the other host, which the creator then watches. */
    const create = async (task: string) => {
      await near.client.request('send', { sessionId: session.id, text: 'hand it over' });
      const made = await callTool(mcp!, 'session_create', { task, host: 'Mini', project: 'App' });
      expect(made.isError, made.text).toBe(false);
      idle();
      await mini.connected(1);
      return (JSON.parse(made.text) as { sessionId: string }).sessionId;
    };
    const woken = (task: string, sent: () => string[]) => vi.waitFor(() => expect(sent().at(-1)).toContain(`<answer>\nanswer to ${task}\n</answer>`), { timeout: 20_000 });

    const made = [await create('later: a cut')];
    await mini.tell('cut');
    await mini.tell('finish');
    await mini.tell('open');
    await woken('later: a cut', () => conversation.sent);
    await mini.connected(0);
    idle();

    made.push(await create('later: the other restarts'));
    await mini.tell('cut');
    await mini.tell('finish');
    await mini.stop();
    mini = await other(mini.port);
    await woken('later: the other restarts', () => conversation.sent);
    await mini.connected(0);
    idle();

    made.push(await create('later: the other is cut'));
    await mini.stop(); // with the task still running
    mini = await other(mini.port);
    await vi.waitFor(() => expect(conversation.sent.at(-1)).toContain('<answer>\nIt stopped: it was cut before finishing'), { timeout: 20_000 });
    await mini.connected(0);
    idle();

    made.push(await create('later: the creator restarts'));
    near.client.close();
    await near.host.stop();
    await mini.connected(0);
    await mini.tell('finish');
    near = await start(); // nobody asks it for anything: it watches from its rows, and reopens the creator
    await woken('later: the creator restarts', () => near.claude.conversations.at(-1)?.sent ?? []);
    await mini.connected(0);

    const { events } = (await near.client.request('events', { sessionId: session.id, limit: 200 })) as { events: { kind: string; session?: string }[] };
    expect(events.filter((event) => event.kind === 'wake').map((event) => event.session)).toEqual(made);
  } finally {
    await cleanUp();
  }
}, 90_000);
