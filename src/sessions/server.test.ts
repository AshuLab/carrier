import { existsSync, mkdirSync, mkdtempSync, readFileSync, readdirSync, rmSync, statSync, writeFileSync } from 'node:fs';
import { connect, type Socket } from 'node:net';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { afterEach, beforeEach, describe, expect, test, vi } from 'vitest';
import { sessionsConfigPathOf, sessionsPlacesOf, engineConfigPathOf, projectsPathOf, providersPathOf } from '../config/places.ts';
import { validEngineFile, validEngineRepos, addProjects } from '../config/testing.ts';
import { createAllowedHosts } from './allowed-hosts.ts';
import { editSessionsSettings, getSessionsSettings } from './config.ts';
import { FakeRemoteHost } from './fake.ts';
import { engineRequests, type EngineSetupHost } from './engine-requests.ts';
import { skillRequests } from './skill-requests.ts';
import { createSkills } from '../harnesses/skills.ts';
import { fakeEngine } from './fake-engine.ts';
import { getProjectIconImage } from './browse.ts';
import { projectEdits } from './project-edits.ts';
import { providersRequests } from './providers-requests.ts';
import { ChatRefused, textCode } from './runner.ts';
import { realClock } from '../orchestration/clock.ts';
import { createAttachmentUploads } from './attachment-uploads.ts';
import { createChangeHub, type ChangeHub } from './changes.ts';
import { boundEvent } from './transcript.ts';

// A few tests ask every request of the protocol in turn: on a machine busy with other work they take minutes, not seconds.
vi.setConfig({ testTimeout: 120_000 });
import { sessionsRequest, startSessionsServer, type ChatControls } from './server.ts';

let dir: string;
let sockets: Socket[];
let closers: (() => void)[];
beforeEach(() => {
  dir = mkdtempSync(join(tmpdir(), 'ch-')); // short: a socket path holds 103 bytes on macOS
  sockets = [];
  closers = [];
});
afterEach(() => {
  vi.unstubAllEnvs();
  for (const socket of sockets) socket.destroy();
  for (const close of closers) close();
  rmSync(dir, { recursive: true, force: true });
});

// the skill home and the harnesses' folders go under a scratch home, and a harness that counts how often it is asked
let harnessAsked = 0;
// the machine of Fleet's setup: a `gh` login and the program of Agent Forge there, and no model to start from but what it names
let signedIn: string | undefined = 'diego';
const setupHost: EngineSetupHost = { ghLogin: async () => signedIn, which: (program) => program === 'agent-forge', codexModel: () => undefined, codexModels: () => [{ value: 'gpt-5-codex' }], agyModels: () => [], localModels: async () => [] };
const userHome = () => join(dir, 'user');
const harness = () => createSkills({ home: userHome(), folder: home(), now: () => 1_000_000, timeoutMs: 1000, claudeCommands: async () => (harnessAsked++, [{ name: 'ship', description: 'Ship it' }]), codexSkills: async () => ({ data: [{ skills: [] }] }), pluginList: async () => '[]', agyPluginList: async () => '[]', codexSystemSkills: join(dir, 'system') });
const noClients = { joined: () => {}, left: () => {} };
const controls = (): ChatControls => ({
  agents: () => [],
  offers: () => ({ rev: offersRevNow, scratch: true, keepBackground: true, steer: true, allowedHosts: true, createSession: true, agents: [], accounts: [] }),
  harnessModels: async ({ harness }) => {
    if (harness === 'agy' && modelsRefusal) throw new ChatRefused(modelsRefusal, 'The models of agy could not be listed', { harness });
    return { harness, models: [{ id: 'fam-low', label: 'Fam (Low)' }] };
  },
  list: () => ({ sessions: [] }),
  open: async () => {
    throw new ChatRefused('folder.notFound', 'That folder does not exist');
  },
  openPlan: async ({ plan }) => ({ session: { agent: plan.agent, state: 'preparing' } }),
  retryPreparation: async ({ sessionId }) => ({ retried: sessionId }),
  cancelPreparation: async ({ sessionId }) => {
    if (sessionId === '00000000-0000-4000-8000-000000000000') throw new ChatRefused('session.notPreparing', 'This session is not being prepared, so there is nothing to cancel');
    return { plan: { text: 'hi' } };
  },
  resume: async () => ({}),
  send: () => {
    throw new Error('the disk says secret things');
  },
  answer: ({ approvalId, choiceId }) => ({ approvalId, choiceId }),
  interrupt: async () => ({}),
  switchAgent: async ({ sessionId, agent }) => {
    if (agent === 'busy') throw new ChatRefused('session.busy', 'This session is working; interrupt it or wait, then switch its agent');
    return { session: { id: sessionId, agent }, options: [] };
  },
  stopTask: async ({ sessionId, taskId }) => ({ sessionId, taskId }),
  fork: async ({ sessionId, eventId }) => {
    if (eventId === 9) throw new ChatRefused('session.fork.notForkable', 'This session cannot be forked at that turn');
    return { session: { forkedFrom: { id: sessionId }, forkedAt: eventId } };
  },
  setOption: async ({ option, value }) => ({ option, value }),
  agentOptions: async ({ agent }) => ({ agent }),
  events: ({ after = 0, before, reasoning, lists, summary, streamed, since, until, kinds }) => ({ after, ...(before !== undefined && { before }), ...(reasoning !== undefined && { reasoning }), ...(lists !== undefined && { lists }), ...(summary !== undefined && { summary }), ...(streamed !== undefined && { streamed }), ...(since !== undefined && { since }), ...(until !== undefined && { until }), ...(kinds !== undefined && { kinds }) }),
  close: async () => ({}),
  archive: async ({ archived }) => ({ archived }),
  delete: async () => ({}),
  rename: ({ title }) => ({ title }),
  endedWork: () => ({ events: [], cleared: [] }),
  clearWork: () => ({}),
  pin: () => ({}),
  snooze: () => ({}),
  tellCall: async () => ({ told: true }),
  endCall: () => ({}),
  seen: () => ({}),
  setDraft: ({ draft }) => ({ draft }),
  saveNewDraft: ({ draftId, text, files = [], references = [], plan, updatedAt }) => ({ draft: { id: draftId ?? 'd1', text, files, references, plan, updatedAt: updatedAt ?? 1 } }),
  deleteNewDraft: () => ({}),
  regenerateTitle: async ({ sessionId }) => {
    if (sessionId === '00000000-0000-4000-8000-000000000000') throw new ChatRefused('title.noGenerator', 'Could not write a title: no text generator is chosen; choose one in Providers');
    return { title: 'A generated title' };
  },
  regenerateTitles: () => {
    if (refuseBulkTitles) throw new ChatRefused('title.noGenerator', 'Could not write titles: no text generator is chosen; choose one in Providers');
    return { started: 3 };
  },
  deletePreview: async ({ sessionIds }) => ({ sessionIds }),
  workspace: async ({ folder }) => ({ folder }),
  fetch: async ({ folder }) => ({ folder, fetched: true }),
  suggestName: async ({ folder }) => ({ name: `named-in-${folder}` }),
  checkName: async ({ name }) => ({ valid: true, free: true, name }),
  cloneProject: async ({ repo, parent }) => {
    if (repo === 'acme/missing') throw new ChatRefused('project.exists', 'acme/missing is already a project', { repo: 'acme/missing' });
    if (repo === 'acme/known') return { repo, folder: '/work/known', state: 'alreadyProject' };
    return { repo, folder: `${parent ?? '/projects'}/${repo}`, state: 'cloning' };
  },
  listProjectClones: () => ({ clones: [{ repo: 'acme/app', folder: '/projects/acme/app', state: 'cloning', progress: 'Receiving objects: 45%' }] }),
  listProjectWorktrees: async ({ folders }) => ({
    projects: folders.map((folder) =>
      folder === '/gone'
        ? { folder, error: { code: 'folder.missing', text: 'That folder does not exist', params: {} } }
        : { folder, main: { path: folder, branch: 'main', state: 'clean' }, worktrees: [{ path: '/home/sessions/worktrees/acme/app/kerrigan', kind: 'session', branch: 'carrier/kerrigan', session: null, lastActiveAt: 1000, activity: null, integration: 'pushed', pullRequest: null }] },
    ),
  }),
  listProjectDisk: ({ folders, refresh }) => ({ projects: folders.map((folder) => ({ folder, bytes: 2048, measuredAt: 5, parts: { [folder]: 2048 } })), measuring: refresh === 'now' ? folders : [] }),
  listProjectRefs: async (args) => ({ asked: args }),
  checkProjectRefs: async (args) => ({ asked: args }),
  findFinishedRefs: async (args) => ({ asked: args }),
  removeProjectRefs: async ({ items }) => ({ results: items.map(({ id }) => ({ id, error: id === 'w:/open' ? { code: 'worktree.sessionOpen', text: 'Its session is open', params: {} } : null })) }),
  cleanProjectWorktrees: async () => ({ removed: [{ path: '/w/a', bytes: 2048 }], skipped: [{ path: '/w/b', reason: 'It has uncommitted changes' }] }),
  deleteProjectFolder: async ({ path }) => {
    if (path === '/w/added') throw new ChatRefused('project.notMadeByCarrier', `${path} was not cloned or created by Carrier, so Carrier does not delete its folder`, { path });
    if (path === '/w/busy') return { deleted: false, blockers: [{ path: '/w/busy', kind: 'main', reason: 'uncommitted' }] };
    return { deleted: true, path, removedWorktrees: [], leftWorktrees: [] };
  },
  dismissClone: () => ({ clones: [] }),
  newProject: async ({ name, parent }) => {
    if (name === 'taken') throw new ChatRefused('project.nameTaken', 'taken is already a project; choose another name', { name: 'taken' });
    return { folder: `${parent ?? '/projects'}/local/${name}` };
  },
  githubRepos: async ({ page }) => ({ page }),
  repoBranches: async ({ repo }) => ({ repo }),
  providers: async () => ({ accounts: [] }),
  hostInfo: () => ({ home: '/home/me', projectsFolder: '/home/me/projects', carrierFolder: '/home/me/.carrier', hostname: 'box' }),
  listProjects: async () => ({ projects: [{ path: '/work/app', origin: 'added', status: 'ok', isGit: true, repo: null }] }),
  listDirectory: async ({ path }) => {
    if (path === '/gone') throw new ChatRefused('folder.missing', 'That folder does not exist');
    return { path, parent: null, entries: [], truncated: false };
  },
  getProjectIconImage: (args) => getProjectIconImage(args, home()),
  sessionRoot: async (args) => {
    if (args.sessionId === '00000000-0000-4000-8000-000000000000') throw new ChatRefused('session.unknown', 'There is no such session');
    return { args };
  },
  sessionFolder: async (args) => {
    if (args.path === '..') throw new ChatRefused('files.climbs', 'A path with ".." is not read');
    return { args };
  },
  sessionChanges: async (args) => {
    if (args.sessionId === '00000000-0000-4000-8000-000000000000') throw new ChatRefused('files.notTracked', 'Changes are not tracked in this folder');
    return { args };
  },
  sessionFile: async (args) => {
    if (args.path === '..') throw new ChatRefused('files.climbs', 'A path with ".." is not read');
    return { args };
  },
  sessionPage: async (args) => ({ args }),
  sessionDiff: async (args) => {
    if (args.path === '..') throw new ChatRefused('files.climbs', 'A path with ".." is not read');
    if (args.path === 'unread') throw new ChatRefused('files.diffFailed', 'The changes of that file could not be read');
    return { args };
  },
  sessionLinks: async (args) => {
    if (args.sessionId === '00000000-0000-4000-8000-000000000000') throw new ChatRefused('session.unknown', 'There is no such session');
    return { args };
  },
  sessionSearch: async (args) => {
    if (args.sessionId === '00000000-0000-4000-8000-000000000000') throw new ChatRefused('session.unknown', 'There is no such session');
    return { args };
  },
  usage: async (args) => ({ args }),
  usageOverride: (args) => {
    if (args.model === 'refused') throw new ChatRefused('usage.priceInvalid', 'That price cannot be saved', { model: 'refused' });
    return { args };
  },
  // the real writing code, over a scratch Carrier folder
  ...createAllowedHosts({ folder: home(), connect: remoteHost.connect }).requests,
  createSession: async (args) => ({ args }),
  firstTasks: (args) => ({ args }),
  getSessionsSettings: () => getSessionsSettings(home()),
  editSessionsSettings: ({ changes }) => editSessionsSettings(changes, home()),
  ...providersRequests(home()),
  ...engineRequests(home(), setupHost),
  ...skillRequests(home(), harness(), userHome()),
  addProject: (args) => projectEdits.addProject(args, home()),
  removeProject: (args) => projectEdits.removeProject(args, home()),
  updateProject: (args) => projectEdits.updateProject(args, home()),
  moveProject: (args) => projectEdits.moveProject(args, home()),
  updateProjectIcon: (args) => projectEdits.updateProjectIcon(args, home()),
  setProjectIconImage: (args) => projectEdits.setProjectIconImage(args, home()),
  updateProjectDefaults: (args) => projectEdits.updateProjectDefaults(args, home()),
  updateProjectTags: (args) => projectEdits.updateProjectTags(args, home()),
  updateProjectActions: (args) => projectEdits.updateProjectActions(args, home()),
  setProjectsFolder: (args) => projectEdits.setProjectsFolder(args, home()),
});
let refuseBulkTitles = false;
// the other host `allowHost` tries
let remoteHost = new FakeRemoteHost();
// the revision the fake `offers` answers and the change hub says now
let offersRevNow = 'r1';
// the revision the change hub says the projects have now
let projectsRevNow = 'p1';
let engineConfigRevNow = 'e1';
// the refusal the fake `harnessModels` throws, when set
let modelsRefusal: string | undefined;
// what the change hub says a session's cursor is (undefined: it is not there) and which sessions gained or lost a watcher
let cursors: Record<string, number>;
let watchedChanges: string[][];
let hub: ChangeHub;
async function open({ stop = async () => {}, clients = noClients, send, list }: { stop?: () => Promise<void>; clients?: typeof noClients; send?: ChatControls['send']; list?: ChatControls['list'] } = {}) {
  refuseBulkTitles = false;
  remoteHost = new FakeRemoteHost();
  const ofThis = { cursors: {} as Record<string, number>, watched: [] as string[][] }; // a connection of the last test that closes late says so to its own hub
  [cursors, watchedChanges] = [ofThis.cursors, ofThis.watched];
  offersRevNow = 'r1';
  projectsRevNow = 'p1';
  engineConfigRevNow = 'e1';
  modelsRefusal = undefined;
  hub = createChangeHub({ clock: realClock, cursorOf: (sessionId) => ofThis.cursors[sessionId], watchedChanged: (sessionIds) => ofThis.watched.push(sessionIds), watchFiles: () => undefined, offersRev: () => offersRevNow, projectsRev: () => projectsRevNow, engineConfigRev: () => engineConfigRevNow });
  const server = await startSessionsServer({ stateDir: dir, startedAt: 1234, controls: { ...controls(), ...(send !== undefined && { send }), ...(list !== undefined && { list }) }, changes: hub, uploads: createAttachmentUploads(home()), stop, clients });
  closers.push(server.close);
}

async function client() {
  const socket = connect(join(dir, 'sessions.sock'));
  sockets.push(socket);
  socket.setEncoding('utf8');
  const lines: string[] = [];
  const waiting: ((line: string) => void)[] = [];
  let buffer = '';
  let closed = false;
  socket.on('data', (chunk: string) => {
    buffer += chunk;
    for (let end = buffer.indexOf('\n'); end >= 0; end = buffer.indexOf('\n')) {
      const line = buffer.slice(0, end);
      buffer = buffer.slice(end + 1);
      (waiting.shift() ?? ((l) => lines.push(l)))(line);
    }
  });
  socket.on('close', () => (closed = true));
  socket.on('error', () => {});
  const next = () => new Promise<any>((resolve) => (lines.length > 0 ? resolve(JSON.parse(lines.shift()!)) : waiting.push((line) => resolve(JSON.parse(line)))));
  const hello = await next();
  return { hello, socket, next, ask: async (line: string) => (socket.write(`${line}\n`), next()), isClosed: () => closed };
}

