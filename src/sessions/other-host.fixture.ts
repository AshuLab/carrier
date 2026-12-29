// The second host of `two-hosts.test.ts`, a process of its own because a sessions service takes its folder from `CARRIER_HOME`: the service over fakes,
// with a gateway on loopback (on the port given, so a restarted one is where it was). It prints how to reach it and stops when its input closes.
// A task that starts with "later" is not answered until the test says `finish`; `cut` and `open` take the gateway down and up; `clients` says who is connected.
// Each of those is answered with a line.
import { join } from 'node:path';
import { createInterface } from 'node:readline';
import { serverIdPathOf, serverTokenPathOf, sessionsPlacesOf } from '../config/places.ts';
import { serverId, serverToken } from '../connection/access/identity.ts';
import { startGateway } from '../connection/remote/gateway.ts';
import { FakeChatRunner, FakeGit, FakeTextGenerator, type FakeConversation } from './fake.ts';
import { startSessionsHost } from './host.ts';

const [project, port = '0'] = process.argv.slice(2) as [string, string?];
const later: FakeConversation[] = [];
/** The task itself, without the words that say another host sent it. */
const task = (conversation: FakeConversation) => conversation.sent[0]!.split('\n').at(-1)!;
const answer = (conversation: FakeConversation) => conversation.emit({ kind: 'assistant', text: `answer to ${task(conversation)}` }, { kind: 'turn_end', outcome: 'ok' });
const claude = new FakeChatRunner();
claude.setup = (conversation) => {
  const current = claude.opened.at(-1)!.options?.permissionMode ?? 'default';
  conversation.options = [{ id: 'permissionMode', label: 'Permission mode', values: ['default', 'acceptEdits', 'plan', 'auto'].map((id) => ({ id, label: id })), current }];
  conversation.reply = () => queueMicrotask(() => (task(conversation).startsWith('later') ? later.push(conversation) : answer(conversation)));
};
const git = new FakeGit();
git.repos.set(project, { head: 'main', branches: ['main'], remoteBranches: ['main'], origin: 'git@github.com:acme/app.git' });

const host = await startSessionsHost({ installLogging: () => {}, signals: false, exit: () => process.exit(0), runners: { claude }, git, binaryFound: () => true, textGenerator: new FakeTextGenerator(), pulls: { find: async () => null, heads: async () => new Map(), states: async () => new Map() } });
const id = serverId(serverIdPathOf());
const token = serverToken(serverTokenPathOf());
const state = sessionsPlacesOf().state;
let clients = 0;
const serve = (on: number) => startGateway({ address: { host: '127.0.0.1', port: on }, token: () => token, serverId: id, version: '9.9.9', sockets: { engine: join(state, 'none.sock'), sessions: join(state, 'sessions.sock') }, connected: () => (clients++, () => void clients--) });
let gateway = await serve(Number(port));
const bound = gateway.port;
const say = (reply: object) => process.stdout.write(`${JSON.stringify(reply)}\n`);

const commands: Record<string, () => unknown> = {
  finish: () => later.splice(0).forEach(answer),
  cut: () => gateway.close(),
  open: async () => void (gateway = await serve(bound)),
  clients: () => {},
};
createInterface({ input: process.stdin })
  .on('line', async (line) => {
    await commands[line]!();
    say({ clients });
  })
  .on('close', () => {
    gateway.close();
    void host.stop();
  });
say({ address: `ws://127.0.0.1:${bound}`, serverId: id, token, port: bound });
