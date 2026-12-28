// The second host of `two-hosts.test.ts`, a process of its own because a sessions service takes its folder from `CARRIER_HOME`: the service over fakes,
// with a gateway on loopback. It prints how to reach it and stops when its input closes.
import { join } from 'node:path';
import { serverIdPathOf, serverTokenPathOf, sessionsPlacesOf } from '../config/places.ts';
import { serverId, serverToken } from '../connection/access/identity.ts';
import { startGateway } from '../connection/remote/gateway.ts';
import { FakeChatRunner, FakeGit, FakeTextGenerator } from './fake.ts';
import { startSessionsHost } from './host.ts';

const project = process.argv[2]!;
const claude = new FakeChatRunner();
claude.setup = (conversation) => {
  const current = claude.opened.at(-1)!.options?.permissionMode ?? 'default';
  conversation.options = [{ id: 'permissionMode', label: 'Permission mode', values: ['default', 'acceptEdits', 'plan', 'auto'].map((id) => ({ id, label: id })), current }];
  conversation.reply = () => queueMicrotask(() => conversation.emit({ kind: 'assistant', text: 'done' }, { kind: 'turn_end', outcome: 'ok' }));
};
const git = new FakeGit();
git.repos.set(project, { head: 'main', branches: ['main'], remoteBranches: ['main'], origin: 'git@github.com:acme/app.git' });

const host = await startSessionsHost({ installLogging: () => {}, signals: false, exit: () => process.exit(0), runners: { claude }, git, binaryFound: () => true, textGenerator: new FakeTextGenerator(), pulls: { find: async () => null, heads: async () => new Map(), states: async () => new Map() } });
const id = serverId(serverIdPathOf());
const token = serverToken(serverTokenPathOf());
const state = sessionsPlacesOf().state;
const gateway = await startGateway({ address: { host: '127.0.0.1', port: 0 }, token: () => token, serverId: id, version: '9.9.9', sockets: { engine: join(state, 'none.sock'), sessions: join(state, 'sessions.sock') } });

process.stdin.on('end', () => {
  gateway.close();
  void host.stop();
});
process.stdin.resume();
process.stdout.write(`${JSON.stringify({ address: `ws://127.0.0.1:${gateway.port}`, serverId: id, token })}\n`);