const uuid = '3f2b6a52-8f5e-4a63-9d5b-0a1d2c3e4f50';

test('the device of a connection is its first line, gets no reply and goes with its messages; said later it is refused, and a connection that says none is local', async () => {
  const seen: unknown[] = [];
  await open({ send: ({ device }) => (seen.push(device), {}) });
  const device = { event: 'device', name: 'iphone-13', os: 'iOS' };
  const send = (id: number) => JSON.stringify({ id, cmd: 'send', sessionId: uuid, text: 'hi' });
  const [remote, local] = [await client(), await client()];
  remote.socket.write(`${JSON.stringify(device)}\n`);
  expect(await remote.ask(send(1))).toEqual({ id: 1, ok: true, data: {} });
  expect(await remote.ask(JSON.stringify({ ...device, name: 'another' }))).toMatchObject({ ok: false, code: 'request.invalid' });
  await remote.ask(send(2));
  await local.ask(send(3));
  expect(await local.ask(JSON.stringify(device))).toMatchObject({ ok: false, code: 'request.invalid' });
  await local.ask(send(4));
  expect(seen).toEqual([device, device, undefined, undefined]);
});

test('the socket is 0600, and a client gets a hello and the empty list', async () => {
  await open();
  expect(statSync(join(dir, 'sessions.sock')).mode & 0o777).toBe(0o600);
  const c = await client();
  expect(c.hello).toMatchObject({ event: 'hello', protocol: 3, pid: process.pid, startedAt: 1234 });
  expect(c.hello).not.toHaveProperty('capabilities');
  expect(typeof c.hello.version).toBe('string');
  expect(await c.ask('{"id":1,"cmd":"list"}')).toEqual({ id: 1, ok: true, data: { sessions: [] } });
});

test('the list says which session created each session and what each child of a session is, as its summary has them', async () => {
  const children = [{ id: 'c1', agent: 'codex', harness: 'codex', state: 'idle', title: 'Review the plan', level: 1, needsPerson: false, lastOutcome: 'error' }];
  await open({ list: () => ({ sessions: [{ id: 's1', createdBySessionId: 'me', children } as any, { id: 'me', createdBySessionId: null, children: [] } as any] }) });
  const c = await client();
  expect(await c.ask('{"id":1,"cmd":"list"}')).toEqual({ id: 1, ok: true, data: { sessions: [{ id: 's1', createdBySessionId: 'me', children }, { id: 'me', createdBySessionId: null, children: [] }] } });
});

test.each([
  ['an empty message', `{"id":6,"cmd":"send","sessionId":"${uuid}","text":""}`, 6],
  ['send with a non-boolean steer string', `{"id":7,"cmd":"send","sessionId":"${uuid}","text":"hi","steer":"true"}`, 7],
  ['send with a non-boolean steer number', `{"id":8,"cmd":"send","sessionId":"${uuid}","text":"hi","steer":1}`, 8],
  ['send with a null steer', `{"id":9,"cmd":"send","sessionId":"${uuid}","text":"hi","steer":null}`, 9],
  ['events with before 0', `{"id":52,"cmd":"events","sessionId":"${uuid}","limit":10,"before":0}`, 52],
  ['events with a negative streamed length', `{"id":53,"cmd":"events","sessionId":"${uuid}","limit":10,"streamed":{"id":3,"length":-1}}`, 53],
  ['events with a streamed that carries more than its id and length', `{"id":54,"cmd":"events","sessionId":"${uuid}","limit":10,"streamed":{"id":3,"length":1,"text":"x"}}`, 54],
  ['events with more than 32 kinds', `{"id":55,"cmd":"events","sessionId":"${uuid}","limit":10,"kinds":[${Array.from({ length: 33 }, (_, i) => `"k${i}"`).join(',')}]}`, 55],
  ['a bad id', '{"id":-1,"cmd":"list"}', null],
])('%s is "invalid request", with the id only when it is valid', async (_name, line, id) => {
  await open();
  const c = await client();
  expect(await c.ask(line)).toEqual({ id, ok: false, error: 'invalid request', code: 'request.invalid', params: {} });
  expect(await c.ask('{"id":9,"cmd":"list"}')).toMatchObject({ id: 9, ok: true });
});

test('a file goes up over the socket in chunks, with a refusal in words and a code, and a connection that closes takes its unfinished uploads', async () => {
  await open();
  const pending = sessionsPlacesOf(home()).pending;
  const c = await client();
  const begun = await c.ask('{"id":1,"cmd":"beginAttachment","name":"a b.txt","size":6}');
  expect(begun).toMatchObject({ id: 1, ok: true });
  const attachment: string = begun.data.attachment;
  expect(await c.ask(`{"id":2,"cmd":"putAttachmentChunk","attachment":"${attachment}","offset":3,"data":"ZGVm"}`)).toMatchObject({ id: 2, ok: false, code: 'attachment.outOfOrder', params: { expected: 0 } });
  expect(await c.ask(`{"id":3,"cmd":"putAttachmentChunk","attachment":"${attachment}","offset":0,"data":"YWJj"}`)).toEqual({ id: 3, ok: true, data: { received: 3 } });
  expect(await c.ask(`{"id":4,"cmd":"putAttachmentChunk","attachment":"${attachment}","offset":3,"data":"ZGVm"}`)).toEqual({ id: 4, ok: true, data: { received: 6 } });
  const done = await c.ask(`{"id":5,"cmd":"finishAttachment","attachment":"${attachment}"}`);
  expect(done).toEqual({ id: 5, ok: true, data: { path: join(pending, attachment, 'a b.txt') } });
  expect(readFileSync(done.data.path, 'utf8')).toBe('abcdef');
  const half = (await c.ask('{"id":6,"cmd":"beginAttachment","name":"half.txt","size":6}')).data.attachment;
  expect(readdirSync(pending).sort()).toEqual([attachment, `${half}.part`].sort());
  c.socket.destroy();
  await vi.waitFor(() => expect(readdirSync(pending)).toEqual([attachment]));
  // a whole upload is taken back by another connection, by its id
  const d = await client();
  expect(await d.ask(`{"id":1,"cmd":"discardAttachment","attachment":"${attachment}"}`)).toEqual({ id: 1, ok: true, data: {} });
  expect(readdirSync(pending)).toEqual([]);
});

test('events takes a time interval and kinds and passes them on; an empty list of kinds is a request that is not valid', async () => {
  await open();
  const c = await client();
  expect(await c.ask(`{"id":1,"cmd":"events","sessionId":"${uuid}","limit":10,"since":5,"until":9,"kinds":["user"]}`)).toEqual({ id: 1, ok: true, data: { after: 0, since: 5, until: 9, kinds: ['user'] } });
  expect(await c.ask(`{"id":2,"cmd":"events","sessionId":"${uuid}","limit":10,"kinds":[]}`)).toMatchObject({ id: 2, ok: false });
});

test('events passes on the summary revision and the streamed message the client has, and the page it reads back from', async () => {
  await open();
  const c = await client();
  expect(await c.ask(`{"id":1,"cmd":"events","sessionId":"${uuid}","limit":10,"summary":"s7","streamed":{"id":3,"length":120}}`)).toEqual({ id: 1, ok: true, data: { after: 0, summary: 's7', streamed: { id: 3, length: 120 } } });
  expect(await c.ask(`{"id":2,"cmd":"events","sessionId":"${uuid}","limit":10,"before":"end"}`)).toEqual({ id: 2, ok: true, data: { after: 0, before: 'end' } });
  expect(await c.ask(`{"id":3,"cmd":"events","sessionId":"${uuid}","limit":10,"before":40}`)).toEqual({ id: 3, ok: true, data: { after: 0, before: 40 } });
});

test('usage passes its filters on, and an override reaches the controls with the words of a refusal', async () => {
  await open();
  const c = await client();
  expect(await c.ask('{"id":1,"cmd":"usage"}')).toEqual({ id: 1, ok: true, data: { args: {} } });
  expect(await c.ask('{"id":2,"cmd":"usage","refresh":true,"days":7,"provider":"local","source":"chat","search":" opus ","account":"claude-work"}')).toEqual({ id: 2, ok: true, data: { args: { refresh: true, days: 7, provider: 'local', source: 'chat', search: 'opus', account: 'claude-work' } } });
  expect(await c.ask('{"id":3,"cmd":"usageOverride","model":"qwen","action":"local"}')).toEqual({ id: 3, ok: true, data: { args: { model: 'qwen', action: 'local' } } });
  expect(await c.ask('{"id":4,"cmd":"usageOverride","model":"qwen","action":"alias","aliasTo":"gpt-5"}')).toMatchObject({ ok: true, data: { args: { aliasTo: 'gpt-5' } } });
  expect(await c.ask('{"id":5,"cmd":"usageOverride","model":"qwen","action":"custom","inputPerMillionUsd":0,"outputPerMillionUsd":2.5,"cacheWritePerMillionUsd":1}')).toMatchObject({ ok: true, data: { args: { inputPerMillionUsd: 0, outputPerMillionUsd: 2.5, cacheWritePerMillionUsd: 1 } } });
  expect(await c.ask('{"id":6,"cmd":"usageOverride","model":"refused","action":"clear"}')).toEqual({ id: 6, ok: false, error: 'That price cannot be saved', code: 'usage.priceInvalid', params: { model: 'refused' } });
});

test('the explorer requests name a session and a relative path, strict, and a refusal reaches the client with its code', async () => {
  await open();
  const c = await client();
  expect(await c.ask(`{"id":1,"cmd":"sessionRoot","sessionId":"${uuid}"}`)).toEqual({ id: 1, ok: true, data: { args: { sessionId: uuid } } });
  expect(await c.ask(`{"id":2,"cmd":"sessionFolder","sessionId":"${uuid}","path":""}`)).toEqual({ id: 2, ok: true, data: { args: { sessionId: uuid, path: '' } } });
  expect(await c.ask(`{"id":3,"cmd":"sessionFolder","sessionId":"${uuid}","path":"src","generated":true}`)).toEqual({ id: 3, ok: true, data: { args: { sessionId: uuid, path: 'src', generated: true } } });
  expect(await c.ask(`{"id":4,"cmd":"sessionFolder","sessionId":"${uuid}","path":".."}`)).toMatchObject({ id: 4, ok: false, code: 'files.climbs' });
  expect(await c.ask(`{"id":6,"cmd":"sessionChanges","sessionId":"${uuid}"}`)).toEqual({ id: 6, ok: true, data: { args: { sessionId: uuid } } });
  expect(await c.ask('{"id":7,"cmd":"sessionChanges","sessionId":"00000000-0000-4000-8000-000000000000"}')).toMatchObject({ id: 7, ok: false, code: 'files.notTracked' });
  expect(await c.ask(`{"id":8,"cmd":"sessionFile","sessionId":"${uuid}","path":"a"}`)).toEqual({ id: 8, ok: true, data: { args: { sessionId: uuid, path: 'a' } } });
  expect(await c.ask(`{"id":9,"cmd":"sessionFile","sessionId":"${uuid}","path":".env","secret":true}`)).toEqual({ id: 9, ok: true, data: { args: { sessionId: uuid, path: '.env', secret: true } } });
  expect(await c.ask(`{"id":21,"cmd":"sessionFile","sessionId":"${uuid}","path":"a.png","attachment":"${uuid}"}`)).toEqual({ id: 21, ok: true, data: { args: { sessionId: uuid, path: 'a.png', attachment: uuid } } });
  expect(await c.ask(`{"id":22,"cmd":"sessionFile","sessionId":"${uuid}","path":"a.png","attachment":"../${uuid}"}`)).toMatchObject({ id: 22, ok: false, code: 'request.invalid' });
  expect(await c.ask(`{"id":9,"cmd":"sessionPage","sessionId":"${uuid}","page":"${uuid}"}`)).toEqual({ id: 9, ok: true, data: { args: { sessionId: uuid, page: uuid } } });
  expect(await c.ask(`{"id":9,"cmd":"sessionPage","sessionId":"${uuid}","page":"../x"}`)).toMatchObject({ ok: false, code: 'request.invalid' });
  expect(await c.ask(`{"id":10,"cmd":"sessionFile","sessionId":"${uuid}","path":".."}`)).toMatchObject({ id: 10, ok: false, code: 'files.climbs' });
  expect(await c.ask(`{"id":11,"cmd":"sessionDiff","sessionId":"${uuid}","path":"a"}`)).toEqual({ id: 11, ok: true, data: { args: { sessionId: uuid, path: 'a' } } });
  expect(await c.ask(`{"id":12,"cmd":"sessionDiff","sessionId":"${uuid}","path":".env","secret":true}`)).toEqual({ id: 12, ok: true, data: { args: { sessionId: uuid, path: '.env', secret: true } } });
  expect(await c.ask(`{"id":13,"cmd":"sessionDiff","sessionId":"${uuid}","path":".."}`)).toMatchObject({ id: 13, ok: false, code: 'files.climbs' });
  expect(await c.ask(`{"id":14,"cmd":"sessionDiff","sessionId":"${uuid}","path":"unread"}`)).toMatchObject({ id: 14, ok: false, code: 'files.diffFailed' });
  // a name may be absolute or under `~`, as the agent wrote it
  expect(await c.ask(`{"id":17,"cmd":"sessionLinks","sessionId":"${uuid}","names":["src/a.ts:42","/etc/hosts","~/notes.md","../x"]}`)).toEqual({ id: 17, ok: true, data: { args: { sessionId: uuid, names: ['src/a.ts:42', '/etc/hosts', '~/notes.md', '../x'] } } });
  expect(await c.ask(`{"id":16,"cmd":"sessionLinks","sessionId":"00000000-0000-4000-8000-000000000000","names":["a"]}`)).toMatchObject({ id: 16, ok: false, code: 'session.unknown' });
  // what is typed: words of at most 256 characters
  expect(await c.ask(`{"id":18,"cmd":"sessionSearch","sessionId":"${uuid}","query":"src sess"}`)).toEqual({ id: 18, ok: true, data: { args: { sessionId: uuid, query: 'src sess' } } });
  expect(await c.ask(`{"id":19,"cmd":"sessionSearch","sessionId":"00000000-0000-4000-8000-000000000000","query":"a"}`)).toMatchObject({ id: 19, ok: false, code: 'session.unknown' });
  expect(await c.ask(`{"id":20,"cmd":"sessionSearch","sessionId":"${uuid}","query":"${'x'.repeat(256)}"}`)).toMatchObject({ id: 20, ok: true });
  const names200 = JSON.stringify(Array.from({ length: 200 }, (_, i) => `f${i}.ts`));
  expect(await c.ask(`{"id":15,"cmd":"sessionLinks","sessionId":"${uuid}","names":${names200}}`)).toMatchObject({ id: 15, ok: true });
  const invalid = { ok: false, error: 'invalid request', code: 'request.invalid', params: {} };
  const names201 = JSON.stringify(Array.from({ length: 201 }, (_, i) => `f${i}.ts`));
  for (const fields of [`"cmd":"sessionSearch","sessionId":"${uuid}"`, `"cmd":"sessionSearch","query":"a"`, `"cmd":"sessionSearch","sessionId":"${uuid}","query":""`, `"cmd":"sessionSearch","sessionId":"${uuid}","query":1`, `"cmd":"sessionSearch","sessionId":"${uuid}","query":"a\\u0000b"`, `"cmd":"sessionSearch","sessionId":"${uuid}","query":"${'x'.repeat(257)}"`, `"cmd":"sessionSearch","sessionId":"${uuid}","query":"a","path":""`, `"cmd":"sessionSearch","sessionId":"${uuid}","query":"a","generated":true`, `"cmd":"sessionDiff","sessionId":"${uuid}"`, `"cmd":"sessionDiff","sessionId":"${uuid}","path":"a","secret":1`, `"cmd":"sessionDiff","sessionId":"${uuid}","path":"a","generated":true`, `"cmd":"sessionDiff","sessionId":"${uuid}","path":"a\\u0000b"`, `"cmd":"sessionDiff","sessionId":"${uuid}","path":"${'x'.repeat(4097)}"`, `"cmd":"sessionLinks","sessionId":"${uuid}","names":${names201}`, `"cmd":"sessionLinks","sessionId":"${uuid}","names":[]`, `"cmd":"sessionLinks","sessionId":"${uuid}"`, `"cmd":"sessionLinks","names":["a"]`, `"cmd":"sessionLinks","sessionId":"${uuid}","names":"a"`, `"cmd":"sessionLinks","sessionId":"${uuid}","names":[1]`, `"cmd":"sessionLinks","sessionId":"${uuid}","names":["a\\u0000b"]`, `"cmd":"sessionLinks","sessionId":"${uuid}","names":["${'x'.repeat(4097)}"]`, `"cmd":"sessionLinks","sessionId":"${uuid}","names":["a"],"path":""`, '"cmd":"sessionChanges"', `"cmd":"sessionChanges","sessionId":"${uuid}","path":""`, '"cmd":"sessionRoot"', '"cmd":"sessionRoot","sessionId":"../x"', `"cmd":"sessionRoot","sessionId":"${uuid}","path":""`, `"cmd":"sessionFolder","sessionId":"${uuid}"`, `"cmd":"sessionFolder","sessionId":"${uuid}","path":"a\\u0000b"`, `"cmd":"sessionFolder","sessionId":"${uuid}","path":"${'x'.repeat(4097)}"`, `"cmd":"sessionFolder","sessionId":"${uuid}","path":"","generated":1`, `"cmd":"sessionFile","sessionId":"${uuid}"`, `"cmd":"sessionFile","sessionId":"${uuid}","path":"a","secret":1`, `"cmd":"sessionFile","sessionId":"${uuid}","path":"a","generated":true`, `"cmd":"sessionFile","sessionId":"${uuid}","path":"a\\u0000b"`]) {
    expect(await c.ask(`{"id":5,${fields}}`)).toEqual({ id: 5, ...invalid });
  }
});

