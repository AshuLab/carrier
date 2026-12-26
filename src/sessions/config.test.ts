import { mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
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

test('the scratch ages default to 3 and 7, each key alone takes the other\'s default, and the common ages are not theirs', () => {
  expect(loadSessionsConfig({}, folder)).toMatchObject({ ok: true, settings: { scratchArchiveAfterDays: 3, scratchDeleteAfterDays: 7, archiveAfterDays: 15, deleteAfterDays: 30 } });
  expect(loadSessionsConfig({ scratchArchiveAfterDays: 2 }, folder)).toMatchObject({ ok: true, settings: { scratchArchiveAfterDays: 2, scratchDeleteAfterDays: 7, archiveAfterDays: 15 } });
  expect(loadSessionsConfig({ scratchDeleteAfterDays: 20, archiveAfterDays: 5 }, folder)).toMatchObject({ ok: true, settings: { scratchArchiveAfterDays: 3, scratchDeleteAfterDays: 20, archiveAfterDays: 5, deleteAfterDays: 30 } });
  expect(loadSessionsConfig({ scratchArchiveAfterDays: 'never', scratchDeleteAfterDays: 'never' }, folder)).toMatchObject({ ok: true, settings: { scratchArchiveAfterDays: 'never', scratchDeleteAfterDays: 'never' } });
  expect(loadSessionsConfig({ scratchArchiveAfterDays: 'never' }, folder)).toMatchObject({ ok: true }); // with never on either side there is no rule between them
  expect(loadSessionsConfig({ scratchDeleteAfterDays: 'never' }, folder)).toMatchObject({ ok: true });
});

test('a scratch delete age that is not greater than the archive one is refused naming the field, like the common pair, and the two pairs do not judge each other', () => {
  const problems = (user: object) => {
    const result = loadSessionsConfig(user, folder);
    return result.ok ? [] : result.errors;
  };
  expect(problems({ scratchArchiveAfterDays: 5, scratchDeleteAfterDays: 5 })).toEqual([{ path: 'scratchDeleteAfterDays', message: 'must be greater than scratchArchiveAfterDays' }]);
  expect(problems({ scratchArchiveAfterDays: 8 })).toEqual([{ path: 'scratchDeleteAfterDays', message: 'must be greater than scratchArchiveAfterDays' }]); // the default 7 it takes
  expect(problems({ scratchDeleteAfterDays: 3 }).map((e) => e.path)).toEqual(['scratchDeleteAfterDays']);
  expect(problems({ archiveAfterDays: 40 }).map((e) => e.path)).toEqual(['deleteAfterDays']);
  expect(problems({ scratchArchiveAfterDays: 20, scratchDeleteAfterDays: 25, archiveAfterDays: 2, deleteAfterDays: 3 })).toEqual([]); // a scratch pair longer than the common one is its own business
  for (const bad of [0, -1, 1.5, '3', null]) expect(problems({ scratchArchiveAfterDays: bad }).map((e) => e.path)).toEqual(['scratchArchiveAfterDays']);
  expect(problems({ scratchDeleteAfterDays: 0 }).map((e) => e.path)).toEqual(['scratchDeleteAfterDays']);
});

test('a settings request changes the scratch keys and a pair that is not in order is refused with the field, leaving the file as it was', () => {
  expect(editSessionsSettings({ scratchArchiveAfterDays: 2, scratchDeleteAfterDays: 'never' }, folder)).toEqual({ saved: { scratchArchiveAfterDays: 2, scratchDeleteAfterDays: 'never' } });
  expect(JSON.parse(readFileSync(sessionsConfigPathOf(), 'utf8'))).toEqual({ scratchArchiveAfterDays: 2, scratchDeleteAfterDays: 'never' });
  expect(getSessionsSettings(folder)).toMatchObject({ settings: { scratchArchiveAfterDays: 2, scratchDeleteAfterDays: 'never', archiveAfterDays: 15, deleteAfterDays: 30 } });
  const text = readFileSync(sessionsConfigPathOf(), 'utf8');
  expect(() => editSessionsSettings({ scratchDeleteAfterDays: 2 }, folder)).toThrow(expect.objectContaining({ code: 'config.problem', params: expect.objectContaining({ path: 'scratchDeleteAfterDays' }) }));
  expect(readFileSync(sessionsConfigPathOf(), 'utf8')).toBe(text);
  expect(editSessionsSettings({ scratchArchiveAfterDays: null, scratchDeleteAfterDays: null }, folder)).toEqual({ saved: {} }); // null puts the default back
  expect(getSessionsSettings(folder)).toMatchObject({ settings: { scratchArchiveAfterDays: 3, scratchDeleteAfterDays: 7 } });
});

test('the person\'s instructions are saved, read and removed, and more than 2000 characters are refused', () => {
  expect(getSessionsSettings(folder)).toMatchObject({ settings: { instructions: '' } });
  const longest = 'a'.repeat(2000);
  expect(editSessionsSettings({ instructions: longest }, folder)).toEqual({ saved: { instructions: longest } });
  expect(getSessionsSettings(folder)).toMatchObject({ settings: { instructions: longest } });
  expect(() => editSessionsSettings({ instructions: `${longest}a` }, folder)).toThrow(expect.objectContaining({ code: 'config.problem', params: expect.objectContaining({ path: 'instructions' }) }));
  expect(getSessionsSettings(folder)).toMatchObject({ settings: { instructions: longest } });
  expect(editSessionsSettings({ instructions: null }, folder)).toEqual({ saved: {} });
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
  expect(getSessionsSettings(folder)).toEqual({ settings: { archiveAfterDays: 15, deleteAfterDays: 30, scratchArchiveAfterDays: 3, scratchDeleteAfterDays: 7, callDeleteAfterDays: 30, worktreeStart: 'remote', idleCloseMinutes: 10, newSession: builtIn, instructions: '' } });
  write(JSON.stringify({ deleteAfterDays: 'never', newSession: { agent: 'work', workIn: 'nope' } }));
  expect(getSessionsSettings(folder)).toEqual({ settings: { archiveAfterDays: 15, deleteAfterDays: 'never', scratchArchiveAfterDays: 3, scratchDeleteAfterDays: 7, callDeleteAfterDays: 30, worktreeStart: 'remote', idleCloseMinutes: 10, newSession: { ...builtIn, agent: 'work' }, instructions: '' } });
  write('{ nope');
  expect(() => getSessionsSettings(folder)).toThrow(expect.objectContaining({ code: 'config.problem', params: { path: '(file)', problem: 'invalid' } }));
  write(JSON.stringify({ worktreeStart: 'origin' }));
  expect(() => getSessionsSettings(folder)).toThrow(expect.objectContaining({ code: 'config.problem', params: { path: 'worktreeStart', problem: 'invalid' } }));
});
