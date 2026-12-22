import { spawn } from 'node:child_process';
import { closeSync, existsSync, mkdirSync, openSync, readFileSync, readSync, realpathSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { setTimeout as sleep } from 'node:timers/promises';
import { serverBlockedPathOf, serverDevicesPathOf, serverIdPathOf, serverLogPathOf, serverStatePathOf, serverTokenPathOf } from '../../../config/places.ts';
import { defaultListen, parseListen } from '../../../connection/access/address.ts';
import { agentJob, agentListen, agentPid, agentState, installAgent, loadAgent, uninstallAgent } from '../../../connection/access/launchd.ts';
import { isBlockedDevice, readBlocked, readDevices, type BlockedDevice } from '../../../connection/access/devices.ts';
import { isTailscaleListen } from '../../../connection/access/listen.ts';
import { isAlive, runningServer } from '../../../connection/access/state.ts';
import { tailscaleInfo } from '../../../connection/access/tailscale.ts';
import { CliError } from '../cli-error.ts';
import { isCompiled, selfCommand } from '../self-command.ts';
import { resolveBinary } from '../../../harnesses/common.ts';
import { serverToken } from '../../../connection/access/identity.ts';
import { serverCode } from './server-code.ts';
import { serverStatusLines, supervised } from './server-status.ts';
import type { Flags } from '../args.ts';

const POLL_MS = 200;
const GIVE_UP_MS = 10_000;

const said = (text: string) => process.stdout.write(text + '\n');

/** `carrier server start [--listen host:port]`: the server's remote connection as a detached run, its output in `<folder>/server/logs/start.log`; exit 0 once it listens (or already did). */
export async function serverStart(folder: string, flags: Flags): Promise<number> {
  const statePath = serverStatePathOf(folder);
  const installed = (await agentState()).installed;
  // the login job decides where it listens, so `--listen` here would be ignored: it is said, not ignored
  if (installed && flags.listen !== undefined) {
    throw new CliError(2, `The login job listens on ${agentListen() ?? defaultListen}, and --listen here would not change that.`, 'To listen somewhere else: carrier server install --listen <host:port|tailscale>');
  }
  const running = runningServer(statePath);
  if (running !== undefined) {
    said(`Carrier server is already running on ${running.host}:${running.port} (pid ${running.pid}). Stop it first to listen somewhere else.`);
    return 0;
  }
  // with the login job installed, it is the job that starts the server, so launchd keeps it up after a crash.
  // A job whose `carrier` is gone (`node …/main.js` of an older app or formula, ADR 0108) is written again for this one first.
  if (installed) {
    if (jobIsStale(agentJob()?.program ?? [])) await writeJob(statePath, agentListen() ?? defaultListen);
    else await loadAgent();
    return waitUntilListening(statePath, 'Carrier server started by launchd');
  }
  const logPath = join(dirname(serverLogPathOf(folder)), 'start.log');
  mkdirSync(dirname(logPath), { recursive: true, mode: 0o700 });
  const logFd = openSync(logPath, 'w');
  let exited = false;
  const [program, ...programArgs] = selfCommand(['server', '--listen', flags.listen ?? defaultListen]);
  const child = spawn(program!, programArgs, { detached: true, stdio: ['ignore', logFd, logFd] });
  closeSync(logFd);
  child.on('exit', () => (exited = true));
  child.unref();
  for (const deadline = Date.now() + GIVE_UP_MS; exited === false && Date.now() < deadline; await sleep(POLL_MS)) {
    const state = runningServer(statePath);
    if (state !== undefined) {
      said(`Carrier server listening on ${state.host}:${state.port} (pid ${state.pid}).`);
      return 0;
    }
  }
  const tail = readFileSync(logPath, 'utf8').trimEnd().split('\n').slice(-20);
  throw new CliError(1, exited ? 'Carrier server exited before it was ready:' : `Carrier server did not listen within ${GIVE_UP_MS / 1000} seconds:`, ...tail, `Log: ${logPath}`);
}

/** Waits until the server says it listens (`server.json`), up to a few seconds; exit 0 with where, else a CliError that points at the log. */
async function waitUntilListening(statePath: string, what: string): Promise<number> {
  for (const deadline = Date.now() + GIVE_UP_MS; Date.now() < deadline; await sleep(POLL_MS)) {
    const state = runningServer(statePath);
    if (state !== undefined) {
      said(`${what}: listening on ${state.host}:${state.port} (pid ${state.pid}).`);
      return 0;
    }
  }
  throw new CliError(1, `${what}, but it was not listening after ${GIVE_UP_MS / 1000} seconds (it waits for Tailscale when it listens on it).`, `Log: ${agentLogPathOf(statePath)}`);
}

/** The login job's output: next to the server's own log. */
const agentLogPathOf = (statePath: string) => join(dirname(statePath), 'logs', 'agent.log');

/**
 * The login job's PATH, since launchd's is bare: the folder of Carrier itself and of the node that runs agents installed with npm (`#!/usr/bin/env node`).
 * Under Node that node is Carrier's own; a compiled Carrier has none, so it is the person's, found on the PATH `install` ran with.
 */
export function jobPath(carrier: string, node: string | undefined): string {
  const folders = [dirname(carrier), ...(node === undefined ? [] : [dirname(node)]), '/opt/homebrew/bin', '/usr/local/bin', '/usr/bin', '/bin'];
  return [...new Set(folders)].join(':');
}

function personsNode(): string | undefined {
  try {
    return resolveBinary('node');
  } catch {
    return undefined; // no node: agents that need one do not start under the job either way
  }
}

/**
 * `carrier server install [--listen host:port|tailscale] [--at-login]`: the server starts when the person logs in and again if it crashes (a launchd job); it starts now too. Run again to change where it listens.
 * `--at-login` writes the job and starts nothing now: what the app does for a job whose `carrier` is gone while its server is stopped, so a server the person stopped stays stopped.
 */
export async function serverInstall(folder: string, flags: Flags): Promise<number> {
  if (process.platform !== 'darwin') throw new CliError(1, '`carrier server install` makes a launchd job, so it is for macOS.', 'Elsewhere, run `carrier server --listen <host:port|tailscale>` from your own service manager (systemd, rc, a Windows service).');
  // run again without `--listen`, it keeps where the job listens now
  const listen = flags.listen ?? agentListen() ?? defaultListen;
  if (isTailscaleListen(listen) === false) {
    try {
      parseListen(listen);
    } catch (error) {
      throw new CliError(2, `--listen: ${error instanceof Error ? error.message : String(error)}`);
    }
  }
  const statePath = serverStatePathOf(folder);
  if (flags['at-login'] === true) {
    await writeJob(statePath, listen, { load: false });
    said('Carrier server will start at login.');
    return 0;
  }
  const running = runningServer(statePath);
  // a server run by hand holds the port the job's would take: it is ended first, and the job starts the one that stays
  if (running !== undefined) await serverStop(folder);
  await writeJob(statePath, listen);
  return waitUntilListening(statePath, 'Carrier server will start at login');
}

/** Writes the login job for this `carrier`, listening on `listen`, and loads it (launchd starts the server) unless `load` is false. */
async function writeJob(statePath: string, listen: string, { load = true }: { load?: boolean } = {}): Promise<void> {
  const environment: Record<string, string> = { PATH: jobPath(process.execPath, isCompiled() ? personsNode() : process.execPath) };
  if (process.env.CARRIER_HOME !== undefined) environment.CARRIER_HOME = process.env.CARRIER_HOME;
  const [program, ...rest] = selfCommand(['server', '--listen', listen]);
  try {
    await installAgent({ program: [stablePath(program!), ...rest], environment, logPath: agentLogPathOf(statePath) }, {}, { load });
  } catch (error) {
    throw new CliError(1, `could not load the launchd job: ${error instanceof Error ? error.message : String(error)}`);
  }
}

/** `carrier server uninstall`: removes the login job and ends the server it started; exit 0 also when there is none. */
export async function serverUninstall(folder: string): Promise<number> {
  if (process.platform !== 'darwin') throw new CliError(1, '`carrier server uninstall` removes a launchd job, so it is for macOS.');
  const was = await uninstallAgent();
  said(was ? 'Carrier server will no longer start at login.' : 'Carrier server was not set to start at login.');
  if (runningServer(serverStatePathOf(folder)) !== undefined) await serverStop(folder);
  return 0;
}

/** `carrier server stop`: ends the server that `start` (or a foreground `carrier server`) runs; exit 0 also when none runs. */
export async function serverStop(folder: string): Promise<number> {
  const state = runningServer(serverStatePathOf(folder));
  if (state === undefined) {
    said('Carrier server is not running.');
    return 0;
  }
  process.kill(state.pid, 'SIGTERM');
  for (const deadline = Date.now() + 5000; Date.now() < deadline; await sleep(POLL_MS)) {
    if (isAlive(state.pid) === false) {
      said((await agentState()).installed ? 'Carrier server stopped. It stays stopped until you log in again or run `carrier server start`.' : 'Carrier server stopped.');
      return 0;
    }
  }
  throw new CliError(1, `Carrier server (pid ${state.pid}) did not stop within 5 seconds`);
}

/**
 * Whether a login job can no longer start its server: its program is gone, or it hands `node` a file that is no longer a script (a Homebrew `carrier` that is now the executable).
 * A job of another `carrier` that is still there (the app's, or Homebrew's) is left as it is.
 */
export function jobIsStale(program: string[]): boolean {
  const [first, ...rest] = program;
  if (first === undefined || existsSync(first) === false) return true;
  const script = rest.find((word) => word.startsWith('-') === false);
  if (script === undefined || script === 'server') return false;
  return isScript(script) === false;
}

/** A `.js`/`.ts` file, or one that starts with `#!` (Homebrew's `carrier` of the npm package); false for what is not there or cannot be read. */
function isScript(path: string): boolean {
  if (/\.(c|m)?(j|t)s$/.test(path)) return existsSync(path);
  try {
    const head = Buffer.alloc(2);
    const fd = openSync(path, 'r');
    try {
      readSync(fd, head, 0, 2, 0);
    } finally {
      closeSync(fd);
    }
    return head.toString('latin1') === '#!';
  } catch {
    return false;
  }
}

/**
 * The path a login job runs this `carrier` by: Homebrew's versioned Cellar path is the one `process.execPath` gives, and `brew upgrade` deletes it,
 * so it is the formula's `opt` link instead, which stays across versions; any other path as it is.
 */
export function stablePath(path: string): string {
  const cellar = /^(.*)\/Cellar\/carrier\/[^/]+\/(.*)$/.exec(path);
  if (cellar === null) return path;
  const opt = `${cellar[1]}/opt/carrier/${cellar[2]}`;
  try {
    return realpathSync(opt) === realpathSync(path) ? opt : path;
  } catch {
    return path;
  }
}

/**
 * `carrier server status [--json] [--with-token]`: whether it runs and where, and what a person needs to connect from another device: the token file, the server's id, what Tailscale says of this machine
 * and the server code (a QR of a link). The token is in the code only with `--with-token`, and never in `--json`.
 * With `--json` it always exits 0 and the answer is the object; as text it exits 1 when the server is not running.
 */
export async function serverStatus(folder: string, flags: Flags): Promise<number> {
  const state = runningServer(serverStatePathOf(folder));
  const tailscale = await tailscaleInfo();
  const loaded = await agentState();
  const installedJob = agentJob();
  const job = { ...loaded, listen: agentListen(), pid: loaded.loaded ? await agentPid() : undefined };
  // `stale`: the job's `carrier` is gone (an older app's or formula's `node …/main.js`), and the app writes it again (ADR 0108)
  const startup = { ...loaded, stale: installedJob !== undefined && jobIsStale(installedJob.program) };
  let blocked: BlockedDevice[] | null;
  try {
    blocked = readBlocked(serverBlockedPathOf(folder));
  } catch {
    blocked = null; // the file is wrong: `--json` says null, and the server's log says why
  }
  const devices = readDevices(serverDevicesPathOf(folder), { running: state !== undefined }).filter((device) => isBlockedDevice(blocked ?? [], device) === false);
  if (flags.json === true) {
    said(JSON.stringify({
      running: state !== undefined,
      listen: state === undefined ? null : { host: state.host, port: state.port },
      pid: state?.pid ?? null,
      startedAt: state?.startedAt ?? null,
      serverId: state?.serverId ?? null,
      version: state?.version ?? null,
      startup,
      supervised: supervised({ running: state, job }),
      tokenFile: serverTokenPathOf(folder),
      idFile: serverIdPathOf(folder),
      tailscale,
      code: serverCode(state, tailscale),
      devices,
      blocked,
    }));
    return 0;
  }
  // read only when asked: the token is in the code on the person's word, and nowhere else
  const token = flags['with-token'] === true && state !== undefined ? serverToken(serverTokenPathOf(folder)) : undefined;
  for (const line of serverStatusLines({ running: state, job, tokenFile: serverTokenPathOf(folder), logFile: serverLogPathOf(folder), tailscale, now: Date.now(), devices, blocked: blocked ?? [], token, color: process.stdout.isTTY === true })) said(line);
  return state === undefined ? 1 : 0;
}