test('stopTask passes the session and the task on', async () => {
  await open();
  const c = await client();
  expect(await c.ask(`{"id":1,"cmd":"stopTask","sessionId":"${uuid}","taskId":"af0d8b127fea03930"}`)).toEqual({ id: 1, ok: true, data: { sessionId: uuid, taskId: 'af0d8b127fea03930' } });
});

test('answer takes the answers to a question approval: at most four, text only', async () => {
  await open();
  const c = await client();
  const base = `{"id":1,"cmd":"answer","sessionId":"${uuid}","approvalId":"a","choiceId":"allow"`;
  expect(await c.ask(`${base},"answers":{"Which?":"A"}}`)).toMatchObject({ ok: true, data: { approvalId: 'a', choiceId: 'allow' } });
  expect(await c.ask(`${base},"answers":{"Which?":1}}`)).toMatchObject({ ok: false });
  expect(await c.ask(`${base},"answers":{"1":"a","2":"a","3":"a","4":"a","5":"a"}}`)).toMatchObject({ ok: false });
});

test('agentOptions takes the name of an agent and nothing else', async () => {
  await open();
  const c = await client();
  expect(await c.ask('{"id":1,"cmd":"agentOptions","agent":"claude"}')).toEqual({ id: 1, ok: true, data: { agent: 'claude' } });
  expect(await c.ask('{"id":2,"cmd":"agentOptions"}')).toEqual({ id: 2, ok: false, error: 'invalid request', code: 'request.invalid', params: {} });
  expect(await c.ask('{"id":3,"cmd":"agentOptions","agent":""}')).toEqual({ id: 3, ok: false, error: 'invalid request', code: 'request.invalid', params: {} });
  expect(await c.ask('{"id":4,"cmd":"agentOptions","agent":"claude","folder":"/"}')).toEqual({ id: 4, ok: false, error: 'invalid request', code: 'request.invalid', params: {} });
});

test('setOption is a strict request with a session, an option and a value', async () => {
  await open();
  const c = await client();
  expect(await c.ask(`{"id":1,"cmd":"setOption","sessionId":"${uuid}","option":"model","value":"haiku"}`)).toEqual({ id: 1, ok: true, data: { option: 'model', value: 'haiku' } });
  expect(await c.ask(`{"id":2,"cmd":"setOption","sessionId":"${uuid}","option":"model"}`)).toEqual({ id: 2, ok: false, error: 'invalid request', code: 'request.invalid', params: {} });
});

test('archive takes a session and a boolean, delete a session, both strict', async () => {
  await open();
  const c = await client();
  expect(await c.ask(`{"id":1,"cmd":"archive","sessionId":"${uuid}","archived":true}`)).toEqual({ id: 1, ok: true, data: { archived: true } });
  expect(await c.ask(`{"id":2,"cmd":"archive","sessionId":"${uuid}"}`)).toEqual({ id: 2, ok: false, error: 'invalid request', code: 'request.invalid', params: {} });
  expect(await c.ask(`{"id":3,"cmd":"delete","sessionId":"${uuid}"}`)).toEqual({ id: 3, ok: true, data: {} });
  expect(await c.ask(`{"id":4,"cmd":"delete","sessionId":"${uuid}","archived":true}`)).toEqual({ id: 4, ok: false, error: 'invalid request', code: 'request.invalid', params: {} });
});

test('pin, snooze and seen take a session and one typed field each, strict, and their requests and a list carrying the marks are the golden file', async () => {
  const invalid = { ok: false, error: 'invalid request', code: 'request.invalid', params: {} };
  const row = (id: string, marks: object) => ({ id, agent: 'claude', harness: 'claude', folder: '/Users/dev/carrier', workspace: { kind: 'folder' }, title: 'Add a retry', state: 'idle', createdAt: 1792000000000, lastActiveAt: 1792003600000, archived: false, live: false, children: [], providers: ['claude'], ...marks });
  const list = { sessions: [row(uuid, { pinned: true, snoozedUntil: 1792090000000, seenAt: 1792003700000 }), row('8a2e4b6d-1c3f-4d57-8e9a-0b1c2d3e4f02', { pinned: false, snoozedUntil: null, seenAt: null })] };
  await open({ list: () => list });
  const c = await client();
  const requests = [
    { cmd: 'pin', sessionId: uuid, pinned: true },
    { cmd: 'snooze', sessionId: uuid, until: 1792090000000 },
    { cmd: 'snooze', sessionId: uuid, until: null },
    { cmd: 'seen', sessionId: uuid, at: 1792003700000 },
  ];
  for (const request of requests) expect(await c.ask(JSON.stringify({ id: 1, ...request })), JSON.stringify(request)).toEqual({ id: 1, ok: true, data: {} });
  for (const fields of ['"cmd":"pin","sessionId":"UUID"', '"cmd":"pin","sessionId":"UUID","pinned":"yes"', '"cmd":"pin","sessionId":"../x","pinned":true', '"cmd":"pin","sessionId":"UUID","pinned":true,"until":1',
    '"cmd":"snooze","sessionId":"UUID"', '"cmd":"snooze","sessionId":"UUID","until":"soon"', '"cmd":"snooze","sessionId":"UUID","until":-1', '"cmd":"snooze","sessionId":"UUID","until":1.5',
    '"cmd":"seen","sessionId":"UUID"', '"cmd":"seen","sessionId":"UUID","at":null', '"cmd":"seen","sessionId":"UUID","at":"now"', '"cmd":"seen","sessionId":"UUID","at":-1']) {
    expect(await c.ask(`{"id":2,${fields.replace('UUID', uuid)}}`), fields).toEqual({ id: 2, ...invalid });
  }
  const { id, ...reply } = await c.ask('{"id":3,"cmd":"list"}');
  // what the app decodes (apple/Tests/CarrierCoreTests/Connection/SessionMarksTests.swift); UPDATE_FIXTURES=1 rewrites it
  const json = `${JSON.stringify({ requests, reply }, null, 2)}\n`;
  const file = fileURLToPath(new URL('../../apple/Tests/Fixtures/chat-session-marks.json', import.meta.url));
  if (process.env.UPDATE_FIXTURES === '1') writeFileSync(file, json);
  expect(json).toBe(readFileSync(file, 'utf8'));
  expect(id).toBe(3);
});

test('fork takes a session and the id of an event, strict, and a refusal reaches the client with its code', async () => {
  await open();
  const c = await client();
  expect(await c.ask(`{"id":1,"cmd":"fork","sessionId":"${uuid}","eventId":7}`)).toEqual({ id: 1, ok: true, data: { session: { forkedFrom: { id: uuid }, forkedAt: 7 } } });
  expect(await c.ask(`{"id":2,"cmd":"fork","sessionId":"${uuid}","eventId":9}`)).toEqual({ id: 2, ok: false, error: 'This session cannot be forked at that turn', code: 'session.fork.notForkable', params: {} });
  const invalid = { ok: false, error: 'invalid request', code: 'request.invalid', params: {} };
  for (const fields of ['"sessionId":"UUID"', '"eventId":7', '"sessionId":"UUID","eventId":0', '"sessionId":"UUID","eventId":1.5', '"sessionId":"UUID","eventId":"7"', '"sessionId":"../x","eventId":7', '"sessionId":"UUID","eventId":7,"agent":"codex"']) {
    expect(await c.ask(`{"id":3,"cmd":"fork",${fields.replace('UUID', uuid)}}`), fields).toEqual({ id: 3, ...invalid });
  }
});

test('rename takes a session and a title, strict', async () => {
  await open();
  const c = await client();
  expect(await c.ask(`{"id":1,"cmd":"rename","sessionId":"${uuid}","title":"New name"}`)).toEqual({ id: 1, ok: true, data: { title: 'New name' } });
  expect(await c.ask(`{"id":2,"cmd":"rename","sessionId":"${uuid}"}`)).toEqual({ id: 2, ok: false, error: 'invalid request', code: 'request.invalid', params: {} });
  expect(await c.ask(`{"id":3,"cmd":"rename","sessionId":"${uuid}","title":"x","archived":true}`)).toEqual({ id: 3, ok: false, error: 'invalid request', code: 'request.invalid', params: {} });
});

test('regenerateTitle takes a session id, strict, and a refusal reaches the client in its words', async () => {
  await open();
  const c = await client();
  expect(await c.ask(`{"id":1,"cmd":"regenerateTitle","sessionId":"${uuid}"}`)).toEqual({ id: 1, ok: true, data: { title: 'A generated title' } });
  expect(await c.ask('{"id":2,"cmd":"regenerateTitle","sessionId":"00000000-0000-4000-8000-000000000000"}')).toEqual({ id: 2, ok: false, error: 'Could not write a title: no text generator is chosen; choose one in Providers', code: 'title.noGenerator', params: {} });
  expect(await c.ask('{"id":3,"cmd":"regenerateTitle"}')).toEqual({ id: 3, ok: false, error: 'invalid request', code: 'request.invalid', params: {} });
  expect(await c.ask('{"id":4,"cmd":"regenerateTitle","sessionId":"../x"}')).toEqual({ id: 4, ok: false, error: 'invalid request', code: 'request.invalid', params: {} });
  expect(await c.ask(`{"id":5,"cmd":"regenerateTitle","sessionId":"${uuid}","title":"x"}`)).toEqual({ id: 5, ok: false, error: 'invalid request', code: 'request.invalid', params: {} });
});

test('regenerateTitles takes no fields, answers how many it started, and a refusal reaches the client in its words', async () => {
  await open();
  const c = await client();
  expect(await c.ask('{"id":1,"cmd":"regenerateTitles"}')).toEqual({ id: 1, ok: true, data: { started: 3 } });
  expect(await c.ask(`{"id":2,"cmd":"regenerateTitles","sessionId":"${uuid}"}`)).toEqual({ id: 2, ok: false, error: 'invalid request', code: 'request.invalid', params: {} });
  refuseBulkTitles = true;
  expect(await c.ask('{"id":3,"cmd":"regenerateTitles"}')).toEqual({ id: 3, ok: false, error: 'Could not write titles: no text generator is chosen; choose one in Providers', code: 'title.noGenerator', params: {} });
});

test('deletePreview takes one to 500 session ids and nothing else', async () => {
  await open();
  const c = await client();
  expect(await c.ask(`{"id":1,"cmd":"deletePreview","sessionIds":["${uuid}"]}`)).toEqual({ id: 1, ok: true, data: { sessionIds: [uuid] } });
  expect(await c.ask(`{"id":2,"cmd":"deletePreview","sessionIds":${JSON.stringify(Array(500).fill(uuid))}}`)).toMatchObject({ id: 2, ok: true });
  expect(await c.ask(`{"id":3,"cmd":"deletePreview","sessionIds":${JSON.stringify(Array(501).fill(uuid))}}`)).toEqual({ id: 3, ok: false, error: 'invalid request', code: 'request.invalid', params: {} });
  expect(await c.ask('{"id":4,"cmd":"deletePreview","sessionIds":[]}')).toEqual({ id: 4, ok: false, error: 'invalid request', code: 'request.invalid', params: {} });
  expect(await c.ask('{"id":5,"cmd":"deletePreview","sessionIds":["../x"]}')).toEqual({ id: 5, ok: false, error: 'invalid request', code: 'request.invalid', params: {} });
  expect(await c.ask('{"id":6,"cmd":"deletePreview"}')).toEqual({ id: 6, ok: false, error: 'invalid request', code: 'request.invalid', params: {} });
  expect(await c.ask(`{"id":7,"cmd":"deletePreview","sessionIds":["${uuid}"],"force":true}`)).toEqual({ id: 7, ok: false, error: 'invalid request', code: 'request.invalid', params: {} });
});

test('workspace takes a folder and nothing else', async () => {
  await open();
  const c = await client();
  expect(await c.ask('{"id":1,"cmd":"workspace","folder":"/some/where"}')).toEqual({ id: 1, ok: true, data: { folder: '/some/where' } });
  expect(await c.ask('{"id":2,"cmd":"workspace"}')).toEqual({ id: 2, ok: false, error: 'invalid request', code: 'request.invalid', params: {} });
  expect(await c.ask('{"id":3,"cmd":"workspace","folder":""}')).toEqual({ id: 3, ok: false, error: 'invalid request', code: 'request.invalid', params: {} });
  expect(await c.ask('{"id":4,"cmd":"workspace","folder":"/x","fetch":true}')).toEqual({ id: 4, ok: false, error: 'invalid request', code: 'request.invalid', params: {} });
});

test('fetch takes a folder and an optional boolean ifStale, and nothing else', async () => {
  await open();
  const c = await client();
  expect(await c.ask('{"id":1,"cmd":"fetch","folder":"/some/where"}')).toEqual({ id: 1, ok: true, data: { folder: '/some/where', fetched: true } });
  expect(await c.ask('{"id":2,"cmd":"fetch"}')).toEqual({ id: 2, ok: false, error: 'invalid request', code: 'request.invalid', params: {} });
  expect(await c.ask('{"id":3,"cmd":"fetch","folder":""}')).toEqual({ id: 3, ok: false, error: 'invalid request', code: 'request.invalid', params: {} });
  expect(await c.ask('{"id":4,"cmd":"fetch","folder":"/x","prune":false}')).toEqual({ id: 4, ok: false, error: 'invalid request', code: 'request.invalid', params: {} });
  for (const ifStale of [true, false]) expect(await c.ask(`{"id":5,"cmd":"fetch","folder":"/x","ifStale":${ifStale}}`)).toMatchObject({ ok: true });
  for (const ifStale of ['"true"', '1', 'null', '{}']) expect(await c.ask(`{"id":6,"cmd":"fetch","folder":"/x","ifStale":${ifStale}}`)).toEqual({ id: 6, ok: false, error: 'invalid request', code: 'request.invalid', params: {} });
});

