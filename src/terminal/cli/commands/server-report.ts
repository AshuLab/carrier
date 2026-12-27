import { serverBlockedPathOf, serverDevicesPathOf, serverIdPathOf, serverLogPathOf, serverStatePathOf, serverTokenPathOf } from '../../../config/places.ts';
import { isBlockedDevice, readBlocked, readDevices, type BlockedDevice } from '../../../connection/access/devices.ts';
import { serverToken } from '../../../connection/access/identity.ts';
import { agentJob, agentListen, agentPid, agentState } from '../../../connection/access/launchd.ts';
import { runningServer } from '../../../connection/access/state.ts';
import { tailscaleInfo } from '../../../connection/access/tailscale.ts';
import type { Sharing } from '../../../machine/sharing.ts';
import type { Flags } from '../args.ts';
import { serverCode } from './server-code.ts';
import { jobIsStale } from './server-control.ts';
import { serverStatusLines, supervised } from './server-status.ts';

/** Reads the server of this folder: whether it runs and where, its login job, Tailscale and its devices. */
async function readServer(folder: string) {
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
  return { state, tailscale, job, startup, blocked, devices };
}

/** What `carrier server status --json` prints, for the front-ends. The token is not in it. */
export async function serverReport(folder: string): Promise<Omit<Sharing, 'ssh' | 'canKeep' | 'remoteLogin'>> {
  const { state, tailscale, job, startup, blocked, devices } = await readServer(folder);
  return {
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
  };
}

/**
 * `carrier server status [--json] [--with-token]`: whether it runs and where, and what a person needs to connect from another device: the token file, the server's id, what Tailscale says of this machine
 * and the server code (a QR of a link). The token is in the code only with `--with-token`, and never in `--json`.
 * With `--json` it always exits 0 and the answer is the object; as text it exits 1 when the server is not running.
 */
export async function serverStatus(folder: string, flags: Flags): Promise<number> {
  const said = (text: string) => process.stdout.write(`${text}\n`);
  if (flags.json === true) {
    said(JSON.stringify(await serverReport(folder)));
    return 0;
  }
  const { state, tailscale, job, blocked, devices } = await readServer(folder);
  // read only when asked: the token is in the code on the person's word, and nowhere else
  const token = flags['with-token'] === true && state !== undefined ? serverToken(serverTokenPathOf(folder)) : undefined;
  for (const line of serverStatusLines({ running: state, job, tokenFile: serverTokenPathOf(folder), logFile: serverLogPathOf(folder), tailscale, now: Date.now(), devices, blocked: blocked ?? [], token, color: process.stdout.isTTY === true })) said(line);
  return state === undefined ? 1 : 0;
}
