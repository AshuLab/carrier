import { spawn } from 'node:child_process';
import { closeSync, mkdirSync, openSync, readFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { setTimeout as sleep } from 'node:timers/promises';
import { serverIdPathOf, serverLogPathOf, serverStatePathOf, serverTokenPathOf } from '../../../config/places.ts';
import { defaultListen } from '../../../connection/access/address.ts';
import { isAlive, runningServer } from '../../../connection/access/state.ts';
import { tailscaleInfo } from '../../../connection/access/tailscale.ts';
import { CliError } from '../cli-error.ts';
import type { Flags } from '../args.ts';

const POLL_MS = 200;
const GIVE_UP_MS = 10_000;

const said = (text: string) => process.stdout.write(text + '\n');

/** `carrier server start [--listen host:port]`: the server's remote connection as a detached run, its output in `<folder>/server/logs/start.log`; exit 0 once it listens (or already did). */
export async function serverStart(folder: string, flags: Flags): Promise<number> {
  const statePath = serverStatePathOf(folder);
  const running = runningServer(statePath);
  if (running !== undefined) {
    said(`Carrier server is already running on ${running.host}:${running.port} (pid ${running.pid}). Stop it first to listen somewhere else.`);
    return 0;
  }
  const logPath = join(dirname(serverLogPathOf(folder)), 'start.log');
  mkdirSync(dirname(logPath), { recursive: true, mode: 0o700 });
  const logFd = openSync(logPath, 'w');
  let exited = false;
  const child = spawn(process.execPath, [...process.execArgv, process.argv[1]!, 'server', '--listen', flags.listen ?? defaultListen], { detached: true, stdio: ['ignore', logFd, logFd] });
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
      said('Carrier server stopped.');
      return 0;
    }
  }
  throw new CliError(1, `Carrier server (pid ${state.pid}) did not stop within 5 seconds`);
}

/**
 * `carrier server status [--json]`: whether it runs and where, and what a person needs to connect from another device: the token file, the server's id and what Tailscale says of this machine.
 * With `--json` it always exits 0 and the answer is the object; as text it exits 1 when the server is not running.
 */
export async function serverStatus(folder: string, flags: Flags): Promise<number> {
  const state = runningServer(serverStatePathOf(folder));
  const tailscale = await tailscaleInfo();
  if (flags.json === true) {
    said(JSON.stringify({
      running: state !== undefined,
      listen: state === undefined ? null : { host: state.host, port: state.port },
      pid: state?.pid ?? null,
      startedAt: state?.startedAt ?? null,
      serverId: state?.serverId ?? null,
      version: state?.version ?? null,
      tokenFile: serverTokenPathOf(folder),
      idFile: serverIdPathOf(folder),
      tailscale,
    }));
    return 0;
  }
  if (state === undefined) {
    said('Carrier server is not running. Start it with `carrier server start --listen <tailscale address>:47770`.');
    return 1;
  }
  said(`Carrier server is running on ${state.host}:${state.port} (pid ${state.pid}, server ${state.serverId}).`);
  said(`Token: ${serverTokenPathOf(folder)}`);
  if (tailscale.installed && tailscale.ips.length > 0) said(`Tailscale: ${tailscale.dnsName ?? tailscale.ips[0]} (${tailscale.ips.join(', ')})`);
  return 0;
}