test('suggestName takes a folder, checkName a folder and a name, and nothing else', async () => {
  await open();
  const c = await client();
  expect(await c.ask('{"id":1,"cmd":"suggestName","folder":"/some/where"}')).toEqual({ id: 1, ok: true, data: { name: 'named-in-/some/where' } });
  expect(await c.ask('{"id":2,"cmd":"suggestName"}')).toEqual({ id: 2, ok: false, error: 'invalid request', code: 'request.invalid', params: {} });
  expect(await c.ask('{"id":3,"cmd":"suggestName","folder":"/x","name":"a"}')).toEqual({ id: 3, ok: false, error: 'invalid request', code: 'request.invalid', params: {} });
  expect(await c.ask('{"id":4,"cmd":"checkName","folder":"/x","name":"a-b"}')).toEqual({ id: 4, ok: true, data: { valid: true, free: true, name: 'a-b' } });
  expect(await c.ask('{"id":5,"cmd":"checkName","folder":"/x"}')).toEqual({ id: 5, ok: false, error: 'invalid request', code: 'request.invalid', params: {} });
  expect(await c.ask('{"id":6,"cmd":"checkName","name":"a"}')).toEqual({ id: 6, ok: false, error: 'invalid request', code: 'request.invalid', params: {} });
  expect(await c.ask('{"id":7,"cmd":"checkName","folder":"","name":"a"}')).toEqual({ id: 7, ok: false, error: 'invalid request', code: 'request.invalid', params: {} });
  expect(await c.ask('{"id":8,"cmd":"checkName","folder":"/x","name":1}')).toEqual({ id: 8, ok: false, error: 'invalid request', code: 'request.invalid', params: {} });
  expect(await c.ask('{"id":9,"cmd":"checkName","folder":"/x","name":"a","force":true}')).toEqual({ id: 9, ok: false, error: 'invalid request', code: 'request.invalid', params: {} });
});

test('the projects requests: a clone starts and answers at once, the clones in flight are listed, a failed one is dismissed', async () => {
  await open();
  const c = await client();
  expect(await c.ask('{"id":1,"cmd":"cloneProject","repo":"acme/app"}')).toEqual({ id: 1, ok: true, data: { repo: 'acme/app', folder: '/projects/acme/app', state: 'cloning' } });
  expect(await c.ask('{"id":2,"cmd":"cloneProject","repo":"acme/app","parent":"/work"}')).toMatchObject({ ok: true, data: { folder: '/work/acme/app' } });
  expect(await c.ask('{"id":4,"cmd":"cloneProject","repo":"acme/known"}')).toEqual({ id: 4, ok: true, data: { repo: 'acme/known', folder: '/work/known', state: 'alreadyProject' } });
  expect(await c.ask('{"id":3,"cmd":"cloneProject","repo":"acme/missing"}')).toEqual({ id: 3, ok: false, error: 'acme/missing is already a project', code: 'project.exists', params: { repo: 'acme/missing' } });
  expect(await c.ask('{"id":4,"cmd":"listProjectClones"}')).toEqual({ id: 4, ok: true, data: { clones: [{ repo: 'acme/app', folder: '/projects/acme/app', state: 'cloning', progress: 'Receiving objects: 45%' }] } });
  expect(await c.ask('{"id":5,"cmd":"dismissClone","repo":"acme/app"}')).toEqual({ id: 5, ok: true, data: { clones: [] } });
  const bad = [
    '{"id":10,"cmd":"cloneProject"}',
    '{"id":11,"cmd":"cloneProject","repo":"../x"}',
    '{"id":12,"cmd":"cloneProject","repo":"a/b","parent":""}',
    '{"id":13,"cmd":"cloneProject","repo":"a/b","force":true}',
    '{"id":14,"cmd":"listProjectClones","repo":"a/b"}',
    '{"id":15,"cmd":"dismissClone"}',
    '{"id":16,"cmd":"dismissClone","repo":"a/b/c"}',
  ];
  for (const line of bad) expect(await c.ask(line)).toMatchObject({ ok: false, error: 'invalid request', code: 'request.invalid', params: {} });
});

test('listProjectWorktrees takes one to a hundred folders and nothing else, and answers each in the order asked, a refused one with its error beside the others', async () => {
  await open();
  const c = await client();
  const worktrees = [{ path: '/home/sessions/worktrees/acme/app/kerrigan', kind: 'session', branch: 'carrier/kerrigan', session: null, lastActiveAt: 1000, activity: null, integration: 'pushed', pullRequest: null }];
  expect(await c.ask('{"id":1,"cmd":"listProjectWorktrees","folders":["/work/app","/gone","/work/b"]}')).toEqual({
    id: 1,
    ok: true,
    data: {
      projects: [
        { folder: '/work/app', main: { path: '/work/app', branch: 'main', state: 'clean' }, worktrees },
        { folder: '/gone', error: { code: 'folder.missing', text: 'That folder does not exist', params: {} } },
        { folder: '/work/b', main: { path: '/work/b', branch: 'main', state: 'clean' }, worktrees },
      ],
    },
  });
  const many = JSON.stringify(Array.from({ length: 100 }, (_, index) => `/w/${index}`));
  expect(await c.ask(`{"id":2,"cmd":"listProjectWorktrees","folders":${many}}`)).toMatchObject({ ok: true });
  const bad = [
    '{"id":10,"cmd":"listProjectWorktrees"}',
    '{"id":11,"cmd":"listProjectWorktrees","folders":[]}',
    '{"id":12,"cmd":"listProjectWorktrees","folders":[""]}',
    '{"id":13,"cmd":"listProjectWorktrees","folders":["/a"],"force":true}',
    `{"id":14,"cmd":"listProjectWorktrees","folders":["/${'a'.repeat(4096)}"]}`,
    '{"id":15,"cmd":"listProjectWorktrees","folder":"/a"}',
    '{"id":16,"cmd":"listProjectWorktrees","folders":"/a"}',
    `{"id":17,"cmd":"listProjectWorktrees","folders":${JSON.stringify(Array.from({ length: 101 }, () => '/a'))}}`,
    '{"id":18,"cmd":"projectWorktrees","folder":"/a"}',
  ];
  for (const line of bad) expect(await c.ask(line)).toMatchObject({ ok: false, error: 'invalid request', code: 'request.invalid', params: {} });
});

test('hostInfo, listProjects and listDirectory are read-only requests; listDirectory takes one path of 1 to 4096 characters and a refusal keeps its code', async () => {
  await open();
  const c = await client();
  expect(await c.ask('{"id":1,"cmd":"hostInfo"}')).toEqual({ id: 1, ok: true, data: { home: '/home/me', projectsFolder: '/home/me/projects', carrierFolder: '/home/me/.carrier', hostname: 'box' } });
  expect(await c.ask('{"id":2,"cmd":"listProjects"}')).toMatchObject({ id: 2, ok: true, data: { projects: [{ path: '/work/app', status: 'ok', isGit: true, repo: null }] } });
  expect(await c.ask('{"id":3,"cmd":"listDirectory","path":"/work"}')).toEqual({ id: 3, ok: true, data: { path: '/work', parent: null, entries: [], truncated: false } });
  expect(await c.ask('{"id":4,"cmd":"listDirectory","path":"/gone"}')).toMatchObject({ id: 4, ok: false, error: 'That folder does not exist', code: 'folder.missing' });
  const bad = ['{"id":10,"cmd":"hostInfo","x":1}', '{"id":11,"cmd":"listProjects","all":true}', '{"id":12,"cmd":"listDirectory"}', '{"id":13,"cmd":"listDirectory","path":""}', `{"id":14,"cmd":"listDirectory","path":"/${'a'.repeat(4096)}"}`, '{"id":15,"cmd":"listDirectory","path":"/a","hidden":true}', '{"id":16,"cmd":"listDirectory","path":1}'];
  for (const line of bad) expect(await c.ask(line)).toMatchObject({ ok: false, error: 'invalid request', code: 'request.invalid', params: {} });
});

test('listProjectDisk takes one to 500 folders and a refresh of stale or now, and nothing else', async () => {
  await open();
  const c = await client();
  expect(await c.ask('{"id":1,"cmd":"listProjectDisk","folders":["/work/app"]}')).toEqual({ id: 1, ok: true, data: { projects: [{ folder: '/work/app', bytes: 2048, measuredAt: 5, parts: { '/work/app': 2048 } }], measuring: [] } });
  expect(await c.ask('{"id":2,"cmd":"listProjectDisk","folders":["/work/app"],"refresh":"now"}')).toMatchObject({ ok: true, data: { measuring: ['/work/app'] } });
  const many = JSON.stringify(Array.from({ length: 500 }, (_, index) => `/w/${index}`));
  expect(await c.ask(`{"id":3,"cmd":"listProjectDisk","folders":${many}}`)).toMatchObject({ ok: true });
  const bad = ['{"id":10,"cmd":"listProjectDisk"}', '{"id":11,"cmd":"listProjectDisk","folders":[]}', '{"id":12,"cmd":"listProjectDisk","folders":[""]}', '{"id":13,"cmd":"listProjectDisk","folders":["/a"],"refresh":"always"}', '{"id":14,"cmd":"listProjectDisk","folders":["/a"],"force":true}', `{"id":15,"cmd":"listProjectDisk","folders":${JSON.stringify(Array.from({ length: 501 }, () => '/a'))}}`, `{"id":16,"cmd":"listProjectDisk","folders":["/${'a'.repeat(4096)}"]}`, '{"id":17,"cmd":"listProjectDisk","folders":"/a"}'];
  for (const line of bad) expect(await c.ask(line)).toMatchObject({ ok: false, error: 'invalid request', code: 'request.invalid', params: {} });
});

test('the project page requests name a folder and ids, and a removal says the commit it saw; anything else is refused', async () => {
  await open();
  const c = await client();
  const sha = 'a'.repeat(40);
  const ask = async (request: Record<string, unknown>) => c.ask(JSON.stringify({ id: 1, ...request }));
  expect(await ask({ cmd: 'listProjectRefs', folder: '/work/app', scope: 'other', query: 'fix', limit: 40 })).toEqual({ id: 1, ok: true, data: { asked: { folder: '/work/app', scope: 'other', query: 'fix', limit: 40 } } });
  expect(await ask({ cmd: 'checkProjectRefs', folder: '/work/app', ids: ['main', 'b:fix/a'], refetch: true })).toEqual({ id: 1, ok: true, data: { asked: { folder: '/work/app', ids: ['main', 'b:fix/a'], refetch: true } } });
  expect(await ask({ cmd: 'findFinishedRefs', folder: '/work/app' })).toEqual({ id: 1, ok: true, data: { asked: { folder: '/work/app' } } });
  expect(await ask({ cmd: 'removeProjectRefs', folder: '/work/app', items: [{ id: 'w:/a', sha, dirty: 2, hidden: true, branch: true, origin: sha, stop: true, safeOnly: false }, { id: 'w:/open', sha }] })).toEqual({
    id: 1,
    ok: true,
    data: { results: [{ id: 'w:/a', error: null }, { id: 'w:/open', error: { code: 'worktree.sessionOpen', text: 'Its session is open', params: {} } }] },
  });
  const bad = [
    { cmd: 'listProjectRefs' },
    { cmd: 'listProjectRefs', folder: '/a', scope: 'mine' },
    { cmd: 'listProjectRefs', folder: '/a', limit: 0 },
    { cmd: 'listProjectRefs', folder: '/a', query: 'q'.repeat(201) },
    { cmd: 'checkProjectRefs', folder: '/a', ids: [] },
    { cmd: 'checkProjectRefs', folder: '/a', ids: Array(101).fill('main') },
    { cmd: 'removeProjectRefs', folder: '/a', items: [{ id: 'main' }] },
    { cmd: 'removeProjectRefs', folder: '/a', items: [{ id: 'main', sha: '--force' }] },
    { cmd: 'removeProjectRefs', folder: '/a', items: [{ id: 'main', sha, origin: 'main' }] },
    { cmd: 'removeProjectRefs', folder: '/a', items: [{ id: 'main', sha, force: true }] },
    { cmd: 'cleanProjectWorktrees' },
    { cmd: 'cleanProjectWorktrees', folder: '/a', force: true },
  ];
  for (const request of bad) expect(await ask(request)).toMatchObject({ ok: false, error: 'invalid request', code: 'request.invalid', params: {} });
});

test('deleteProjectFolder takes one path and nothing else, with no force; its refusals keep their codes and the work that stops it is a reply', async () => {
  await open();
  const c = await client();
  expect(await c.ask('{"id":1,"cmd":"deleteProjectFolder","path":"/w/mine"}')).toEqual({ id: 1, ok: true, data: { deleted: true, path: '/w/mine', removedWorktrees: [], leftWorktrees: [] } });
  expect(await c.ask('{"id":2,"cmd":"deleteProjectFolder","path":"/w/added"}')).toMatchObject({ id: 2, ok: false, code: 'project.notMadeByCarrier', params: { path: '/w/added' } });
  expect(await c.ask('{"id":3,"cmd":"deleteProjectFolder","path":"/w/busy"}')).toEqual({ id: 3, ok: true, data: { deleted: false, blockers: [{ path: '/w/busy', kind: 'main', reason: 'uncommitted' }] } });
  const bad = ['{"id":10,"cmd":"deleteProjectFolder"}', '{"id":11,"cmd":"deleteProjectFolder","path":""}', '{"id":12,"cmd":"deleteProjectFolder","path":"/a","force":true}', '{"id":13,"cmd":"deleteProjectFolder","path":3}', `{"id":14,"cmd":"deleteProjectFolder","path":"/${'a'.repeat(4096)}"}`, '{"id":15,"cmd":"deleteProjectFolder","folder":"/a"}'];
  for (const line of bad) expect(await c.ask(line)).toMatchObject({ ok: false, error: 'invalid request', code: 'request.invalid', params: {} });
});

const planOf = (extra: object = {}, workspace: object = { kind: 'folder', folder: '/work' }) => JSON.stringify({ id: 1, cmd: 'open', plan: { workspace, agent: 'claude', text: 'hi', ...extra } });

test('open takes a plan, strictly: what it refuses and what it accepts', async () => {
  await open();
  const c = await client();
  expect(await c.ask(planOf())).toEqual({ id: 1, ok: true, data: { session: { agent: 'claude', state: 'preparing' } } });
  for (const branch of ['main', 'feat/x']) expect(await c.ask(planOf({ branch }))).toMatchObject({ ok: true });
  expect(await c.ask(planOf({ options: { model: 'haiku' }, worktree: { name: 'mine' } }))).toMatchObject({ ok: true });
  for (const startFrom of ['remote', 'local']) expect(await c.ask(planOf({ branch: 'main', worktree: { startFrom } }))).toMatchObject({ ok: true });
  expect(await c.ask(planOf({}, { kind: 'repo', repo: 'AshuLab/carrier' }))).toMatchObject({ ok: true });
  expect(await c.ask(planOf({}, { kind: 'project', name: 'my-app' }))).toMatchObject({ ok: true });
  const bad: [string, string][] = [
    ['an empty text', planOf({ text: '' })],
    ['a branch with a leading dash', planOf({ branch: '-x' })],
    ['a branch with a space', planOf({ branch: 'a b' })],
    ['an empty branch', planOf({ branch: '' })],
    ['a repo that climbs', planOf({}, { kind: 'repo', repo: 'a/../b' })],
    ['an empty repo', planOf({}, { kind: 'repo', repo: '' })],
    ['a project with a branch', planOf({ branch: 'main' }, { kind: 'project', name: 'my-app' })],
    ['a project with a worktree', planOf({ worktree: {} }, { kind: 'project', name: 'my-app' })],
    ['a worktree start that is neither remote nor local', planOf({ branch: 'main', worktree: { startFrom: 'origin' } })],
    ['a worktree start that is not a text', planOf({ branch: 'main', worktree: { startFrom: true } })],
    ['an unknown workspace kind', planOf({}, { kind: 'url', url: 'x' })],
    ['an extra field of the plan', planOf({ force: true })],
    ['a plan together with a folder', JSON.stringify({ id: 1, cmd: 'open', folder: '/work', plan: { workspace: { kind: 'folder', folder: '/work' }, agent: 'claude', text: 'hi' } })],
    ['a plan together with an agent', JSON.stringify({ id: 1, cmd: 'open', agent: 'claude', plan: { workspace: { kind: 'folder', folder: '/work' }, agent: 'claude', text: 'hi' } })],
  ];
  for (const [what, line] of bad) expect(await c.ask(line), what).toEqual({ id: 1, ok: false, error: 'invalid request', code: 'request.invalid', params: {} });
  // the old open is still the old open
  expect(await c.ask('{"id":2,"cmd":"open","agent":"claude","folder":"/nope"}')).toEqual({ id: 2, ok: false, error: 'That folder does not exist', code: 'folder.notFound', params: {} });
});

