import { mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { homedir, tmpdir } from 'node:os';
import { join } from 'node:path';
import { afterEach, beforeEach, expect, test, vi } from 'vitest';
import { sessionsConfigPathOf } from '../config/places.ts';
import { ChatRefused } from './runner.ts';
import { editSessionsSettings, getSessionsSettings, sessionsConfigProblem, loadSessionsConfig, readSessionsConfig } from './config.ts';

let folder: string;
beforeEach(() => {
  folder = mkdtempSync(join(tmpdir(), 'cfg-'));
  vi.stubEnv('CARRIER_HOME', folder);
});
afterEach(() => {
  rmSync(folder, { recursive: true, force: true });
  vi.unstubAllEnvs();
});

const errorsOf = (user: unknown) => {
  const result = loadSessionsConfig(user, folder);
  if (result.ok) throw new Error('expected errors');
  return result.errors;
};
const write = (text: string) => writeFileSync(sessionsConfigPathOf(), text);

test('without the file, or with an empty one, every setting has its default', () => {
  const defaults = {
    agents: undefined,
    projectsFolder: join(folder, 'projects'),
    githubCallTimeoutSeconds: 30,
    logLevel: 'info',
    archiveAfterDays: 15,
    deleteAfterDays: 30,
    worktreeStart: 'remote',
    idleCloseMinutes: 10,
    worktreeCleanup: { afterPrMerged: true, afterInactiveDays: 14 },
    newSession: { agent: '', model: '', effort: '', access: {}, workIn: 'baseFolder' },
  };
  expect(readSessionsConfig()).toEqual({ ok: true, settings: defaults });
  write('{}');
  expect(readSessionsConfig()).toEqual({ ok: true, settings: defaults });
});

test('a key that is set replaces its default, agents in the order written and `~/` expanded', () => {
  const agents = { zed: { account: 'codex' }, work: { account: 'claude-work', model: 'opus', options: { permissionMode: 'plan' } } };
  write(JSON.stringify({ agents, projectsFolder: '~/Projects', githubCallTimeoutSeconds: 5, logLevel: 'debug', archiveAfterDays: 7, deleteAfterDays: 'never', worktreeStart: 'local', idleCloseMinutes: 30, worktreeCleanup: { afterPrMerged: true, afterInactiveDays: 3 }, newSession: { agent: 'work', model: 'opus', effort: 'high', access: { permissionMode: 'plan' }, workIn: 'newWorktree' } }));
  expect(readSessionsConfig()).toEqual({
    ok: true,
    settings: { agents: [{ name: 'zed', account: 'codex' }, { name: 'work', ...agents.work }], projectsFolder: join(homedir(), 'Projects'), githubCallTimeoutSeconds: 5, logLevel: 'debug', archiveAfterDays: 7, deleteAfterDays: 'never', worktreeStart: 'local', idleCloseMinutes: 30, worktreeCleanup: { afterPrMerged: true, afterInactiveDays: 3 }, newSession: { agent: 'work', model: 'opus', effort: 'high', access: { permissionMode: 'plan' }, workIn: 'newWorktree' } },
  });
  expect(loadSessionsConfig({ worktreeCleanup: { afterPrMerged: false } }, folder)).toMatchObject({ ok: true, settings: { worktreeCleanup: { afterPrMerged: false, afterInactiveDays: 14 } } });
  expect(loadSessionsConfig({ worktreeCleanup: { afterInactiveDays: 'never' } }, folder)).toMatchObject({ ok: true, settings: { worktreeCleanup: { afterPrMerged: true, afterInactiveDays: 'never' } } });
  expect(loadSessionsConfig({ agents: {} }, folder)).toMatchObject({ ok: true, settings: { agents: [] } }); // none, not the defaults
});

test('an unknown key, a wrong type or a bad value is an error naming the key', () => {
  expect(errorsOf({ root: '/x' }).map((e) => e.path)).toEqual(['(root)']);
  expect(errorsOf({ githubCallTimeoutSeconds: '30' }).map((e) => e.path)).toEqual(['githubCallTimeoutSeconds']);
  for (const githubCallTimeoutSeconds of [0, -1, 1.5]) expect(errorsOf({ githubCallTimeoutSeconds }).map((e) => e.path)).toEqual(['githubCallTimeoutSeconds']);
  for (const worktreeStart of ['origin', 'Remote', '', true, null, 1]) expect(errorsOf({ worktreeStart }).map((e) => e.path)).toEqual(['worktreeStart']);
  expect(errorsOf({ worktreeStart: 'origin' })[0]!.message).toContain('remote');
  for (const idleCloseMinutes of [0, 5, 15, 120, '30', null, true, 10.5]) expect(errorsOf({ idleCloseMinutes }).map((e) => e.path)).toEqual(['idleCloseMinutes']);
  expect(errorsOf({ idleCloseMinutes: 15 })[0]!.message).toMatch(/10|30|60/);
  expect(errorsOf({ logLevel: 'loud' }).map((e) => e.path)).toEqual(['logLevel']);
  for (const afterInactiveDays of [0, -1, 1.5, '3', null]) expect(errorsOf({ worktreeCleanup: { afterInactiveDays } }).map((e) => e.path)).toEqual(['worktreeCleanup.afterInactiveDays']);
  expect(errorsOf({ worktreeCleanup: { afterPrMerged: 'yes' } }).map((e) => e.path)).toEqual(['worktreeCleanup.afterPrMerged']);
  expect(errorsOf({ worktreeCleanup: { onMerge: true } }).map((e) => e.path)).toEqual(['worktreeCleanup']);
  for (const projectsFolder of ['', 'relative/dir', './x', '~other/dir', 5]) expect(errorsOf({ projectsFolder }).map((e) => e.path)).toEqual(['projectsFolder']);
  expect(errorsOf({ projectsFolder: 'x' })[0]!.message).toContain('absolute');
  const one = (agent: object, name = 'a') => errorsOf({ agents: { [name]: agent } });
  expect(one({ account: 'claude', extra: 1 }).map((e) => e.path)).toEqual(['agents.a']);
  expect(one({ account: '' }).map((e) => e.path)).toEqual(['agents.a.account']);
  expect(one({}).map((e) => e.path)).toEqual(['agents.a.account']);
  for (const name of ['Work', 'my agent', '1st', '-x']) expect(one({ account: 'claude' }, name).map((e) => e.path.startsWith('agents'))).toEqual([true]);
});

test('an agent that still has harness or command is refused naming the key and the account that replaces it', () => {
  const errors = errorsOf({ agents: { a: { account: 'claude', harness: 'claude', command: '/opt/claude' } } });
  expect(errors.map((e) => e.path)).toEqual(['agents.a.harness', 'agents.a.command']);
  for (const e of errors) expect(e.message).toContain('providers.json');
  expect(loadSessionsConfig({ agents: { work: { account: 'claude-work', model: 'opus' } } }, folder)).toEqual({ ok: true, settings: expect.objectContaining({ agents: [{ name: 'work', account: 'claude-work', model: 'opus' }] }) });
});

test('the session ages default to 15 and 30, and one key alone takes the other\'s default', () => {
  expect(loadSessionsConfig({ archiveAfterDays: 5 }, folder)).toMatchObject({ ok: true, settings: { archiveAfterDays: 5, deleteAfterDays: 30 } });
  expect(loadSessionsConfig({ deleteAfterDays: 60 }, folder)).toMatchObject({ ok: true, settings: { archiveAfterDays: 15, deleteAfterDays: 60 } });
  expect(loadSessionsConfig({ archiveAfterDays: 'never', deleteAfterDays: 'never' }, folder)).toMatchObject({ ok: true, settings: { archiveAfterDays: 'never', deleteAfterDays: 'never' } });
});

test('a session age that is not a whole number of days or "never" is an error naming its key', () => {
  for (const key of ['archiveAfterDays', 'deleteAfterDays']) {
    for (const value of [0, -1, 1.5, '15', null, '', 'Never']) expect(errorsOf({ [key]: value }).map((e) => e.path)).toEqual([key]);
  }
});

test('the delete age must be greater than the archive age when both are numbers, reported on deleteAfterDays', () => {
  expect(errorsOf({ archiveAfterDays: 30, deleteAfterDays: 30 }).map((e) => e.path)).toEqual(['deleteAfterDays']);
  expect(errorsOf({ archiveAfterDays: 15, deleteAfterDays: 10 }).map((e) => e.path)).toEqual(['deleteAfterDays']);
  expect(errorsOf({ archiveAfterDays: 40 }).map((e) => e.path)).toEqual(['deleteAfterDays']); // against the default 30
  expect(loadSessionsConfig({ archiveAfterDays: 'never', deleteAfterDays: 5 }, folder)).toMatchObject({ ok: true });
  expect(loadSessionsConfig({ archiveAfterDays: 5, deleteAfterDays: 'never' }, folder)).toMatchObject({ ok: true });
});

test('a file that is not JSON is an error that says so, and the message names the file and the key', () => {
  write('{ nope');
  const result = readSessionsConfig();
  expect(result).toMatchObject({ ok: false, errors: [{ path: '(file)', message: expect.stringContaining('not valid JSON') }] });
  write('{"githubCallTimeoutSeconds": 0}');
  const bad = readSessionsConfig();
  if (bad.ok) throw new Error('expected errors');
  expect(sessionsConfigProblem(folder, bad.errors)).toContain(`${join(folder, 'sessions.json')}:\n  githubCallTimeoutSeconds:`);
});

// `newSession`: what a new session opens with (ADR 0080, step 4). A value that is wrong is the built-in default, so a host never fails to start for it, and a write never puts the default back.
const builtIn = { agent: '', model: '', effort: '', access: {}, workIn: 'baseFolder' };
const newSessionOf = (user: unknown) => {
  const result = loadSessionsConfig(user, folder);
  if (result.ok === false) throw new Error('expected settings');
  return result.settings.newSession;
};

test('a wrong value of newSession is its built-in default and the others are kept, an object that is not one is all of them', () => {
  expect(newSessionOf({ newSession: { agent: 'work', workIn: 'somewhere', model: 5, effort: '', access: { permissionMode: 'plan', bad: 1 } } })).toEqual({ ...builtIn, agent: 'work' });
  expect(newSessionOf({ newSession: { agent: 'work', workIn: 'newWorktree' } })).toEqual({ ...builtIn, agent: 'work', workIn: 'newWorktree' });
  for (const newSession of ['work', 5, null, [1], { agnet: 'work' }, { agent: 'work', extra: true }]) expect(newSessionOf({ newSession })).toEqual(builtIn);
  expect(newSessionOf({ newSession: { access: { permissionMode: 'x'.repeat(201) } } })).toEqual(builtIn);
});

test('editing keeps the keys of the file, replaces newSession whole, and refuses a wrong field naming it, leaving the file as it was', () => {
  write(JSON.stringify({ projectsFolder: '/where', newSession: { agent: 'old', model: 'x' }, worktreeStart: 'local' }));
  expect(editSessionsSettings({ newSession: { agent: 'work', access: { permissionMode: 'plan' }, workIn: 'newWorktree' } }, folder)).toEqual({ saved: { newSession: { agent: 'work', access: { permissionMode: 'plan' }, workIn: 'newWorktree' } } });
  expect(JSON.parse(readFileSync(sessionsConfigPathOf(), 'utf8'))).toEqual({ projectsFolder: '/where', worktreeStart: 'local', newSession: { agent: 'work', access: { permissionMode: 'plan' }, workIn: 'newWorktree' } });
  const text = readFileSync(sessionsConfigPathOf(), 'utf8');
  for (const [newSession, path] of [[{ workIn: 'elsewhere' }, 'newSession.workIn'], [{ agent: '' }, 'newSession.agent'], [{ access: { permissionMode: 1 } }, 'newSession.access.permissionMode'], [{ agnet: 'x' }, 'newSession']] as const) {
    expect(() => editSessionsSettings({ newSession }, folder)).toThrow(expect.objectContaining({ code: 'config.problem', params: expect.objectContaining({ path }) }));
  }
  expect(readFileSync(sessionsConfigPathOf(), 'utf8')).toBe(text);
  expect(editSessionsSettings({ newSession: null }, folder)).toEqual({ saved: {} });
  expect(JSON.parse(readFileSync(sessionsConfigPathOf(), 'utf8'))).toEqual({ projectsFolder: '/where', worktreeStart: 'local' });
});

test('a bad newSession in the file is not written back when another key is edited, and a file that is not an object is never overwritten', () => {
  write(JSON.stringify({ newSession: { workIn: 'somewhere', agent: 'work' } }));
  editSessionsSettings({ archiveAfterDays: 7 }, folder);
  expect(JSON.parse(readFileSync(sessionsConfigPathOf(), 'utf8'))).toEqual({ newSession: { workIn: 'somewhere', agent: 'work' }, archiveAfterDays: 7 });
  write('[1]');
  expect(() => editSessionsSettings({ newSession: { agent: 'work' } }, folder)).toThrow(ChatRefused);
  expect(readFileSync(sessionsConfigPathOf(), 'utf8')).toBe('[1]');
});

test('getSessionsSettings says the settings with the defaults in, and refuses a file that does not match as the host would not start on it', () => {
  expect(getSessionsSettings(folder)).toEqual({ settings: { archiveAfterDays: 15, deleteAfterDays: 30, worktreeStart: 'remote', idleCloseMinutes: 10, newSession: builtIn } });
  write(JSON.stringify({ deleteAfterDays: 'never', newSession: { agent: 'work', workIn: 'nope' } }));
  expect(getSessionsSettings(folder)).toEqual({ settings: { archiveAfterDays: 15, deleteAfterDays: 'never', worktreeStart: 'remote', idleCloseMinutes: 10, newSession: { ...builtIn, agent: 'work' } } });
  write('{ nope');
  expect(() => getSessionsSettings(folder)).toThrow(expect.objectContaining({ code: 'config.problem', params: { path: '(file)', problem: 'invalid' } }));
  write(JSON.stringify({ worktreeStart: 'origin' }));
  expect(() => getSessionsSettings(folder)).toThrow(expect.objectContaining({ code: 'config.problem', params: { path: 'worktreeStart', problem: 'invalid' } }));
});
