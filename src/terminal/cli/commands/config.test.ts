import { mkdirSync, mkdtempSync, readdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { Readable } from 'node:stream';
import { afterEach, beforeEach, expect, test, vi } from 'vitest';
import { sessionsConfigPathOf, sessionsPlacesOf, engineConfigPathOf, projectsPathOf, providersPathOf } from '../../../config/places.ts';
import { addProjects, validEngineFile, validEngineRepos } from '../../../config/testing.ts';
import { fakeEngine } from '../../../sessions/fake-engine.ts';
import { realClock } from '../../../orchestration/clock.ts';
import { createAttachmentUploads } from '../../../sessions/attachment-uploads.ts';
import { createChangeHub } from '../../../sessions/changes.ts';
import { startSessionsServer, type ChatControls } from '../../../sessions/server.ts';
import { ConfigRefused } from '../../../config/engine-edit.ts';
import { configCommand } from './config.ts';

let folder: string;
let written: string[];
let closers: (() => void)[];
beforeEach(() => {
  folder = mkdtempSync(join(tmpdir(), 'cc-')); // short: a socket path holds 103 bytes on macOS
  written = [];
  closers = [];
  addProjects(folder, [...validEngineRepos, 'new/one']);
  vi.spyOn(process.stdout, 'write').mockImplementation((text) => (written.push(String(text)), true));
});
afterEach(() => {
  for (const close of closers) close();
  rmSync(folder, { recursive: true, force: true });
  vi.restoreAllMocks();
});

const file = () => sessionsConfigPathOf(folder);
const run = (stdin: string) => configCommand(folder, Readable.from([stdin]));
const printed = () => {
  expect(written).toHaveLength(1);
  expect(written[0]!.endsWith('\n') && written[0]!.indexOf('\n') === written[0]!.length - 1).toBe(true); // one line
  return JSON.parse(written[0]!);
};
const request = (changes: object) => JSON.stringify({ cmd: 'editSessionsSettings', changes });

test('with no host, a request on standard input writes the file and prints the reply as one line, exit 0', async () => {
  mkdirSync(folder, { recursive: true });
  writeFileSync(file(), '{ "projectsFolder": "/mine", "deleteAfterDays": 60 }');
  expect(await run(request({ archiveAfterDays: 7, deleteAfterDays: null }))).toBe(0);
  expect(printed()).toEqual({ ok: true, data: { saved: { archiveAfterDays: 7 } } });
  expect(JSON.parse(readFileSync(file(), 'utf8'))).toEqual({ projectsFolder: '/mine', archiveAfterDays: 7 });
});

test.each([['not json'], ['{"cmd":"nope","changes":{}}'], ])('standard input %j exits 2 and writes nothing', async (stdin) => {
  expect(await run(stdin)).toBe(2);
  expect(printed()).toMatchObject({ ok: false, code: expect.stringMatching(/^request\./) });
  expect(() => readFileSync(file())).toThrow();
});

async function owner(controls: Partial<ChatControls>) {
  const stateDir = sessionsPlacesOf(folder).state;
  mkdirSync(stateDir, { recursive: true });
  const server = await startSessionsServer({ stateDir, startedAt: 1, controls: controls as ChatControls, changes: createChangeHub({ clock: realClock, cursorOf: () => undefined, watchedChanged: () => {}, watchFiles: () => undefined, offersRev: () => '', projectsRev: () => '', engineConfigRev: () => '' }), uploads: createAttachmentUploads(folder), stop: async () => {}, clients: { joined() {}, left() {} } });
  closers.push(server.close);
}

// `engine.json`: the same command; the sessions service owns it and the engine, which only reloads, is asked after a write (ADR 0067).
const engineFile = () => engineConfigPathOf(folder);
const engineRequest = (cmd: string, fields: object) => JSON.stringify({ cmd, ...fields });

test('with no engine, watchProject and unwatchProject write engine.json with the same code and print one line with engine notRunning', async () => {
  writeFileSync(engineFile(), JSON.stringify(validEngineFile));
  expect(await run(engineRequest('watchProject', { repo: 'new/one' }))).toBe(0);
  expect(printed()).toEqual({ ok: true, data: { saved: { repos: [...validEngineFile.repos, { name: 'new/one' }] }, engine: 'notRunning' } });
  written.length = 0;
  expect(await run(engineRequest('unwatchProject', { repo: 'AshuLab/carrier' }))).toBe(0);
  expect(printed()).toEqual({ ok: true, data: { saved: { repos: [validEngineFile.repos[1], { name: 'new/one' }] }, engine: 'notRunning' } });
  expect(JSON.parse(readFileSync(engineFile(), 'utf8')).repos).toEqual([validEngineFile.repos[1], { name: 'new/one' }]);
});

test('with no host but an engine answering, editSkills writes engine.json here and asks the engine to reload, which it says applied', async () => {
  writeFileSync(engineFile(), JSON.stringify(validEngineFile));
  const engine = await fakeEngine(folder, 'applied');
  closers.push(engine.close);
  expect(await run(engineRequest('editSkills', { role: 'author', skills: { ship: 'my-ship' } }))).toBe(0);
  expect(printed()).toMatchObject({ ok: true, data: { engine: 'applied' } });
  expect(engine.reloads).toBe(1);
  expect(JSON.parse(readFileSync(engineFile(), 'utf8')).agents.author.skills).toEqual({ ship: 'my-ship' });
});

test('with no host, listSkills reads engine.json here and a role it does not hold is refused naming it, exit 1', async () => {
  writeFileSync(engineFile(), JSON.stringify(validEngineFile));
  expect(await run(engineRequest('listSkills', { role: { extraReviewer: 'ghost' } }))).toBe(1);
  expect(printed()).toEqual({ ok: false, error: 'There is no extra reviewer “ghost” in engine.json.', code: 'config.problem', params: { path: 'agents.extraReviewers.ghost', problem: 'noEntry' } });
});

test('with no host, createSkill refuses a name that is not valid, naming the rule, exit 1, before anything is written', async () => {
  writeFileSync(engineFile(), JSON.stringify(validEngineFile));
  expect(await run(engineRequest('createSkill', { name: 'my-ship\n', description: 'd', instructions: 'i' }))).toBe(1);
  expect(printed()).toMatchObject({ ok: false, code: 'config.problem', params: { path: 'name', problem: 'invalidName' } });
});

test('with no engine, editBehavior writes the values, a default one taken out, and says notRunning', async () => {
  writeFileSync(engineFile(), JSON.stringify(validEngineFile));
  expect(await run(engineRequest('editBehavior', { changes: { logLevel: 'debug', limits: { maxReviews: 5 } } }))).toBe(0);
  expect(printed()).toEqual({ ok: true, data: { saved: { logLevel: 'debug' }, engine: 'notRunning' } });
  expect(JSON.parse(readFileSync(engineFile(), 'utf8'))).toEqual({ ...validEngineFile, logLevel: 'debug', limits: { maxLeadRounds: 2 } });
});

test.each([
  [{ cmd: 'editRepoRole', repo: 'acme/web', role: 'reviewer', fields: { model: 'a' } }, (file: any) => file.repos[1].agents.reviewer, { model: 'a' }],
  [{ cmd: 'editPersona', role: 'author', name: 'Ada', prompt: null }, (file: any) => file.agents.author.persona, { name: 'Ada' }],
  [{ cmd: 'setLeadReviewer', draft: null }, (file: any) => file.agents.leadReviewer, undefined],
  [{ cmd: 'setOrchestratorProfile', name: null }, (file: any) => file.orchestratorProfile, undefined],
])('with no engine, %o writes engine.json with the same code and says notRunning', async (request, read, expected) => {
  writeFileSync(engineFile(), JSON.stringify(validEngineFile));
  expect(await run(JSON.stringify(request))).toBe(0);
  expect(printed()).toMatchObject({ ok: true, data: { engine: 'notRunning' } });
  expect(read(JSON.parse(readFileSync(engineFile(), 'utf8')))).toEqual(expected);
});

test.each([
  [{ cmd: 'editRole', role: { extraReviewer: 'sec' }, changes: { name: 'Security', type: 'appsec', model: 'm2' } }, (entry: any) => entry, { type: 'appsec', name: 'Security', profile: 'reviewer-bot', provider: 'claude', model: 'm2' }],
  [{ cmd: 'editFailover', role: { extraReviewer: 'sec' }, first: { provider: 'codex' }, second: null }, (entry: any) => entry.failover, [{ provider: 'codex' }]],
])('with no engine, %o writes the entry of the extra reviewer', async (request, read, expected) => {
  const sec = { type: 'security', name: 'Sec', profile: 'reviewer-bot', provider: 'claude', model: 'opus' };
  writeFileSync(engineFile(), JSON.stringify({ ...validEngineFile, agents: { ...validEngineFile.agents, extraReviewers: { sec } } }));
  expect(await run(JSON.stringify(request))).toBe(0);
  expect(printed()).toMatchObject({ ok: true, data: { engine: 'notRunning' } });
  expect(read(JSON.parse(readFileSync(engineFile(), 'utf8')).agents.extraReviewers.sec)).toEqual(expected);
});

test('with no engine, removeExtraReviewer takes the reviewer out of engine.json and says notRunning', async () => {
  const sec = { type: 'security', name: 'Sec', profile: 'reviewer-bot', provider: 'claude', model: 'opus' };
  writeFileSync(engineFile(), JSON.stringify({ ...validEngineFile, agents: { ...validEngineFile.agents, extraReviewers: { sec } } }));
  expect(await run(JSON.stringify({ cmd: 'removeExtraReviewer', key: 'sec' }))).toBe(0);
  expect(printed()).toEqual({ ok: true, data: { saved: {}, engine: 'notRunning' } });
  expect(JSON.parse(readFileSync(engineFile(), 'utf8'))).toEqual(validEngineFile);
});

test('with no engine, setRepoExtraReviewers writes the repo\'s own list and says notRunning', async () => {
  const sec = { type: 'security', name: 'Sec', profile: 'reviewer-bot', provider: 'claude', model: 'opus' };
  writeFileSync(engineFile(), JSON.stringify(validEngineFile));
  expect(await run(JSON.stringify({ cmd: 'setRepoExtraReviewers', repo: 'acme/web', reviewers: { sec } }))).toBe(0);
  expect(printed()).toMatchObject({ ok: true, data: { engine: 'notRunning' } });
  expect(JSON.parse(readFileSync(engineFile(), 'utf8')).repos[1].agents.extraReviewers).toEqual({ sec });
});

test('a refused skills change prints the stage and the rule, exits 1 and leaves the file as it was', async () => {
  const text = JSON.stringify(validEngineFile);
  writeFileSync(engineFile(), text);
  expect(await run(engineRequest('editSkills', { role: 'reviewer', skills: { review: '/' } }))).toBe(1);
  expect(printed()).toMatchObject({ ok: false, code: 'config.problem', params: { path: 'agents.reviewer.skills.review.review', problem: 'invalid' } });
  expect(readFileSync(engineFile(), 'utf8')).toBe(text);
});

test.each([
  ['editFailover', { role: 'author', first: { provider: 'codex' }, second: null }],
  ['setOrchestratorProfile', { name: 'x' }],
])('with the sessions service answering, %s is forwarded to it, its reply is printed and nothing is written here', async (cmd, fields) => {
  const seen: unknown[] = [];
  const reply = { saved: {}, engine: 'notRunning' };
  await owner({ [cmd]: async (args: unknown) => (seen.push(args), reply) });
  expect(await run(engineRequest(cmd, fields))).toBe(0);
  expect(seen).toEqual([fields]);
  expect(printed()).toEqual({ ok: true, data: reply });
  expect(() => readFileSync(engineFile())).toThrow();
});

test('a refused engine.json change prints the refusal with its code and params, leaves the file as it was and exits 1', async () => {
  const text = JSON.stringify(validEngineFile);
  writeFileSync(engineFile(), text);
  expect(await run(engineRequest('setWatchedRepos', { repos: ['a/b', 'nope'] }))).toBe(1);
  expect(printed()).toEqual({ ok: false, error: 'nope must be owner/name', code: 'config.problem', params: { path: 'repos[1]', problem: 'notARepo' } });
  expect(readFileSync(engineFile(), 'utf8')).toBe(text);
});

test('with no host but an engine answering, addExtraReviewer writes engine.json here and asks the engine to reload', async () => {
  writeFileSync(engineFile(), JSON.stringify(validEngineFile));
  const engine = await fakeEngine(folder, 'applied');
  closers.push(engine.close);
  expect(await run(engineRequest('addExtraReviewer', { draft: { name: 'Sec', type: 'security', identity: { kind: 'gh' }, provider: 'claude', model: 'opus' } }))).toBe(0);
  expect(printed()).toMatchObject({ ok: true, data: { engine: 'applied' } });
  expect(engine.reloads).toBe(1);
  expect(Object.keys(JSON.parse(readFileSync(engineFile(), 'utf8')).agents.extraReviewers)).toEqual(['sec']);
});

test("the host's refusal of a value of engine.json is printed with its code and params, exit 1", async () => {
  await owner({ editBehavior: async () => { throw new ConfigRefused('config.problem', 'Must be 1 or more', { path: 'limits.maxReviews', problem: 'tooSmall' }); } });
  expect(await run(engineRequest('editBehavior', { changes: { limits: { maxReviews: 0 } } }))).toBe(1);
  expect(printed()).toEqual({ ok: false, error: 'Must be 1 or more', code: 'config.problem', params: { path: 'limits.maxReviews', problem: 'tooSmall' } });
});

// providers.json: the five requests, with no host answering, write the file with the same codes (the table of src/sessions/server.test.ts, through standard input)
const accountsFile = () => providersPathOf(folder);
const seedAccounts = (value: unknown) => (mkdirSync(folder, { recursive: true }), writeFileSync(accountsFile(), JSON.stringify(value)));
const handWritten = { providers: { claude: { harness: 'claude', model: 'mine' }, codex: { harness: 'codex' } }, textGenerators: { hand: { kind: 'ollama', model: 'x' } } };

test.each([
  [{ cmd: 'setAccounts', accounts: [{ name: 'agy', harness: 'agy' }] }, { providers: { ...handWritten.providers, agy: { harness: 'agy' } }, textGenerators: handWritten.textGenerators }],
  [{ cmd: 'setTextGenerator', choice: { server: 'lmstudio', model: 'gemma' } }, { ...handWritten, textGenerators: { hand: handWritten.textGenerators.hand, lmstudio: { kind: 'lmstudio', model: 'gemma' } }, textGenerator: 'lmstudio' }],
])('with no host and no engine, %o writes providers.json and prints the saved part with engine notRunning, exit 0', async (request, after) => {
  seedAccounts(handWritten);
  writeFileSync(sessionsConfigPathOf(folder), '{"agents":{}}');
  expect(await run(JSON.stringify(request))).toBe(0);
  expect(printed()).toMatchObject({ ok: true, data: { engine: 'notRunning' } });
  expect(JSON.parse(readFileSync(accountsFile(), 'utf8'))).toEqual(after);
});

test.each([
  [{ cmd: 'editAccount', name: 'ghost', changes: {} }, 'account.missing'],
])('with no host, %o is refused with %s, exit 1, and the file is left as it was', async (request, code) => {
  seedAccounts(handWritten);
  const text = readFileSync(accountsFile(), 'utf8');
  expect(await run(JSON.stringify(request))).toBe(1);
  expect(printed()).toMatchObject({ ok: false, code });
  expect(readFileSync(accountsFile(), 'utf8')).toBe(text);
});

test('when this process writes providers.json it asks the engine, and says applied or refused with the engine\'s reason', async () => {
  seedAccounts(handWritten);
  const applied = await fakeEngine(folder, 'applied');
  closers.push(applied.close);
  expect(await run(JSON.stringify({ cmd: 'addAccount', account: { name: 'one', harness: 'codex' } }))).toBe(0);
  expect(printed()).toMatchObject({ ok: true, data: { engine: 'applied' } });
  expect(applied.reloads).toBe(1);
  applied.close();
  rmSync(join(folder, 'engine'), { recursive: true });
  written.length = 0;
  const reason = { error: 'agents.author.provider: bad', code: 'config.problem', params: { path: 'agents.author.provider', problem: 'providerNotDeclared' } };
  closers.push((await fakeEngine(folder, reason)).close);
  expect(await run(JSON.stringify({ cmd: 'removeAccount', name: 'one' }))).toBe(0);
  expect(printed()).toEqual({ ok: true, data: { saved: { providers: {} }, engine: 'refused', engineReason: reason } });
});

// Every request of the `config` capability for a project, with no host answering: the file after it, from a scratch Carrier folder.
const projectsFile = () => projectsPathOf(folder);
const alpha = { path: '/w/alpha', name: 'alpha', origin: 'cloned', tags: ['a'], icon: { color: 'blue', image: 'a.png' }, defaults: { agent: 'claude', model: 'opus' }, actions: [{ name: 'Setup', command: 'make', when: 'afterClone' }] };
const beta = { path: '/w/beta', origin: 'added' };
const seedProjects = () => (mkdirSync(folder, { recursive: true }), writeFileSync(projectsFile(), JSON.stringify({ projects: [alpha, beta] })));
const after = (change: (entries: Record<string, unknown>[]) => unknown) => change(JSON.parse(readFileSync(projectsFile(), 'utf8')).projects);

test('with no host, setProjectIconImage keeps the image in the sessions folder and points the entry at it, and a refused image keeps nothing', async () => {
  seedProjects();
  const png = Buffer.concat([Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]), Buffer.from('x')]).toString('base64');
  expect(await run(JSON.stringify({ cmd: 'setProjectIconImage', path: '/w/beta', mime: 'image/png', data: png }))).toBe(0);
  const name = after((p) => (p[1]!.icon as { image: string }).image) as string;
  expect(name).toMatch(/^[0-9a-f-]{36}\.png$/);
  expect(readFileSync(join(sessionsPlacesOf(folder).icons, name))).toEqual(Buffer.from(png, 'base64'));
  written.length = 0;
  expect(await run(JSON.stringify({ cmd: 'setProjectIconImage', path: '/w/beta', mime: 'image/jpeg', data: png }))).toBe(1);
  expect(printed()).toMatchObject({ ok: false, code: 'project.imageNotAllowed' });
  expect(readdirSync(sessionsPlacesOf(folder).icons)).toEqual([name]);
});

test('with no host, cleanProjectWorktrees and deleteProjectFolder are refused in words, exit 1, and touch nothing: only the sessions service knows which worktrees are open', async () => {
  seedProjects();
  const text = readFileSync(projectsFile(), 'utf8');
  expect(await run(JSON.stringify({ cmd: 'deleteProjectFolder', path: '/w/alpha' }))).toBe(1);
  expect(printed()).toMatchObject({ ok: false, code: 'project.needsService' });
  written.length = 0;
  expect(await run(JSON.stringify({ cmd: 'cleanProjectWorktrees', folder: '/w/alpha' }))).toBe(1);
  expect(printed()).toMatchObject({ ok: false, code: 'project.needsService' });
  expect(readFileSync(projectsFile(), 'utf8')).toBe(text);
});