test('retryPreparation and cancelPreparation take a session id and nothing else, and a refusal reaches the client in words', async () => {
  await open();
  const c = await client();
  const sessionId = '11111111-1111-4111-8111-111111111111';
  expect(await c.ask(`{"id":1,"cmd":"retryPreparation","sessionId":"${sessionId}"}`)).toEqual({ id: 1, ok: true, data: { retried: sessionId } });
  expect(await c.ask(`{"id":2,"cmd":"cancelPreparation","sessionId":"${sessionId}"}`)).toEqual({ id: 2, ok: true, data: { plan: { text: 'hi' } } });
  expect(await c.ask('{"id":3,"cmd":"cancelPreparation","sessionId":"00000000-0000-4000-8000-000000000000"}')).toEqual({ id: 3, ok: false, error: 'This session is not being prepared, so there is nothing to cancel', code: 'session.notPreparing', params: {} });
  for (const cmd of ['retryPreparation', 'cancelPreparation']) {
    for (const [what, fields] of [['no id', ''], ['an id that is not a UUID', ',"sessionId":"x"'], ['an extra field', `,"sessionId":"${sessionId}","force":true`]] as const) {
      expect(await c.ask(`{"id":9,"cmd":"${cmd}"${fields}}`), `${cmd} with ${what}`).toEqual({ id: 9, ok: false, error: 'invalid request', code: 'request.invalid', params: {} });
    }
  }
});

test('githubRepos takes a page from 1 to 100 and nothing else', async () => {
  await open();
  const c = await client();
  expect(await c.ask('{"id":1,"cmd":"githubRepos","page":1}')).toEqual({ id: 1, ok: true, data: { page: 1 } });
  expect(await c.ask('{"id":2,"cmd":"githubRepos","page":100}')).toEqual({ id: 2, ok: true, data: { page: 100 } });
  const bad = ['0', '101', '-1', '1.5', '"2"', 'null', 'true'];
  for (const [index, page] of bad.entries()) expect(await c.ask(`{"id":${index + 3},"cmd":"githubRepos","page":${page}}`)).toEqual({ id: index + 3, ok: false, error: 'invalid request', code: 'request.invalid', params: {} });
  expect(await c.ask('{"id":20,"cmd":"githubRepos"}')).toEqual({ id: 20, ok: false, error: 'invalid request', code: 'request.invalid', params: {} });
  expect(await c.ask('{"id":21,"cmd":"githubRepos","page":1,"filter":"push"}')).toEqual({ id: 21, ok: false, error: 'invalid request', code: 'request.invalid', params: {} });
});

test('repoBranches takes one owner/name repo and nothing else', async () => {
  await open();
  const c = await client();
  expect(await c.ask('{"id":1,"cmd":"repoBranches","repo":"acme/app"}')).toEqual({ id: 1, ok: true, data: { repo: 'acme/app' } });
  const bad = ['""', '"../x"', '"a/b/c"', '"solo"', '7', 'null'];
  for (const [index, repo] of bad.entries()) expect(await c.ask(`{"id":${index + 3},"cmd":"repoBranches","repo":${repo}}`)).toEqual({ id: index + 3, ok: false, error: 'invalid request', code: 'request.invalid', params: {} });
  expect(await c.ask('{"id":20,"cmd":"repoBranches"}')).toEqual({ id: 20, ok: false, error: 'invalid request', code: 'request.invalid', params: {} });
  expect(await c.ask('{"id":21,"cmd":"repoBranches","repo":"acme/app","page":1}')).toEqual({ id: 21, ok: false, error: 'invalid request', code: 'request.invalid', params: {} });
});

test('a line that is not JSON is "invalid JSON" and the connection goes on', async () => {
  await open();
  const c = await client();
  expect(await c.ask('nope')).toEqual({ id: null, ok: false, error: 'invalid JSON', code: 'request.invalidJson', params: {} });
  expect(await c.ask('{"id":1,"cmd":"list"}')).toMatchObject({ ok: true });
});

test('a line over 1 MiB closes the connection with "line too long", and one under it is read', async () => {
  await open();
  const ok = await client();
  expect(await ok.ask(JSON.stringify({ id: 1, cmd: 'list', pad: 'x'.repeat(500 * 1024) }))).toMatchObject({ id: 1, ok: false, error: 'invalid request', code: 'request.invalid', params: {} }); // read in full, rejected as a request
  const c = await client();
  c.socket.write(`${'x'.repeat(1024 * 1024 + 1)}\n`);
  expect(await c.next()).toEqual({ id: null, ok: false, error: 'line too long', code: 'request.tooLong', params: {} });
  await vi.waitFor(() => expect(c.isClosed()).toBe(true));
});

test('a refusal reaches the client in words, any other failure is only "internal error", and replies keep the order of the requests', async () => {
  await open();
  const c = await client();
  c.socket.write(`${JSON.stringify({ id: 1, cmd: 'open', agent: 'claude', folder: '/nope' })}\n${JSON.stringify({ id: 2, cmd: 'send', sessionId: uuid, text: 'hi' })}\n${JSON.stringify({ id: 3, cmd: 'events', sessionId: uuid, after: 5, limit: 10 })}\n`);
  expect(await c.next()).toEqual({ id: 1, ok: false, error: 'That folder does not exist', code: 'folder.notFound', params: {} });
  expect(await c.next()).toEqual({ id: 2, ok: false, error: 'internal error', code: 'request.internal', params: {} });
  expect(await c.next()).toEqual({ id: 3, ok: true, data: { after: 5 } });
});

test('a refusal answers its code and params beside its words, and the fixed errors carry none', async () => {
  await open();
  const c = await client();
  const refusals = [
    '{"id":1,"cmd":"open","agent":"claude","folder":"/nope"}',
    '{"id":2,"cmd":"cloneProject","repo":"acme/missing"}',
    '{"id":3,"cmd":"newProject","name":"taken"}',
    '{"id":4,"cmd":"usageOverride","model":"refused","action":"clear"}',
    `{"id":5,"cmd":"switchAgent","sessionId":"${uuid}","agent":"busy"}`,
  ];
  for (const line of refusals) {
    const reply = (await c.ask(line)) as { ok: boolean; error: string; code: string; params: Record<string, unknown> };
    expect(reply.ok).toBe(false);
    expect(reply.code).toMatch(textCode);
    for (const value of Object.values(reply.params)) expect(['string', 'number']).toContain(typeof value);
  }
  // the replies of the socket itself keep their words and gain nothing
  expect(await c.ask('not json')).toEqual({ id: null, ok: false, error: 'invalid JSON', code: 'request.invalidJson', params: {} });
  expect(await c.ask('{"id":6,"cmd":"nope"}')).toEqual({ id: 6, ok: false, error: 'invalid request', code: 'request.invalid', params: {} });
  expect(await c.ask(`{"id":7,"cmd":"send","sessionId":"${uuid}","text":"hi"}`)).toEqual({ id: 7, ok: false, error: 'internal error', code: 'request.internal', params: {} });
});

test('stop replies ok and then runs the stop', async () => {
  const stop = vi.fn(async () => {});
  await open({ stop });
  const c = await client();
  expect(await c.ask('{"id":1,"cmd":"stop"}')).toEqual({ id: 1, ok: true });
  await vi.waitFor(() => expect(stop).toHaveBeenCalledTimes(1));
});

const home = () => join(dir, 'home'); // not there until a test or the writing code makes it
const settingsFile = () => sessionsConfigPathOf(home());
const seed = (text: string) => (mkdirSync(home()), writeFileSync(settingsFile(), text));
const edit = async (changes: object) => {
  await open();
  const c = await client();
  return c.ask(JSON.stringify({ id: 1, cmd: 'editSessionsSettings', changes }));
};

test.each([
  [{ deleteAfterDays: 10 }, 'deleteAfterDays', 'custom'],
  [{ scratchDeleteAfterDays: 3 }, 'scratchDeleteAfterDays', 'custom'],
  [{ scratchArchiveAfterDays: 0 }, 'scratchArchiveAfterDays', 'too_small'],
  [{ newSession: { workIn: 'elsewhere' } }, 'newSession.workIn', 'invalid_value'],
])('editSessionsSettings refuses %o with the key path and kind, and leaves the file as it was', async (changes, path, problem) => {
  const text = '{ "agents": {},\n  "archiveAfterDays": 20 }\n';
  seed(text);
  const reply = await edit(changes);
  expect(reply).toMatchObject({ id: 1, ok: false, code: 'config.problem', params: { path, problem } });
  expect(reply.error).toContain(path);
  expect(readFileSync(settingsFile(), 'utf8')).toBe(text);
});

test.each([['"text"', 'notAnObject'], ['{ not json', 'notJson']])('editSessionsSettings refuses a sessions.json that holds %s and leaves it as it was', async (text, problem) => {
  seed(text);
  expect(await edit({ archiveAfterDays: 7 })).toMatchObject({ ok: false, code: 'config.problem', params: { path: '(file)', problem } });
  expect(readFileSync(settingsFile(), 'utf8')).toBe(text);
});

test('editSessionsSettings changes the scratch keys and getSessionsSettings says them, defaults in', async () => {
  seed('{ "agents": {} }');
  await open();
  const c = await client();
  expect(await c.ask('{"id":1,"cmd":"getSessionsSettings"}')).toMatchObject({ ok: true, data: { settings: { scratchArchiveAfterDays: 3, scratchDeleteAfterDays: 7, archiveAfterDays: 15, deleteAfterDays: 30 } } });
  expect(await c.ask('{"id":2,"cmd":"editSessionsSettings","changes":{"scratchArchiveAfterDays":1,"scratchDeleteAfterDays":"never"}}')).toMatchObject({ ok: true, data: { saved: { scratchArchiveAfterDays: 1, scratchDeleteAfterDays: 'never' } } });
  expect(JSON.parse(readFileSync(settingsFile(), 'utf8'))).toEqual({ agents: {}, scratchArchiveAfterDays: 1, scratchDeleteAfterDays: 'never' });
  expect(await c.ask('{"id":3,"cmd":"getSessionsSettings"}')).toMatchObject({ ok: true, data: { settings: { scratchArchiveAfterDays: 1, scratchDeleteAfterDays: 'never', archiveAfterDays: 15 } } }); // read at once, no restart
});

test('editSessionsSettings takes only the settings it lists, and its request and reply are the golden files', async () => {
  await open();
  const c = await client();
  expect(await c.ask('{"id":1,"cmd":"editSessionsSettings","changes":{"projectsFolder":"/x"}}')).toMatchObject({ ok: false, code: 'request.invalid' });
  expect(await c.ask('{"id":2,"cmd":"editSessionsSettings"}')).toMatchObject({ ok: false, code: 'request.invalid' });
  // what the app sends and the host answers (apple/Tests/CarrierCoreTests/Connection/SessionsHostTests.swift); UPDATE_FIXTURES=1 rewrites it
  const request = { cmd: 'editSessionsSettings', changes: { archiveAfterDays: 7, deleteAfterDays: 'never', worktreeStart: 'local', idleCloseMinutes: null, newSession: { agent: 'claude', model: 'opus', effort: 'high', access: { permissionMode: 'plan' }, workIn: 'newWorktree' } } };
  const { id, ...reply } = await c.ask(JSON.stringify({ id: 3, ...request }));
  const json = `${JSON.stringify({ request, reply }, null, 2)}\n`;
  const file = fileURLToPath(new URL('../../apple/Tests/Fixtures/chat-edit-settings.json', import.meta.url));
  if (process.env.UPDATE_FIXTURES === '1') writeFileSync(file, json);
  expect(json).toBe(readFileSync(file, 'utf8'));
  expect(id).toBe(3);
});

test('getSessionsSettings answers the settings the host reads, defaults in, and its reply is the golden file', async () => {
  await open();
  const c = await client();
  expect(await c.ask('{"id":1,"cmd":"getSessionsSettings","extra":1}')).toMatchObject({ ok: false, code: 'request.invalid' });
  seed(JSON.stringify({ agents: {}, deleteAfterDays: 60, newSession: { agent: 'claude', model: 'opus', effort: 'high', access: { permissionMode: 'plan' }, workIn: 'newWorktree' }, instructions: 'Answer in Spanish.' }));
  const request = { cmd: 'getSessionsSettings' };
  const { id, ...reply } = await c.ask(JSON.stringify({ id: 2, ...request }));
  expect(reply.data.settings).toMatchObject({ deleteAfterDays: 60, newSession: { agent: 'claude', workIn: 'newWorktree' } });
  // what the app decodes (apple/Tests/CarrierCoreTests/Sessions/SessionsDefaultsTests.swift); UPDATE_FIXTURES=1 rewrites it
  const json = `${JSON.stringify({ request, reply }, null, 2)}\n`;
  const file = fileURLToPath(new URL('../../apple/Tests/Fixtures/chat-sessions-settings.json', import.meta.url));
  if (process.env.UPDATE_FIXTURES === '1') writeFileSync(file, json);
  expect(json).toBe(readFileSync(file, 'utf8'));
  expect(id).toBe(2);
  writeFileSync(settingsFile(), '[1]');
  expect(await c.ask('{"id":3,"cmd":"getSessionsSettings"}')).toMatchObject({ ok: false, code: 'config.problem' });
});

test('the reads of the host\'s config files take no field, answer over the wire and refuse in words with a code: getEngineConfig and listForgeAgents', async () => {
  await open();
  const c = await client();
  for (const cmd of ['getEngineConfig', 'listForgeAgents']) expect(await c.ask(JSON.stringify({ id: 1, cmd, extra: 1 }))).toMatchObject({ ok: false, code: 'request.invalid' });
  // no engine.json: its defaults, not an error
  expect(await c.ask('{"id":2,"cmd":"getEngineConfig"}')).toMatchObject({ ok: true, data: { exists: false, config: { repos: [] } } });
  mkdirSync(home(), { recursive: true });
  writeFileSync(join(home(), 'engine.json'), '[1]');
  expect(await c.ask('{"id":4,"cmd":"getEngineConfig"}')).toMatchObject({ ok: false, code: 'config.problem', params: { path: '(file)', problem: 'notAnObject' } });
  expect(await c.ask('{"id":5,"cmd":"listForgeAgents"}')).toMatchObject({ ok: true, data: { agents: expect.any(Array), registry: expect.stringMatching(/found|none|unreadable/) } });
});

test('getEngineSetup takes no field and says the login, and the bots with no word of the registry beyond their name, label and app id; with no login the key is left out', async () => {
  await open();
  const c = await client();
  expect(await c.ask('{"id":1,"cmd":"getEngineSetup","extra":1}')).toMatchObject({ ok: false, code: 'request.invalid' });
  const asked = await c.ask('{"id":2,"cmd":"getEngineSetup"}');
  expect(asked).toMatchObject({ ok: true, data: { login: 'diego', forge: { installed: true, registry: expect.stringMatching(/found|none|unreadable/), agents: expect.any(Array) } } });
  signedIn = undefined;
  expect((await c.ask('{"id":3,"cmd":"getEngineSetup"}')).data).not.toHaveProperty('login');
  signedIn = 'diego';
});

