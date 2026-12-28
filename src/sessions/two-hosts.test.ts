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

test('an agent of one sessions service creates a session on another over loopback, at the other\'s permissions, and the other keeps where it came from', async () => {
  const root = realpathSync(mkdtempSync(join(tmpdir(), 'th-')));
  const [here, there, project, work] = [join(root, 'a'), join(root, 'b'), join(root, 'app'), join(root, 'w')];
  for (const folder of [here, there, join(project, '.git'), work]) mkdirSync(folder, { recursive: true });
  writeFileSync(join(there, 'projects.json'), JSON.stringify({ projects: [{ path: project, name: 'App', origin: 'added' }] }));
  writeFileSync(join(there, 'sessions.json'), JSON.stringify({ newSession: { access: { permissionMode: 'acceptEdits' } } }));
  const closers: (() => unknown)[] = [];
  try {
    const other = spawn(process.execPath, [fileURLToPath(new URL('./other-host.fixture.ts', import.meta.url)), project], { env: { ...process.env, CARRIER_HOME: there }, stdio: ['pipe', 'pipe', 'inherit'] });
    const ended = once(other, 'exit');
    closers.push(async () => {
      other.stdin.end();
      const late = setTimeout(() => other.kill('SIGKILL'), 10_000);
      await ended;
      clearTimeout(late);
    });
    const [line] = (await Promise.race([once(createInterface({ input: other.stdout }), 'line'), ended.then(() => Promise.reject(new Error('the other host did not start')))])) as [string];
    const mini = JSON.parse(line) as { address: string; serverId: string; token: string };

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
      const call = async (name: string, args: object) => {
        const res = (await (await fetch(mcp!.url, { method: 'POST', headers: { authorization: `Bearer ${mcp!.token}` }, body: JSON.stringify({ jsonrpc: '2.0', id: 1, method: 'tools/call', params: { name, arguments: args } }) })).json()) as any;
        return { isError: res.result.isError as boolean, text: res.result.content[0].text as string };
      };
      return { id: session.id, call };
    };

    const below = await creator('plan');
    const above = await creator('auto');
    const made: { id: string; from: string }[] = [];
    // the second names no project: the other host finds its own of the same repository
    for (const [from, named] of [[below, { project: 'App' }], [above, {}]] as const) {
      const args = { task: 'Build it', host: 'Mini', ...named, requestId: 'r1' };
      const { isError, text } = await from.call('session_create', args);
      expect(isError, text).toBe(false);
      expect(JSON.parse(text)).toEqual({ sessionId: expect.any(String), host: 'Mini' });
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
      expect(((await remote.request('events', { sessionId: id, limit: 50 })) as { events: any[] }).events.find((event) => event.kind === 'user')).toMatchObject({ text: 'Build it', from: { sessionId: from, title: 'another host' } });
      expect((await remote.request('resume', { sessionId: id }) as { options: any[] }).options[0].current).toBe('acceptEdits');
    }
  } finally {
    for (const close of closers.reverse()) await close();
    vi.unstubAllEnvs();
    rmSync(root, { recursive: true, force: true });
  }
}, 60_000);
