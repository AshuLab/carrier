import { chmodSync, mkdirSync, mkdtempSync, rmSync, symlinkSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { afterEach, expect, test, vi } from 'vitest';
import { jobIsStale, jobPath, serverInstall, serverStart, stablePath } from './server-control.ts';

const launchd = vi.hoisted(() => ({
  agentState: vi.fn(),
  agentJob: vi.fn(),
  agentListen: vi.fn(),
  installAgent: vi.fn(),
  loadAgent: vi.fn(),
}));
vi.mock('../../../connection/access/launchd.ts', async (original) => ({ ...(await original<object>()), ...launchd }));
const listening = vi.hoisted(() => ({ runningServer: vi.fn() }));
vi.mock('../../../connection/access/state.ts', async (original) => ({ ...(await original<object>()), ...listening }));

const argv = process.argv;
const dirs: string[] = [];
const scratch = () => { const dir = mkdtempSync(join(tmpdir(), 'carrier-job-')); dirs.push(dir); return dir; };
afterEach(() => {
  process.argv = argv;
  for (const dir of dirs.splice(0)) rmSync(dir, { recursive: true, force: true });
  vi.restoreAllMocks();
  vi.clearAllMocks();
});

test("a compiled Carrier's login job keeps the folder of the person's node, so agents installed with npm start", () => {
  expect(jobPath('/opt/carrier-server/bin/carrier', '/Users/a/.nvm/versions/node/v26.0.0/bin/node')).toBe(
    '/opt/carrier-server/bin:/Users/a/.nvm/versions/node/v26.0.0/bin:/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin',
  );
});

test('under Node the folder of that node appears once, and with no node only Carrier and the usual folders remain', () => {
  expect(jobPath('/Users/a/.nvm/bin/node', '/Users/a/.nvm/bin/node')).toBe('/Users/a/.nvm/bin:/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin');
  expect(jobPath('/opt/carrier-server/bin/carrier', undefined)).toBe('/opt/carrier-server/bin:/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin');
});

test("a job is stale when its carrier is gone or node is handed what is no longer a script; another carrier that is still there is left", () => {
  const dir = scratch();
  const node = join(dir, 'node');
  const script = join(dir, 'main.js');
  const executable = join(dir, 'carrier');
  const shebang = join(dir, 'carrier-npm');
  for (const [file, text] of [[node, ''], [script, ''], [executable, '\u00cf\u00fa\u00ed\u00fe'], [shebang, '#!/usr/bin/env node\n']] as const) writeFileSync(file, text);
  chmodSync(executable, 0o755);
  // an older app's job: node and the app's main.js, which the update removed
  expect(jobIsStale([node, join(dir, 'gone', 'main.js'), 'server', '--listen', 'tailscale'])).toBe(true);
  expect(jobIsStale([node, '--disable-warning=ExperimentalWarning', script, 'server', '--listen', 'tailscale'])).toBe(false);
  // Homebrew's npm carrier, which `brew upgrade` turned into the executable
  expect(jobIsStale([node, shebang, 'server'])).toBe(false);
  expect(jobIsStale([node, executable, 'server'])).toBe(true);
  expect(jobIsStale([executable, 'server', '--listen', 'tailscale'])).toBe(false);
  expect(jobIsStale([join(dir, 'Cellar-gone', 'carrier'), 'server'])).toBe(true);
  expect(jobIsStale([])).toBe(true);
});

test("Homebrew's Cellar path, which brew upgrade deletes, becomes the formula's opt link; any other path stays", () => {
  const dir = scratch();
  const real = join(dir, 'Cellar', 'carrier', '0.38.0', 'libexec');
  mkdirSync(real, { recursive: true });
  writeFileSync(join(real, 'carrier'), '');
  mkdirSync(join(dir, 'opt'));
  symlinkSync(join(dir, 'Cellar', 'carrier', '0.38.0'), join(dir, 'opt', 'carrier'));
  expect(stablePath(join(real, 'carrier'))).toBe(join(dir, 'opt', 'carrier', 'libexec', 'carrier'));
  expect(stablePath('/Applications/Carrier.app/Contents/Resources/engine/carrier')).toBe('/Applications/Carrier.app/Contents/Resources/engine/carrier');
  rmSync(join(dir, 'opt', 'carrier'));
  expect(stablePath(join(real, 'carrier'))).toBe(join(real, 'carrier')); // no opt link: as it is
});

test('start with a stale login job writes it again for this carrier, where it listened; with a job that still works it only loads it', async () => {
  process.argv = ['bun', '/$bunfs/root/main.ts', 'server', 'start'];
  vi.spyOn(process.stdout, 'write').mockReturnValue(true);
  launchd.agentState.mockResolvedValue({ installed: true, loaded: true });
  launchd.agentListen.mockReturnValue('tailscale:47770');
  launchd.agentJob.mockReturnValue({ program: ['/gone/node', '/gone/main.js', 'server', '--listen', 'tailscale:47770'], environment: {} });
  listening.runningServer.mockReturnValueOnce(undefined).mockReturnValue({ host: '100.64.0.1', port: 47770, pid: 42 });
  expect(await serverStart(scratch(), {})).toBe(0);
  expect(launchd.installAgent).toHaveBeenCalledOnce();
  expect(launchd.installAgent.mock.calls[0]![0].program).toEqual([process.execPath, 'server', '--listen', 'tailscale:47770']);
  expect(launchd.loadAgent).not.toHaveBeenCalled();

  vi.clearAllMocks();
  launchd.agentState.mockResolvedValue({ installed: true, loaded: true });
  launchd.agentJob.mockReturnValue({ program: [process.execPath, 'server', '--listen', 'tailscale:47770'], environment: {} });
  listening.runningServer.mockReturnValueOnce(undefined).mockReturnValue({ host: '100.64.0.1', port: 47770, pid: 42 });
  expect(await serverStart(scratch(), {})).toBe(0);
  expect(launchd.installAgent).not.toHaveBeenCalled();
  expect(launchd.loadAgent).toHaveBeenCalledOnce();
});

test('install --at-login writes the job where it listened and loads nothing, so a stopped server stays stopped', async () => {
  vi.spyOn(process.stdout, 'write').mockReturnValue(true);
  launchd.agentListen.mockReturnValue('tailscale:47770');
  const platform = vi.spyOn(process, 'platform', 'get').mockReturnValue('darwin');
  expect(await serverInstall(scratch(), { 'at-login': true })).toBe(0);
  platform.mockRestore();
  expect(launchd.installAgent).toHaveBeenCalledOnce();
  expect(launchd.installAgent.mock.calls[0]![2]).toEqual({ load: false });
  expect(listening.runningServer).not.toHaveBeenCalled();
});