test('createEngineConfig makes engine.json from the roles it is told, and is refused the second time with the first file as it was', async () => {
  addProjects(home(), ['acme/web']);
  writeFileSync(join(dir, 'agents.json'), JSON.stringify({ agents: [{ name: 'nova' }] })); // the bot the Reviewer signs as is in the registry
  vi.stubEnv('AGENT_FORGE_CONFIG', join(dir, 'agents.json'));
  const role = { identity: { kind: 'gh' }, provider: 'claude' };
  await open();
  const c = await client();
  // what a client may send: both roles, strict fields, an identity of its two kinds and at most 500 repos
  for (const bad of [{ author: role, repos: [] }, { author: role, reviewer: role, repos: [], extra: 1 }, { author: { ...role, model: 'x' }, reviewer: role, repos: [] }, { author: { identity: { kind: 'bot' }, provider: 'claude' }, reviewer: role, repos: [] }, { author: role, reviewer: role, repos: Array.from({ length: 501 }, () => 'a/b') }]) {
    expect(await c.ask(JSON.stringify({ id: 1, cmd: 'createEngineConfig', ...bad }))).toMatchObject({ ok: false, code: 'request.invalid' });
  }
  const request = { id: 2, cmd: 'createEngineConfig', author: role, reviewer: { identity: { kind: 'forge', agent: 'nova' }, provider: 'codex' }, repos: ['acme/web'] };
  expect(await c.ask(JSON.stringify(request))).toMatchObject({ ok: true, data: { saved: { orchestratorProfile: 'gh', repos: [{ name: 'acme/web' }], agents: { author: { profile: 'gh', provider: 'claude', model: 'sonnet', effort: 'high' }, reviewer: { profile: 'nova', provider: 'codex', model: 'gpt-5-codex' } } }, engine: 'notRunning' } });
  const first = readFileSync(join(home(), 'engine.json'), 'utf8');
  expect(await c.ask(JSON.stringify({ ...request, id: 3, repos: [] }))).toMatchObject({ ok: false, code: 'config.problem', params: { path: '(file)', problem: 'alreadySetUp' } });
  expect(readFileSync(join(home(), 'engine.json'), 'utf8')).toBe(first);
  expect(await c.ask('{"id":4,"cmd":"getEngineConfig"}')).toMatchObject({ ok: true, data: { exists: true, config: { repos: [{ name: 'acme/web' }] } } });
});

// providers.json (ADR 0053): the five requests of the `config` requests that write it
const providersFile = () => providersPathOf(home());
const seedProviders = (value: unknown) => (mkdirSync(home(), { recursive: true }), writeFileSync(providersFile(), typeof value === 'string' ? value : JSON.stringify(value)));
const providersAfter = () => JSON.parse(readFileSync(providersFile(), 'utf8'));
const written = { providers: { claude: { harness: 'claude', model: 'mine', launchArgs: ['--chrome'] }, codex: { harness: 'codex' } }, textGenerators: { hand: { kind: 'ollama', model: 'x' } } };
// The nine requests that change projects.json and projectsFolder: the writing code is tested in project-edits.test.ts; here the wire (what a client may send) and the golden file.
const projectsFile = () => projectsPathOf(home());
const seedProjects = (projects: unknown[]) => (mkdirSync(home(), { recursive: true }), writeFileSync(projectsFile(), `${JSON.stringify({ projects }, null, 2)}\n`));
const ask = async (request: object) => {
  await open();
  return (await client()).ask(JSON.stringify({ id: 1, ...request }));
};

test.each([
  [{ cmd: 'setAccounts', accounts: [{ name: 'codex', harness: 'codex' }] }, 'account.taken', { name: 'codex' }],
])('%o is refused with code %s and its params, and the file is left as it was', async (request, code, params) => {
  const text = `${JSON.stringify(written, null, 1)}\n`;
  seedProviders(text);
  const reply = await ask(request);
  expect(reply).toMatchObject({ id: 1, ok: false, code, params });
  expect(reply.error).toEqual(expect.any(String));
  expect(readFileSync(providersFile(), 'utf8')).toBe(text);
  expect(readdirSync(home()).filter((name) => name.endsWith('.tmp'))).toEqual([]);
});

test('a removal names who uses the account in engine.json, and a sessions.json that cannot be read stops it', async () => {
  seedProviders(written);
  writeFileSync(engineConfigPathOf(home()), JSON.stringify({ agents: { author: { provider: 'codex' } }, failover: { enabled: false, roles: { reviewer: [{ provider: 'codex' }] } } }));
  writeFileSync(sessionsConfigPathOf(home()), '{"agents":{}}');
  expect(await ask({ cmd: 'removeAccount', name: 'codex' })).toMatchObject({ ok: false, code: 'account.inUse', params: { name: 'codex', uses: 'Author, Failover of Reviewer' } });
  writeFileSync(sessionsConfigPathOf(home()), '{ not json');
  expect(await ask({ cmd: 'removeAccount', name: 'claude' })).toMatchObject({ ok: false, code: 'config.problem', params: { path: 'sessions.json', problem: 'notJson' } });
  expect(providersAfter()).toEqual(written);
});

test('the five requests and their replies are the golden files', async () => {
  const goldenFile = (name: string) => fileURLToPath(new URL(`../../apple/Tests/Fixtures/${name}.json`, import.meta.url));
  const check = async (name: string, request: object) => {
    const { id, ...reply } = await ask(request);
    const json = `${JSON.stringify({ request, reply }, null, 2)}\n`;
    // what the app sends and the host answers (apple/Tests/CarrierCoreTests/Connection/ProvidersRequestsTests.swift); UPDATE_FIXTURES=1 rewrites it
    if (process.env.UPDATE_FIXTURES === '1') writeFileSync(goldenFile(name), json);
    expect(json).toBe(readFileSync(goldenFile(name), 'utf8'));
  };
  seedProviders({ providers: { claude: { harness: 'claude' }, codex: { harness: 'codex' }, spare: { harness: 'codex' } } });
  writeFileSync(sessionsConfigPathOf(home()), '{"agents":{"claude":{"account":"claude"}}}');
  await check('chat-set-accounts', { cmd: 'setAccounts', accounts: [{ name: 'agy', harness: 'agy' }] });
  const engine = await fakeEngine(home(), 'applied');
  closers.push(engine.close);
  await check('chat-add-account', { cmd: 'addAccount', account: { name: 'claude-work', harness: 'claude', configDir: '~/.claude-work' } });
  await check('chat-edit-account', { cmd: 'editAccount', name: 'claude-work', changes: { displayName: 'Work', label: null, icon: 'bolt', color: null, command: null, configDir: '~/.claude-work', autoCompact: 250000, launchArgs: ['--chrome'], idleCompaction: null } });
  engine.close();
  rmSync(join(home(), 'engine'), { recursive: true });
  const kept = await fakeEngine(home(), { error: 'agents.author.provider: the account "spare" is not declared', code: 'config.problem', params: { path: 'agents.author.provider', problem: 'providerNotDeclared' } });
  closers.push(kept.close);
  await check('chat-remove-account', { cmd: 'removeAccount', name: 'spare' });
  kept.close();
  rmSync(join(home(), 'engine'), { recursive: true });
  await check('chat-set-text-generator', { cmd: 'setTextGenerator', choice: { server: 'ollama', model: 'qwen3:8b' } });
});

// engine.json (ADR 0067): the two requests of the `engineConfig` requests, answered whether or not an engine runs
const engineFile = () => engineConfigPathOf(home());
const seedEngine = (value: unknown = validEngineFile) => (mkdirSync(home(), { recursive: true }), addProjects(home(), [...validEngineRepos, 'new/one']), writeFileSync(engineFile(), typeof value === 'string' ? value : JSON.stringify(value)));
const engineAfter = () => JSON.parse(readFileSync(engineFile(), 'utf8'));
const watchNew = { cmd: 'setWatchedRepos', repos: ['acme/web', 'new/one'] };
const behave = { cmd: 'editBehavior', changes: { logLevel: 'debug' } };

test('with an engine running they answer applied, or refused with the engine reason when it kept its settings, the file written either way', async () => {
  seedEngine();
  const applied = await fakeEngine(home(), 'applied');
  closers.push(applied.close);
  expect(await ask(behave)).toMatchObject({ ok: true, data: { engine: 'applied' } });
  expect(applied.reloads).toBe(1);
  applied.close();
  rmSync(join(home(), 'engine'), { recursive: true });
  const reason = { error: 'repos[1]: is not a project', code: 'config.problem', params: { path: 'repos[1]', problem: 'notAProject' } };
  closers.push((await fakeEngine(home(), reason)).close);
  expect(await ask(watchNew)).toMatchObject({ ok: true, data: { engine: 'refused', reason } });
  expect(engineAfter().repos.map((repo: { name: string }) => repo.name)).toEqual(['acme/web', 'new/one']);
});

test('listWatchedRepos answers the repos of engine.json in its order and whether an engine answers, and writes nothing', async () => {
  seedEngine();
  const text = readFileSync(engineFile(), 'utf8');
  expect(await ask({ cmd: 'listWatchedRepos' })).toEqual({ id: 1, ok: true, data: { repos: ['AshuLab/carrier', 'acme/web'], engineRunning: false } });
  const engine = await fakeEngine(home(), 'applied');
  closers.push(engine.close);
  expect(await ask({ cmd: 'listWatchedRepos' })).toEqual({ id: 1, ok: true, data: { repos: ['AshuLab/carrier', 'acme/web'], engineRunning: true } });
  expect(engine.reloads).toBe(0); // it asked nothing of the engine: the hello is the answer
  expect(readFileSync(engineFile(), 'utf8')).toBe(text);
});

test('with an engine running, watchProject and unwatchProject answer applied, or refused with the engine reason, the file written either way', async () => {
  seedEngine();
  const applied = await fakeEngine(home(), 'applied');
  closers.push(applied.close);
  expect(await ask({ cmd: 'watchProject', repo: 'new/one' })).toMatchObject({ ok: true, data: { engine: 'applied' } });
  expect(applied.reloads).toBe(1);
  applied.close();
  rmSync(join(home(), 'engine'), { recursive: true });
  const reason = { error: 'repos[1]: is not a project', code: 'config.problem', params: { path: 'repos[1]', problem: 'notAProject' } };
  closers.push((await fakeEngine(home(), reason)).close);
  expect(await ask({ cmd: 'unwatchProject', repo: 'new/one' })).toMatchObject({ ok: true, data: { engine: 'refused', reason } });
  expect(engineAfter().repos.map((repo: { name: string }) => repo.name)).toEqual(['AshuLab/carrier', 'acme/web']);
});

test('a value the engine schema refuses is refused with its key path and kind, and engine.json is left as it was', async () => {
  seedEngine();
  const text = readFileSync(engineFile(), 'utf8');
  expect(await ask({ cmd: 'editBehavior', changes: { limits: { maxReviews: 0 } } })).toMatchObject({ ok: false, code: 'config.problem', params: { path: 'limits.maxReviews', problem: 'tooSmall' } });
  expect(await ask({ cmd: 'setWatchedRepos', repos: ['nope'] })).toMatchObject({ ok: false, code: 'config.problem', params: { path: 'repos[0]', problem: 'notARepo' } });
  expect(readFileSync(engineFile(), 'utf8')).toBe(text);
});

// the six requests of Roles (ADR 0067): the same writes `carrier config` runs, answered whether or not an engine runs
const rolesRequests = [
  { cmd: 'editPersona', role: 'author', name: 'Ada', prompt: null },
  { cmd: 'editFailover', role: 'author', first: { provider: 'codex' }, second: null },
  { cmd: 'setLeadReviewer', draft: { identity: { kind: 'gh' }, provider: 'claude', model: 'opus' } },
  { cmd: 'setOrchestratorProfile', name: 'author-bot' },
];

test.each(rolesRequests)('with no engine running, $cmd writes engine.json and answers that the engine is not running', async (request) => {
  seedEngine();
  const before = engineAfter();
  expect(await ask(request)).toMatchObject({ id: 1, ok: true, data: { engine: 'notRunning' } });
  expect(engineAfter()).not.toEqual(before);
});

test('a role change the engine schema refuses is refused with its key path and kind, and engine.json is left as it was', async () => {
  seedEngine();
  const text = readFileSync(engineFile(), 'utf8');
  expect(await ask({ cmd: 'editRole', role: 'author', changes: { provider: 'nope' } })).toMatchObject({ ok: false, code: 'config.problem', params: { path: 'agents.author.provider', problem: 'notAnAccount' } });
  expect(await ask({ cmd: 'editRepoRole', repo: 'gone/repo', role: 'author', fields: { model: 'x' } })).toMatchObject({ ok: false, code: 'config.problem' });
  expect(readFileSync(engineFile(), 'utf8')).toBe(text);
});

test('the reply of each is the one the engine gave: the same golden files carry it', async () => {
  vi.stubEnv('AGENT_FORGE_CONFIG', join(dir, 'agents.json'));
  writeFileSync(join(dir, 'agents.json'), JSON.stringify({ agents: [{ name: 'artanis-agent' }, { name: 'nova' }] }));
  const engine = await fakeEngine(home(), 'applied');
  closers.push(engine.close);
  for (const name of ['engine-set-watched-repos', 'engine-edit-behavior', 'engine-edit-role', 'engine-edit-repo-role', 'engine-edit-persona', 'engine-edit-failover', 'engine-set-lead-reviewer', 'engine-set-lead-reviewer-off', 'engine-set-orchestrator-profile']) {
    seedEngine();
    const golden = JSON.parse(readFileSync(fileURLToPath(new URL(`../../apple/Tests/Fixtures/${name}.json`, import.meta.url)), 'utf8'));
    const { id, ...reply } = await ask({ ...golden.request });
    expect(reply, name).toEqual(golden.reply);
  }
});

const seedRoles = () => {
  seedEngine();
  const edited = engineAfter();
  edited.agents.extraReviewers = { seg: { type: 'general', name: 'Seguridad', profile: 'author-bot', provider: 'work', model: 'm' } };
  writeFileSync(engineFile(), JSON.stringify(edited));
  writeFileSync(providersPathOf(home()), JSON.stringify({ providers: { claude: { harness: 'claude' }, codex: { harness: 'codex' }, work: { harness: 'claude', configDir: join(dir, 'work') } } }));
};

test.each([
  [{ cmd: 'editSkills', role: 'author', skills: { review: 'x' } }, 'Author does not run review: it runs ship and fix.', { path: 'agents.author.skills.review', problem: 'notRun' }],
])('%o is refused with the code and the words that name what is wrong, and engine.json is left as it was', async (request, error, params) => {
  seedEngine();
  const text = readFileSync(engineFile(), 'utf8');
  expect(await ask(request)).toEqual({ id: 1, ok: false, error, code: 'config.problem', params });
  expect(readFileSync(engineFile(), 'utf8')).toBe(text);
});

test('listSkills for a role or key engine.json does not hold, or a provider that is not an account, is refused naming it', async () => {
  seedRoles();
  expect(await ask({ cmd: 'listSkills', role: { extraReviewer: 'ghost' } })).toMatchObject({ ok: false, code: 'config.problem', params: { path: 'agents.extraReviewers.ghost', problem: 'noEntry' } });
  writeFileSync(providersPathOf(home()), JSON.stringify({ providers: { codex: { harness: 'codex' } } }));
  expect(await ask({ cmd: 'listSkills', role: 'author' })).toMatchObject({ ok: false, code: 'config.problem', params: { path: 'agents.author.provider', problem: 'notAnAccount' } });
});

