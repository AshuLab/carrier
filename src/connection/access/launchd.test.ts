import { mkdtempSync, readFileSync, rmSync, existsSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { afterEach, expect, test } from 'vitest';
import { agentJob, agentLabel, agentListen, agentPid, agentPlist, agentState, installAgent, uninstallAgent } from './launchd.ts';

const dirs: string[] = [];
afterEach(() => { for (const dir of dirs.splice(0)) rmSync(dir, { recursive: true, force: true }); });
const scratch = () => { const dir = mkdtempSync(join(tmpdir(), 'carrier-launchd-')); dirs.push(dir); return dir; };
const spec = (dir: string) => ({ program: ['/usr/bin/node', '/opt/carrier/main.ts', 'server', '--listen', 'tailscale'], environment: { PATH: '/usr/bin:/bin', CARRIER_HOME: '/tmp/a&b' }, logPath: join(dir, 'logs', 'agent.log') });

test('the job starts at load and after a crash only, and holds what the server needs', () => {
  const plist = agentPlist(spec('/tmp/x'));
  expect(plist).toContain(`<string>${agentLabel}</string>`);
  expect(plist).toContain('<key>RunAtLoad</key>\n  <true/>');
  expect(plist).toContain('<key>SuccessfulExit</key>\n    <false/>'); // a clean stop stays stopped
  expect(plist).toContain('<string>--listen</string>\n    <string>tailscale</string>');
  expect(plist).toContain('<string>/tmp/a&amp;b</string>'); // escaped
  expect(plist).toContain('/tmp/x/logs/agent.log');
});

test('install writes the file and loads it after unloading what was loaded; uninstall unloads and deletes it', async () => {
  const dir = scratch();
  const calls: string[][] = [];
  const run = async (args: string[]) => { calls.push(args); if (args[0] === 'bootout') throw new Error('not loaded'); };
  expect(await agentState({ directory: dir, uid: 501, run })).toEqual({ installed: false, loaded: false });
  await installAgent(spec(dir), { directory: dir, uid: 501, run });
  const file = join(dir, `${agentLabel}.plist`);
  expect(readFileSync(file, 'utf8')).toContain('<key>Label</key>');
  expect(calls).toEqual([['bootout', `gui/501/${agentLabel}`], ['bootstrap', 'gui/501', file]]);
  expect(await agentState({ directory: dir, uid: 501, run: async () => {} })).toEqual({ installed: true, loaded: true });
  expect(await agentState({ directory: dir, uid: 501, run: async () => { throw new Error('no such service'); } })).toEqual({ installed: true, loaded: false });
  expect(await uninstallAgent({ directory: dir, uid: 501, run })).toBe(true);
  expect(existsSync(file)).toBe(false);
  expect(await uninstallAgent({ directory: dir, uid: 501, run })).toBe(false);
});

test('where the job listens is read from its file, and nothing is said when there is no job or no address', async () => {
  const dir = scratch();
  expect(agentListen({ directory: dir })).toBeUndefined();
  await installAgent(spec(dir), { directory: dir, uid: 501, run: async () => {} });
  expect(agentListen({ directory: dir })).toBe('tailscale');
  await installAgent({ ...spec(dir), program: ['/usr/bin/node', 'main.ts', 'server'] }, { directory: dir, uid: 501, run: async () => {} });
  expect(agentListen({ directory: dir })).toBeUndefined();
});

test('what the job runs and its variables are read back from its file as they were written, escapes included', async () => {
  const dir = scratch();
  expect(agentJob({ directory: dir })).toBeUndefined();
  await installAgent(spec(dir), { directory: dir, uid: 501, run: async () => {} });
  expect(agentJob({ directory: dir })).toEqual({ program: spec(dir).program, environment: spec(dir).environment });
});

test('the process launchd runs for the job is read from launchctl print', async () => {
  const printed = `gui/501/${agentLabel} = {\n\tstate = running\n\tpid = 4242\n\tlast exit code = (never exited)\n}`;
  expect(await agentPid({ uid: 501, run: async () => printed })).toBe(4242);
  expect(await agentPid({ uid: 501, run: async () => 'state = waiting\n' })).toBeUndefined();
  expect(await agentPid({ uid: 501, run: async () => { throw new Error('not loaded'); } })).toBeUndefined();
});
