import { mkdirSync, mkdtempSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { afterEach, beforeEach, expect, test, vi } from 'vitest';
import { WebSocket } from 'ws';
import { conversations } from '../src/core/chat/conversations.ts';
import { catalogStore } from '../../src/client/host/catalog.ts';
import { newSessionStore } from '../src/core/new-session/new-session.ts';
import { canSend } from '../src/core/new-session/state.ts';
import { hostConnection } from '../../src/client/host/host.ts';
import type { OpenTransport } from '../../src/client/connection/transport.ts';
import { sessionsPlacesOf, sessionsSocketIn } from '../../src/config/places.ts';
import type { Machine } from '../../src/doctor/detect.ts';
import { realClock } from '../../src/orchestration/clock.ts';
import { FakeChatRunner, FakeGit, type FakeConversation } from '../../src/sessions/fake.ts';
import { startSessionsHost } from '../../src/sessions/host.ts';
import type { UsageDeps } from '../../src/usage/service.ts';
import { webAccess } from '../../src/connection/web/access.ts';
import { startWebServer } from '../../src/connection/web/server.ts';
import type { AskMachine } from '../src/connection/machine.ts';
import { Refused } from '../../src/client/connection/service.ts';
import { webDictationPathsOf, webHostsPathOf } from '../../src/config/places.ts';
import { machineAnswers, type MachinePorts, type MachineReply } from '../../src/machine/answer.ts';
import { dictationsFile } from '../../src/machine/dictations.ts';
import { allowHostOn } from '../../src/terminal/cli/commands/allow-host.ts';
import { checkHost } from '../../src/machine/host-check.ts';
import { hostsFile } from '../../src/machine/hosts.ts';
import type { Sharing } from '../../src/machine/sharing.ts';

// The web client against the real sessions service through the real `carrier web`; only the agent, and what is read of the machine, are fakes.

/** The Carrier folder of the test. */
export let root: string;
/** What a test started, ended in the opposite order. */
export let ends: (() => unknown)[];
beforeEach(() => {
  root = mkdtempSync(join(tmpdir(), 'wc-')); // short: a socket path holds 103 bytes on macOS
  vi.stubEnv('CARRIER_HOME', root);
  ends = [];
});
afterEach(async () => {
  for (const end of ends.reverse()) await end();
  rmSync(root, { recursive: true, force: true });
  vi.unstubAllEnvs();
});

const down = async () => Promise.reject(new Error('down'));
function fakeSharing(): MachinePorts['sharing'] {
  let running = false;
  let installed = false;
  const status = async (): Promise<Sharing> => ({
    running, listen: running ? { host: '100.64.0.1', port: 47770 } : null, pid: null, startedAt: null, serverId: null, version: null, startup: { installed, loaded: false, stale: false }, canKeep: true, supervised: false,
    tokenFile: '', idFile: '', tailscale: { installed: true, state: 'Running', ips: ['100.64.0.1'], dnsName: 'here.tail1.ts.net' }, code: null, devices: [], blocked: [], ssh: { user: 'me', hosts: ['here.local'] }, remoteLogin: null,
  });
  return { status, start: async () => void (running = true), stop: async () => void (running = false), keep: async (on) => void ([installed, running] = [on, on || running]), token: async () => ({ token: 'secret', link: null }), renewToken: () => {}, block: () => {}, allow: () => {} };
}
/** What the service reads from this machine: a Claude that is signed in, and nothing else. */
const machine: Machine = { resolveBinary: (name) => `/opt/bin/${name}`, version: async () => '1.0', login: async () => 'in', localModels: down };
const usage: Pick<UsageDeps, 'ports' | 'history'> = {
  ports: { clock: realClock, claudeUsage: down, run: down, spawnRpc: () => { throw new Error('no child in this test'); }, localModels: down },
  history: { files: { list: async () => [], stat: down, read: down }, openReadonly: () => undefined },
};

export async function carrier({ realGit = false } = {}) {
  const claude = new FakeChatRunner();
  const git = new FakeGit();
  const service = await startSessionsHost({ installLogging: () => {}, clock: realClock, exit: vi.fn(), signals: false, runners: { claude }, ...(realGit === false && { git }), binaryFound: () => true, machine, usage, github: { repos: async () => ({ repos: [], hasMore: false }), login: async () => 'me', branches: async () => ({ default: 'main', branches: [], hasMore: false }) } });
  ends.push(service.stop);
  const page = join(root, 'page');
  const work = join(root, 'work');
  mkdirSync(page);
  mkdirSync(work);
  writeFileSync(join(page, 'index.html'), '');
  const access = webAccess();
  const hosts = hostsFile(webHostsPathOf(root), checkHost);
  const sharing = fakeSharing();
  const sessions = sessionsSocketIn(sessionsPlacesOf(root).state);
  const web = await startWebServer({ port: 0, folder: page, access, sockets: { engine: join(root, 'none.sock'), sessions }, machine: machineAnswers({ hosts, allowHost: allowHostOn(root, hosts.reach), sharing, dictations: dictationsFile(webDictationPathsOf(root)), cleanup: { models: async () => ['small'], run: async ({ text }) => text.toUpperCase() }, startFleet: async () => {}, showFile: async () => {}, openFile: async () => ({ opened: false }), githubPicture: async () => null, programs: async () => ({ system: 'linux', git: { found: true, path: '/usr/bin/git', version: '2.50.1' }, gh: { found: false }, carrier: { path: '/usr/bin/carrier', version: '1.0' }, path: '/usr/bin' }), places: () => ({ folder: { path: root, exists: true }, logs: { path: join(root, 'logs'), exists: false }, startLog: { path: join(root, 'logs/start.log'), exists: false } }) }), hosts: hosts.reach });
  ends.push(web.close);
  const token = access.redeem(access.newCode())!;

  const sockets: WebSocket[] = [];
  const origin = `http://127.0.0.1:${web.port}`;
  const openAt = (place: string): OpenTransport => (name, on) => {
    const socket = new WebSocket(`ws://127.0.0.1:${web.port}${place}/${name}`, ['carrier', `token.${token}`], { origin });
    sockets.push(socket);
    socket.on('message', (data) => on.message(String(data)));
    socket.on('close', (code) => on.ended(({ 4411: 'needsToken', 4412: 'blocked', 4502: 'unreachable' } as const)[code] ?? 'lost'));
    socket.on('error', () => {});
    const send = (text: string) => void (socket.readyState === WebSocket.CONNECTING ? socket.once('open', () => socket.send(text)) : socket.send(text));
    return { send, close: () => socket.close() };
  };
  const ask: AskMachine = async (cmd, fields) => {
    const reply = await fetch(`${origin}/machine`, { method: 'POST', headers: { Origin: origin, Authorization: `Bearer ${token}` }, body: JSON.stringify({ ...fields, cmd }) });
    const answer = (await reply.json()) as MachineReply;
    if (answer.ok === false) throw new Refused(answer.error, answer.code, answer.params);
    return answer.data as never;
  };
  const host = hostConnection(openAt(''), 50);
  host.start();
  ends.push(host.stop);

  const catalog = catalogStore(host);
  const draft = newSessionStore(host, catalog, { getItem: () => null, setItem: () => {} });
  catalog.start();
  draft.start();
  await eventually(() => expect([draft.state().agent, draft.state().loadingOptions]).toEqual(['claude', false]));
  return { host, ask, openAt, sessionsSocket: sessions, claude, git, work, draft, catalog, ready: () => canSend(draft.state(), catalog.state()), agent: () => claude.conversations.at(-1) as FakeConversation, cut: () => sockets.forEach((socket) => socket.terminate()) };
}

/** A session in a plain folder whose agent answered its first message. */
export async function conversation() {
  const all = await carrier();
  all.claude.setup = (agent) => void (agent.reply = (text) => void (text === 'begin' && agent.emit({ kind: 'turn_end', outcome: 'ok' })));
  await all.draft.chooseFolder(all.work);
  await eventually(() => expect(all.draft.options().map(({ id }) => id)).toContain('permissionMode'));
  all.draft.chooseOption('permissionMode', 'default'); // a new one is free, and answers its own approvals
  all.draft.setText('begin');
  const { sessionId } = (await all.draft.send())!;
  await eventually(() => expect(all.agent().sent).toEqual(['begin']));
  return { ...all, sessionId };
}

export const eventually = (check: () => void) => vi.waitFor(check, { timeout: 5000, interval: 10 });