test('createSkill makes the skill in the skill home, links it into the harnesses and answers what it made; a name that is taken is refused and writes nothing more', async () => {
  seedRoles();
  const request = { cmd: 'createSkill', name: 'my-ship', description: 'Ship a ticket', instructions: 'Read the ticket and build it.' };
  const path = join(userHome(), '.agents', 'skills', 'my-ship');
  expect(await ask(request)).toEqual({ id: 1, ok: true, data: { name: 'my-ship', path, links: [{ harness: 'claude', path: join(userHome(), '.claude', 'skills', 'my-ship'), linked: true }, { harness: 'claude', path: join(dir, 'work', 'skills', 'my-ship'), linked: true }] } });
  expect(readFileSync(join(path, 'SKILL.md'), 'utf8')).toContain('Read the ticket and build it.');
  expect(await ask(request)).toMatchObject({ ok: false, code: 'config.problem', params: { path, problem: 'exists' } });
  expect(await ask({ ...request, name: '../x' })).toMatchObject({ ok: false, code: 'config.problem', params: { path: 'name', problem: 'invalidName' } });
});

test('the reply of editSkills is the one the engine gave: the same golden file carries it', async () => {
  seedEngine();
  const engine = await fakeEngine(home(), 'applied');
  closers.push(engine.close);
  const golden = JSON.parse(readFileSync(fileURLToPath(new URL('../../apple/Tests/Fixtures/engine-edit-skills.json', import.meta.url)), 'utf8'));
  const { id, ...reply } = await ask({ ...golden.request });
  expect(reply).toEqual(golden.reply);
});

test('what the engine file refuses is refused with its key path and kind, and engine.json is left as it was', async () => {
  seedEngine();
  const text = readFileSync(engineFile(), 'utf8');
  expect(await ask({ cmd: 'addExtraReviewer', draft: { name: 'Sec', provider: 'claude', model: 'opus' } })).toMatchObject({ ok: false, code: 'config.problem', params: { path: 'agents.extraReviewers.type', problem: 'incomplete' } });
  expect(await ask({ cmd: 'removeExtraReviewer', key: 'ghost' })).toMatchObject({ ok: false, code: 'config.problem', params: { path: 'agents.extraReviewers.ghost', problem: 'noEntry' } });
  expect(await ask({ cmd: 'setRepoExtraReviewers', repo: 'x/y', reviewers: {} })).toMatchObject({ ok: false, code: 'config.problem', params: { path: 'repos', problem: 'notWatched' } });
  expect(readFileSync(engineFile(), 'utf8')).toBe(text);
});

test('the reply of each is the one the engine gave: the same golden files carry it', async () => {
  const registry = mkdtempSync(join(tmpdir(), 'cg-'));
  closers.push(() => (vi.unstubAllEnvs(), rmSync(registry, { recursive: true, force: true })));
  writeFileSync(join(registry, 'agents.json'), JSON.stringify({ agents: [{ name: 'artanis-agent' }, { name: 'nova' }] }));
  vi.stubEnv('AGENT_FORGE_CONFIG', join(registry, 'agents.json'));
  const engine = await fakeEngine(home(), 'applied');
  closers.push(engine.close);
  const seeds: Record<string, unknown> = {
    'engine-remove-extra-reviewer': { ...validEngineFile, agents: { ...validEngineFile.agents, extraReviewers: { 'seguridad-api': { type: 'security', name: 'Seguridad API', profile: 'author-bot', provider: 'claude', model: 'sonnet', effort: 'high' }, usabilidad: { type: 'ux', name: 'Usabilidad', profile: 'reviewer-bot', provider: 'claude', model: 'opus' } } } },
    'engine-set-repo-extra-reviewers-global': { ...validEngineFile, repos: [validEngineFile.repos[0], { name: 'acme/web', agents: { author: { model: 'opus' }, extraReviewers: { 'seguridad-api': { type: 'security', name: 'Seguridad API', profile: 'author-bot', provider: 'claude', model: 'sonnet', effort: 'high' } } } }] },
  };
  for (const name of ['engine-add-extra-reviewer', 'engine-remove-extra-reviewer', 'engine-set-repo-extra-reviewers', 'engine-set-repo-extra-reviewers-none', 'engine-set-repo-extra-reviewers-global']) {
    seedEngine(seeds[name]);
    const golden = JSON.parse(readFileSync(fileURLToPath(new URL(`../../apple/Tests/Fixtures/${name}.json`, import.meta.url)), 'utf8'));
    const { id, ...reply } = await ask({ ...golden.request });
    expect(reply).toEqual(golden.reply);
  }
});

test.each([
// at least one field
  [{ cmd: 'updateProject', path: '/w/a', key: 'name', value: 'x' }], // the key and value form is gone
// the name of an image is the service's, never a client's
])('%o is refused as an invalid request', async (request) => {
  seedProjects([{ path: '/w/a', origin: 'added' }]);
  expect(await ask(request)).toMatchObject({ ok: false, code: 'request.invalid' });
});

test('a refused change of a project answers its code and the key path and kind, and leaves the file as it was', async () => {
  const text = `${JSON.stringify({ projects: [{ path: '/w/a', origin: 'added' }] }, null, 2)}\n`;
  seedProjects([{ path: '/w/a', origin: 'added' }]);
  expect(await ask({ cmd: 'updateProject', path: '/w/a', name: '  ' })).toMatchObject({ ok: false, code: 'config.problem', params: { path: 'projects.0.name', problem: 'invalid_format' } });
  expect(await ask({ cmd: 'updateProject', path: '/w/none', name: 'x' })).toMatchObject({ ok: false, code: 'project.missing', params: { path: '/w/none' } });
  expect(readFileSync(projectsFile(), 'utf8')).toBe(text);
});

const tinyPng = Buffer.concat([Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]), Buffer.from('tiny png')]).toString('base64');
const tinyJpeg = Buffer.concat([Buffer.from([0xff, 0xd8, 0xff, 0xe0]), Buffer.from('tiny jpeg')]).toString('base64');

test('the project requests and their replies are the golden file', async () => {
  const alpha = { path: '/Users/example/work/alpha', name: 'alpha', origin: 'cloned', tags: ['a', 'b'], icon: { color: 'blue', image: 'alpha.png' }, defaults: { agent: 'claude', model: 'opus' } };
  seedProjects([alpha, { path: '/Users/example/work/beta', origin: 'added' }]);
  mkdirSync(home(), { recursive: true });
  writeFileSync(settingsFile(), '{ "archiveAfterDays": 20 }');
  const steps: [string, object][] = [
    ['addProject', { cmd: 'addProject', folder: '/Users/example/work/gamma' }],
    ['addProjectExisting', { cmd: 'addProject', folder: '/Users/example/work/gamma/' }],
    ['removeProject', { cmd: 'removeProject', path: '/Users/example/work/beta' }],
    ['updateProject', { cmd: 'updateProject', path: alpha.path, name: 'Alpha' }],
    ['updateProjectPinHide', { cmd: 'updateProject', path: '/Users/example/work/gamma', name: ' Gamma ', pinned: true, hidden: true }],
    ['updateProjectUnpin', { cmd: 'updateProject', path: '/Users/example/work/gamma', pinned: false }],
    ['updateProjectClearName', { cmd: 'updateProject', path: '/Users/example/work/gamma', name: null, hidden: false }],
    ['moveProject', { cmd: 'moveProject', path: alpha.path, folder: '/Users/example/work/alpha-2' }],
    ['updateProjectIcon', { cmd: 'updateProjectIcon', path: '/Users/example/work/alpha-2', changes: { color: null, mark: 'bolt' } }],
    ['updateProjectIconClearImage', { cmd: 'updateProjectIcon', path: '/Users/example/work/alpha-2', changes: { image: null } }],
    ['setProjectIconImage', { cmd: 'setProjectIconImage', path: '/Users/example/work/alpha-2', mime: 'image/png', data: tinyPng }],
    ['setProjectIconImageReplace', { cmd: 'setProjectIconImage', path: '/Users/example/work/alpha-2', mime: 'image/jpeg', data: tinyJpeg }],
    ['updateProjectDefaults', { cmd: 'updateProjectDefaults', path: '/Users/example/work/alpha-2', changes: { model: null, workIn: 'worktree' } }],
    ['updateProjectTags', { cmd: 'updateProjectTags', path: '/Users/example/work/alpha-2', add: ['C', ' d '], remove: ['a'] }],
    ['updateProjectActions', { cmd: 'updateProjectActions', path: '/Users/example/work/alpha-2', actions: [{ name: 'Install', command: 'pnpm i', when: 'newWorktree', onFail: 'stop' }] }],
    ['setProjectsFolder', { cmd: 'setProjectsFolder', folder: '/Users/example/projects' }],
    ['missing', { cmd: 'removeProject', path: '/Users/example/work/none' }],
    ['refused', { cmd: 'updateProject', path: '/Users/example/work/gamma', name: '  ' }],
    ['refusedImage', { cmd: 'setProjectIconImage', path: '/Users/example/work/gamma', mime: 'image/jpeg', data: tinyPng }],
  ];
  await open();
  const c = await client();
  const golden: Record<string, unknown> = {};
  const generated = /[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}\.(png|jpg)/g;
  for (const [name, request] of steps) {
    const { id, ...reply } = await c.ask(JSON.stringify({ id: 1, ...request }));
    // the name the service gives an image is random: the golden holds the shape of one
    golden[name] = { request, reply: JSON.parse(JSON.stringify(reply).replace(generated, (found) => `00000000-0000-4000-8000-000000000000.${found.slice(-3).replace('.', '')}`)) };
  }
  // what the app sends and the host answers (apple/Tests/CarrierCoreTests/Connection/ProjectsRequestsTests.swift); UPDATE_FIXTURES=1 rewrites it
  const json = `${JSON.stringify(golden, null, 2)}\n`;
  const path = fileURLToPath(new URL('../../apple/Tests/Fixtures/chat-edit-projects.json', import.meta.url));
  if (process.env.UPDATE_FIXTURES === '1') writeFileSync(path, json);
  expect(json).toBe(readFileSync(path, 'utf8'));
  expect(JSON.parse(readFileSync(sessionsConfigPathOf(home()), 'utf8'))).toEqual({ archiveAfterDays: 20, projectsFolder: '/Users/example/projects' });
});

test('setProjectIconImage keeps the image and getProjectIconImage answers it with its type; the name is the service\'s and a project with none answers null', async () => {
  seedProjects([{ path: '/w/a', origin: 'added' }, { path: '/w/b', origin: 'added' }]);
  expect(await ask({ cmd: 'getProjectIconImage', path: '/w/a' })).toEqual({ id: 1, ok: true, data: { image: null } });
  const saved = await ask({ cmd: 'setProjectIconImage', path: '/w/a', mime: 'image/png', data: tinyPng });
  expect(saved).toMatchObject({ ok: true, data: { saved: { path: '/w/a', icon: { image: expect.stringMatching(/^[0-9a-f-]{36}\.png$/) } } } });
  expect(await ask({ cmd: 'getProjectIconImage', path: '/w/a' })).toEqual({ id: 1, ok: true, data: { image: { mime: 'image/png', data: tinyPng } } });
  expect(await ask({ cmd: 'getProjectIconImage', path: '/w/b' })).toEqual({ id: 1, ok: true, data: { image: null } });
  expect(await ask({ cmd: 'getProjectIconImage', path: '/w/none' })).toMatchObject({ ok: false, code: 'project.missing', params: { path: '/w/none' } });
  expect(await ask({ cmd: 'updateProjectIcon', path: '/w/a', changes: { image: null } })).toMatchObject({ ok: true });
  expect(await ask({ cmd: 'getProjectIconImage', path: '/w/a' })).toEqual({ id: 1, ok: true, data: { image: null } });
});

test('an image the service refuses is refused with its code, and nothing is kept', async () => {
  seedProjects([{ path: '/w/a', origin: 'added' }]);
  const text = readFileSync(projectsFile(), 'utf8');
  expect(await ask({ cmd: 'setProjectIconImage', path: '/w/a', mime: 'image/jpeg', data: tinyPng })).toMatchObject({ ok: false, code: 'project.imageNotAllowed' });
  expect(await ask({ cmd: 'setProjectIconImage', path: '/w/a', mime: 'image/png', data: '!!!!' })).toMatchObject({ ok: false, code: 'project.imageNotEncoded' });
  // one byte over the cap still fits the line, so the service says why; anything longer is not a request
  const of = (bytes: number) => Buffer.concat([Buffer.from(tinyPng, 'base64'), Buffer.alloc(bytes - Buffer.from(tinyPng, 'base64').length)]).toString('base64');
  expect(await ask({ cmd: 'setProjectIconImage', path: '/w/a', mime: 'image/png', data: of(32_769) })).toMatchObject({ ok: false, code: 'project.imageTooLarge', params: { bytes: 32_769, max: 32_768 } });
  expect(await ask({ cmd: 'setProjectIconImage', path: '/w/a', mime: 'image/png', data: of(40_000) })).toMatchObject({ ok: false, code: 'request.invalid' });
  expect(await ask({ cmd: 'setProjectIconImage', path: '/w/none', mime: 'image/png', data: tinyPng })).toMatchObject({ ok: false, code: 'project.missing' });
  expect(readFileSync(projectsFile(), 'utf8')).toBe(text);
  expect(existsSync(sessionsPlacesOf(home()).icons)).toBe(false);
});

