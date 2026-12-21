import { tunnelId, type SeenDevice } from '../../../connection/access/devices.ts';
import { qrLines, serverCode } from './server-code.ts';

/** What `carrier server status` says in words, from what it found. Pure: the command reads the world and this writes the page. */
export type ServerFacts = {
  running: { pid: number; host: string; port: number; startedAt: number; serverId: string; version: string } | undefined;
  /** The login job: its file is there / launchd has it loaded / the process it runs, if any. */
  job: { installed: boolean; loaded: boolean; listen: string | undefined; pid: number | undefined };
  tokenFile: string;
  logFile: string;
  tailscale: { installed: false } | { installed: true; state: string; ips: string[]; dnsName: string | null };
  now: number;
  devices?: SeenDevice[];
  blocked?: { name: string }[];
  /** The token, only when the person asked for it in the code (`--with-token`). */
  token?: string;
  /** Whether the terminal draws colors: the QR is black on white then, whatever its theme. */
  color?: boolean;
};

/** "3h 12m", "12m 5s", "40s": the two biggest units. */
export function duration(ms: number): string {
  const seconds = Math.max(0, Math.floor(ms / 1000));
  const [d, h, m, s] = [Math.floor(seconds / 86_400), Math.floor((seconds % 86_400) / 3600), Math.floor((seconds % 3600) / 60), seconds % 60];
  return [d > 0 && `${d}d`, (d > 0 || h > 0) && `${h}h`, d === 0 && (h > 0 || m > 0) && `${m}m`, d === 0 && h === 0 && `${s}s`].filter(Boolean).slice(0, 2).join(' ');
}

/** Whether the process that runs is the one launchd keeps (it starts again after a crash and at login) or one started by hand. */
export const supervised = ({ running, job }: Pick<ServerFacts, 'running' | 'job'>): boolean => running !== undefined && job.loaded && job.pid === running.pid;

function tailscaleLine(tailscale: ServerFacts['tailscale']): string {
  if (tailscale.installed === false) return 'not installed (another device needs the token, over an SSH tunnel)';
  if (tailscale.state !== 'Running') return `${tailscale.state === 'NeedsLogin' ? 'signed out' : tailscale.state.toLowerCase()}: open Tailscale to use it`;
  return `${tailscale.dnsName ?? tailscale.ips[0] ?? ''}${tailscale.ips.length > 0 ? ` (${tailscale.ips.join(', ')})` : ''}`;
}

/** The devices that use the server or did lately, and the blocked ones, one per line under their label. */
function deviceRows({ devices = [], blocked = [], now }: ServerFacts): [string, string][] {
  const words = (device: SeenDevice) => `${device.id === tunnelId ? 'SSH tunnel' : device.name}, ${device.connectedAt === null ? `seen ${duration(now - device.lastSeenAt)} ago` : `connected for ${duration(now - device.connectedAt)}`}`;
  return [
    ...devices.map((device, index): [string, string] => [index === 0 ? 'Devices' : '', words(device)]),
    ...blocked.map((device, index): [string, string] => [index === 0 ? 'Blocked' : '', device.name]),
  ];
}

export function serverStatusLines(facts: ServerFacts): string[] {
  const { running, job } = facts;
  const lines: string[] = [];
  const row = (label: string, value: string) => lines.push(`  ${(label === '' ? '' : `${label}:`).padEnd(12)}${value}`);
  const jobWords = job.installed ? `installed${job.listen === undefined ? '' : `, listens on ${job.listen}`}${job.loaded ? '' : ', not loaded'}` : 'not installed';
  if (running === undefined) {
    lines.push('Carrier server is not running.');
    row('Login job', jobWords);
    row('Start', job.installed ? 'carrier server start' : 'carrier server start [--listen <host:port|tailscale>]');
    if (job.installed === false) row('At login', 'carrier server install [--listen <host:port|tailscale>]');
    for (const [label, value] of deviceRows(facts)) row(label, value);
    return lines;
  }
  lines.push(`Carrier server is running (pid ${running.pid}, version ${running.version}).`);
  row('Up', `${duration(facts.now - running.startedAt)}, since ${new Date(running.startedAt).toLocaleString()}`);
  row('Listening', `${running.host}:${running.port}`);
  row('Supervised', supervised(facts) ? 'yes: the login job starts it at login and again after a crash' : job.installed ? 'no: it was started by hand, outside the login job (`carrier server start` puts it under it)' : 'no: it was started by hand, so it is not started at login nor after a crash (`carrier server install` does)');
  row('Login job', jobWords);
  row('Server id', running.serverId);
  row('Token', facts.tokenFile);
  row('Tailscale', tailscaleLine(facts.tailscale));
  for (const [label, value] of deviceRows(facts)) row(label, value);
  row('Log', `${facts.logFile} (carrier server logs)`);
  const code = serverCode(running, facts.tailscale, facts.token);
  if (code === null) {
    row('Code', 'none: it listens only on this machine, so a phone cannot reach it (`carrier server install --listen tailscale` makes it reachable)');
    return lines;
  }
  lines.push('', 'Server code: scan it with Carrier on your iPhone to add this server.', ...qrLines(code.link, facts.color === true), '', code.link);
  lines.push(facts.token === undefined
    ? 'It has no token: a device that is not on your Tailscale account is asked for it. `carrier server status --with-token` puts it in the code.'
    : 'It has the token: whoever sees this code can use this server.');
  return lines;
}