describe('subscribe and the notices (ADR 0076)', () => {
  const other = '4a1c7b63-9a6f-4b74-8e6c-1b2e3d4f5a61';
  const ids = (count: number) => Array.from({ length: count }, (_, at) => `3f2b6a52-8f5e-4a63-9d5b-${String(at).padStart(12, '0')}`);

  test('subscribe answers the revision of the list and the cursor of each session that is there, and leaves an unknown id out', async () => {
    await open();
    cursors[uuid] = 4;
    hub.sessionsChanged();
    const c = await client();
    expect(await c.ask(`{"id":1,"cmd":"subscribe","sessions":true,"sessionIds":["${uuid}","${other}"]}`)).toEqual({ id: 1, ok: true, data: { rev: 1, cursors: { [uuid]: 4 } } });
  });

  test('fileSessionIds is a list of session ids, at most 50, and nothing else', async () => {
    await open();
    const c = await client();
    const id = '3f2b6a52-8f5e-4a63-9d5b-0a1d2c3e4f50';
    for (const bad of ['"x"', '["not-an-id"]', `[${Array.from({ length: 51 }, () => `"${id}"`).join(',')}]`, '[1]']) {
      expect(await c.ask(`{"id":1,"cmd":"subscribe","fileSessionIds":${bad}}`), bad).toMatchObject({ id: 1, ok: false, code: 'request.invalid' });
    }
    expect(await c.ask(`{"id":2,"cmd":"subscribe","fileSessionIds":[]}`)).toMatchObject({ id: 2, ok: true });
  });

  test('offers answers what the controls say, and a subscribe to the offers is told of a change of the revision with a line of its own', async () => {
    await open();
    const c = await client();
    expect(await c.ask('{"id":1,"cmd":"offers"}')).toEqual({ id: 1, ok: true, data: { rev: 'r1', scratch: true, keepBackground: true, steer: true, allowedHosts: true, createSession: true, agents: [], accounts: [] } });
    expect(await c.ask('{"id":2,"cmd":"subscribe","offers":true}')).toEqual({ id: 2, ok: true, data: { rev: 0, cursors: {} } });
    offersRevNow = 'r2';
    hub.offersChanged();
    expect(await c.next()).toEqual({ event: 'changed', topic: 'offers', rev: 'r2' });
    // the next subscribe names no offers: off
    await c.ask('{"id":3,"cmd":"subscribe","sessions":true}');
    await new Promise((resolve) => setTimeout(resolve, 150));
    offersRevNow = 'r3';
    hub.offersChanged();
    expect(await c.ask('{"id":4,"cmd":"list"}')).toMatchObject({ id: 4, ok: true }); // nothing was sent before this reply
  });

  test('a subscribe to the projects answers their revision, is told of a change of it with a line of its own and only once for a write that changes nothing, and a subscribe that does not name them turns it off', async () => {
    await open();
    const c = await client();
    expect(await c.ask('{"id":1,"cmd":"subscribe","projects":true}')).toEqual({ id: 1, ok: true, data: { rev: 0, cursors: {}, projectsRev: 'p1' } });
    hub.projectsChanged(); // a write that left the digest where it was
    projectsRevNow = 'p2';
    hub.projectsChanged();
    expect(await c.next()).toEqual({ event: 'changed', topic: 'projects', rev: 'p2' });
    // a client that does not name the topic is told nothing of it and its reply has no revision
    expect(await c.ask('{"id":2,"cmd":"subscribe","sessions":true}')).toEqual({ id: 2, ok: true, data: { rev: 0, cursors: {} } });
    await new Promise((resolve) => setTimeout(resolve, 150));
    projectsRevNow = 'p3';
    hub.projectsChanged();
    expect(await c.ask('{"id":3,"cmd":"list"}')).toMatchObject({ id: 3, ok: true }); // nothing was sent before this reply
  });

  test('a subscribe to the engine config answers its revision, is told of a change of it with a line of its own and only once for a write that changes nothing, and a subscribe that does not name it turns it off', async () => {
    await open();
    const c = await client();
    expect(await c.ask('{"id":1,"cmd":"subscribe","engineConfig":true}')).toEqual({ id: 1, ok: true, data: { rev: 0, cursors: {}, engineConfigRev: 'e1' } });
    hub.engineConfigChanged(); // a write that left the digest where it was
    engineConfigRevNow = 'e2';
    hub.engineConfigChanged();
    expect(await c.next()).toEqual({ event: 'changed', topic: 'engineConfig', rev: 'e2' });
    expect(await c.ask('{"id":2,"cmd":"subscribe","sessions":true}')).toEqual({ id: 2, ok: true, data: { rev: 0, cursors: {} } });
    await new Promise((resolve) => setTimeout(resolve, 150));
    engineConfigRevNow = 'e3';
    hub.engineConfigChanged();
    expect(await c.ask('{"id":3,"cmd":"list"}')).toMatchObject({ id: 3, ok: true }); // nothing was sent before this reply
  });

  test('apple/Tests/Fixtures/chat-offers.json is what the service says: the request is valid, the reply has the keys of OffersReply and the notice the shape of the types', async () => {
    const fixture = JSON.parse(readFileSync(fileURLToPath(new URL('../../apple/Tests/Fixtures/chat-offers.json', import.meta.url)), 'utf8'));
    expect(sessionsRequest.safeParse(fixture.request).success).toBe(true);
    expect(sessionsRequest.safeParse(fixture.subscribe).success).toBe(true);
    expect(Object.keys(fixture.reply.data).sort()).toEqual(['accounts', 'agents', 'allowedHosts', 'createSession', 'keepBackground', 'rev', 'scratch', 'steer']);
    expect(typeof fixture.reply.data.rev).toBe('string');
    expect(fixture.reply.data.scratch).toBe(true);
    expect(fixture.reply.data.steer).toBe(true);
    for (const agent of fixture.reply.data.agents) expect(Object.keys(agent).every((key) => ['name', 'harness', 'account', 'model', 'found'].includes(key))).toBe(true);
    for (const account of fixture.reply.data.accounts) expect(Object.keys(account).every((key) => ['name', 'harness', 'found', 'displayName', 'label', 'icon', 'color'].includes(key))).toBe(true);
    expect(Object.keys(fixture.notice).sort()).toEqual(['event', 'rev', 'topic']);
  });

  test('apple/Tests/Fixtures/chat-interrupt.json is a request the service takes, with keepBackground and without', () => {
    const fixture = JSON.parse(readFileSync(fileURLToPath(new URL('../../apple/Tests/Fixtures/chat-interrupt.json', import.meta.url)), 'utf8'));
    expect(sessionsRequest.safeParse(fixture.request).data).toEqual(fixture.request);
    const { keepBackground, ...older } = fixture.request;
    expect(keepBackground).toBe(true);
    expect(sessionsRequest.safeParse(older).success).toBe(true);
  });

  test('send passes steer through to the controls, and apple/Tests/Fixtures/chat-send-steer.json is a request the service takes with steer and without', async () => {
    const fixture = JSON.parse(readFileSync(fileURLToPath(new URL('../../apple/Tests/Fixtures/chat-send-steer.json', import.meta.url)), 'utf8'));
    expect(sessionsRequest.safeParse(fixture.request).data).toEqual(fixture.request);
    const { steer, ...older } = fixture.request;
    expect(steer).toBe(true);
    expect(sessionsRequest.safeParse(older).success).toBe(true);
    expect(Object.keys(fixture.refusal).sort()).toEqual(['code', 'error', 'id', 'ok', 'params']);
    expect(fixture.refusal.code).toBe('session.notSteerable');

    const seen: unknown[] = [];
    await open({
      send: (args) => {
        seen.push(args);
        if (args.text === 'refuse') throw new ChatRefused('session.notSteerable', 'This turn cannot be steered right now');
        return {};
      },
    });
    const c = await client();
    expect(await c.ask(JSON.stringify(fixture.request))).toEqual(fixture.reply);
    expect(await c.ask(`{"id":18,"cmd":"send","sessionId":"${uuid}","text":"normal","steer":false}`)).toEqual({ id: 18, ok: true, data: {} });
    expect(await c.ask(`{"id":19,"cmd":"send","sessionId":"${uuid}","text":"refuse","steer":true}`)).toEqual({ id: 19, ok: false, error: 'This turn cannot be steered right now', code: 'session.notSteerable', params: {} });
    expect(seen).toEqual([
      { sessionId: fixture.request.sessionId, text: fixture.request.text, command: undefined, references: undefined, steer: true },
      { sessionId: uuid, text: 'normal', command: undefined, references: undefined, steer: false },
      { sessionId: uuid, text: 'refuse', command: undefined, references: undefined, steer: true },
    ]);
  });

  test('harnessModels answers what the controls say and a refusal reaches the client with its code', async () => {
    await open();
    const c = await client();
    expect(await c.ask('{"id":1,"cmd":"harnessModels","harness":"agy"}')).toEqual({ id: 1, ok: true, data: { harness: 'agy', models: [{ id: 'fam-low', label: 'Fam (Low)' }] } });
    modelsRefusal = 'models.timedOut';
    expect(await c.ask('{"id":2,"cmd":"harnessModels","harness":"agy"}')).toMatchObject({ id: 2, ok: false, code: 'models.timedOut', params: { harness: 'agy' } });
  });

  test('apple/Tests/Fixtures/chat-harness-models.json is what the service says: the request is valid and the reply and the refusals have the keys the app reads', async () => {
    const fixture = JSON.parse(readFileSync(fileURLToPath(new URL('../../apple/Tests/Fixtures/chat-harness-models.json', import.meta.url)), 'utf8'));
    expect(sessionsRequest.safeParse(fixture.request).success).toBe(true);
    expect(Object.keys(fixture.reply.data).sort()).toEqual(['harness', 'models']);
    for (const model of fixture.reply.data.models) expect(Object.keys(model).sort()).toEqual(['id', 'label']);
    for (const refusal of fixture.refusals) expect(Object.keys(refusal).sort()).toEqual(['code', 'error', 'id', 'ok', 'params']);
  });

  test('apple/Tests/Fixtures/chat-events-hand-backs.json is what the service stores: each handback is the bounded event of its fields, an answer is at most 4000 characters, a wake carries what it has and the notice of an end a wait answered says so', () => {
    const fixture = JSON.parse(readFileSync(fileURLToPath(new URL('../../apple/Tests/Fixtures/chat-events-hand-backs.json', import.meta.url)), 'utf8'));
    const backs = fixture.events.filter((event: { kind: string }) => event.kind === 'handback');
    expect(backs.map((event: { outcome: string }) => event.outcome)).toEqual(['ok', 'needs_you', 'ok', 'failed', 'ok']);
    for (const { id, at, ...event } of backs) {
      expect(Number.isInteger(id) && Number.isInteger(at)).toBe(true);
      expect(boundEvent(event)).toEqual({ session: event.session, title: event.title, run: event.run, outcome: event.outcome, answer: event.answer });
      expect(event.answer.length).toBeLessThanOrEqual(4000);
    }
    const wake = fixture.events.find((event: { kind: string }) => event.kind === 'wake');
    expect(Object.keys(boundEvent(wake) as object).sort()).toEqual(['answer', 'code', 'outcome', 'params', 'session', 'text', 'title']);
    const notice = fixture.events.find((event: { kind: string }) => event.kind === 'notice');
    const { id: _id, at: _at, ...event } = notice;
    const { kind: _kind, ...stored } = event;
    expect(boundEvent(event)).toEqual(stored);
    expect(stored.waited).toBe(true);
  });

  test('apple/Tests/Fixtures/chat-live-updates.json is what the service says: its requests are valid and its replies and notices have the shapes of the types', async () => {
    const fixture = JSON.parse(readFileSync(fileURLToPath(new URL('../../apple/Tests/Fixtures/chat-live-updates.json', import.meta.url)), 'utf8'));
    for (const { request, reply } of [fixture.subscribe, fixture.unsubscribeAll, fixture.subscribeFiles]) {
      expect(sessionsRequest.safeParse(request).success).toBe(true);
      expect(Object.keys(reply.data).sort()).toEqual(['cursors', 'rev']);
      expect(Object.values(reply.data.cursors).every((cursor) => Number.isInteger(cursor))).toBe(true);
    }
    expect(fixture.notices.map((notice: object) => Object.keys(notice).sort())).toEqual([['event', 'rev', 'topic'], ['cursor', 'event', 'sessionId', 'topic'], ['event', 'sessionId', 'topic']]);
  });
});

test('endCall takes the call and whole seconds', async () => {
  await open();
  const c = await client();
  expect(await c.ask(`{"id":1,"cmd":"endCall","sessionId":"${uuid}","seconds":192}`)).toEqual({ id: 1, ok: true, data: {} });
  for (const seconds of ['-1', '1.5', '"3"']) expect(await c.ask(`{"id":2,"cmd":"endCall","sessionId":"${uuid}","seconds":${seconds}}`), seconds).toMatchObject({ ok: false, code: 'request.invalid' });
});

test('tellCall takes the call and one to four sessions, and nothing else', async () => {
  await open();
  const c = await client();
  expect(await c.ask(`{"id":1,"cmd":"tellCall","sessionId":"${uuid}","about":["${uuid}"]}`)).toEqual({ id: 1, ok: true, data: { told: true } });
  for (const about of ['[]', '["../x"]', `"${uuid}"`, JSON.stringify(Array(5).fill(uuid))]) {
    expect(await c.ask(`{"id":2,"cmd":"tellCall","sessionId":"${uuid}","about":${about}}`), about).toEqual({ id: 2, ok: false, error: 'invalid request', code: 'request.invalid', params: {} });
  }
});

test('allowHost keeps a host across a restart, a second time replaces it, removeAllowedHost takes it out, and no reply or log line holds its token', async () => {
  const token = 'c0ffee'.repeat(10);
  const logged: string[] = [];
  const spies = (['log', 'info', 'warn', 'error', 'debug'] as const).map((level) => vi.spyOn(console, level).mockImplementation((...args) => void logged.push(args.join(' '))));
  const replies: unknown[] = [];
  const serverId = remoteHost.serverId;
  const allow = { cmd: 'allowHost', name: 'Mac mini', address: 'ws://mac-mini.tail1234.ts.net:47770', serverId, token };
  const golden: Record<string, { request: object; reply: unknown }> = {};
  let c: Awaited<ReturnType<typeof client>>;
  const ask = async (name: string, request: object) => {
    const { id: _, ...reply } = await c.ask(JSON.stringify({ id: 1, ...request }));
    replies.push(reply);
    golden[name] = { request, reply };
    return reply;
  };
  await open();
  c = await client();
  expect((await ask('empty', { cmd: 'allowedHosts' })).data).toEqual({ hosts: [] });
  await ask('allow', allow);
  expect(remoteHost.targets).toEqual([{ address: allow.address, token }]);
  closers.pop()!();
  await open(); // a new service over the same folder
  c = await client();
  expect((await ask('list', { cmd: 'allowedHosts' })).data.hosts).toEqual([{ serverId, name: 'Mac mini', address: allow.address, hasToken: true }]);
  const { token: _, ...open2 } = allow;
  expect((await ask('again', { ...open2, name: 'Studio', address: 'ws://127.0.0.1:47771' })).data.hosts).toEqual([{ serverId, name: 'Studio', address: 'ws://127.0.0.1:47771', hasToken: false }]);
  await ask('allow', allow);
  remoteHost.unreachable = 'token';
  expect(await ask('refused', allow)).toMatchObject({ ok: false, code: 'host.token' });
  for (const bad of [{ ...allow, extra: 1 }, { ...allow, serverId: 'mini' }, { ...allow, name: '' }, { ...allow, token: '' }, { cmd: 'allowedHosts', token }, { cmd: 'removeAllowedHost' }]) {
    const reply = await c.ask(JSON.stringify({ id: 1, ...bad }));
    expect(reply, JSON.stringify(bad)).toMatchObject({ ok: false, code: 'request.invalid' });
    replies.push(reply);
  }
  expect((await ask('remove', { cmd: 'removeAllowedHost', serverId })).data).toEqual({ hosts: [] });
  writeFileSync(sessionsPlacesOf(home()).allowedHosts, `{"hosts":"${token}"`);
  const { id: __, ...unreadable } = await c.ask('{"id":1,"cmd":"allowedHosts"}');
  expect(unreadable).toMatchObject({ ok: false, code: 'host.listUnreadable' });
  for (const spy of spies) spy.mockRestore();
  expect(JSON.stringify([replies, unreadable])).not.toContain(token);
  expect(logged.join('\n')).not.toContain(token);
  // what the app sends and reads (apple/Tests/CarrierCoreTests/Connection/AllowedHostsTests.swift); UPDATE_FIXTURES=1 rewrites it
  const json = `${JSON.stringify(golden, null, 2)}\n`;
  const file = fileURLToPath(new URL('../../apple/Tests/Fixtures/chat-allowed-hosts.json', import.meta.url));
  if (process.env.UPDATE_FIXTURES === '1') writeFileSync(file, json);
  expect(json).toBe(readFileSync(file, 'utf8'));
});

test('createSession takes what another host asks to create and nothing else', async () => {
  await open();
  const c = await client();
  const request = { task: 'do it', account: 'claude', model: 'opus', effort: 'high', project: 'App', repository: 'acme/app.web', origin: { serverId: remoteHost.serverId, sessionId: '33333333-3333-4333-8333-333333333333' }, requestId: 'r1' };
  expect(await c.ask(JSON.stringify({ id: 1, cmd: 'createSession', ...request }))).toEqual({ id: 1, ok: true, data: { args: request } });
  for (const bad of [{ options: { permissionMode: 'auto' } }, { folder: '/x' }, { origin: { serverId: 'mini', sessionId: 's' } }, { requestId: '' }, { account: undefined }, { repository: 'https://user:secret@github.com/acme/app' }, { repository: 'acme/app?token=x' }, { repository: `acme/${'a'.repeat(200)}` }]) {
    expect(await c.ask(JSON.stringify({ id: 2, cmd: 'createSession', ...request, ...bad })), JSON.stringify(bad)).toMatchObject({ ok: false, code: 'request.invalid' });
  }
});

test('firstTasks takes the ids of the sessions another host asks about and nothing else', async () => {
  await open();
  const c = await client();
  expect(await c.ask('{"id":1,"cmd":"firstTasks","sessionIds":["a","b"]}')).toEqual({ id: 1, ok: true, data: { args: { sessionIds: ['a', 'b'] } } });
  for (const bad of [{ sessionIds: [] }, { sessionIds: 'a' }, { sessionIds: [''] }, { sessionIds: ['x'.repeat(101)] }, { sessionIds: Array(1001).fill('a') }, { sessionIds: ['a'], answer: 'x' }]) {
    expect(await c.ask(JSON.stringify({ id: 2, cmd: 'firstTasks', ...bad })), JSON.stringify(bad).slice(0, 80)).toMatchObject({ ok: false, code: 'request.invalid' });
  }
});
