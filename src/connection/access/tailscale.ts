import { execFile } from 'node:child_process';
import { networkInterfaces } from 'node:os';

/** What Tailscale says about this machine, for the address a person gives another device. `state` is Tailscale's own backend state ("Running", "NeedsLogin", "Stopped"...). */
export type TailscaleInfo =
  | { installed: false }
  | { installed: true; state: string; ips: string[]; dnsName: string | null };

/** Reads `tailscale status --json`: this machine's IPv4 addresses (the only ones `--listen` takes) and its MagicDNS name without the final dot. */
export function parseTailscaleStatus(json: string): TailscaleInfo {
  let value: { BackendState?: unknown; Self?: { TailscaleIPs?: unknown; DNSName?: unknown } };
  try {
    value = JSON.parse(json);
  } catch {
    return { installed: true, state: 'Unknown', ips: [], dnsName: null };
  }
  const ips = Array.isArray(value.Self?.TailscaleIPs) ? value.Self.TailscaleIPs.filter((ip): ip is string => typeof ip === 'string' && /^\d{1,3}(\.\d{1,3}){3}$/.test(ip)) : [];
  const dns = typeof value.Self?.DNSName === 'string' ? value.Self.DNSName.replace(/\.$/, '') : '';
  return { installed: true, state: typeof value.BackendState === 'string' ? value.BackendState : 'Unknown', ips, dnsName: dns === '' ? null : dns };
}

/** Where the command line of Tailscale is: on the PATH, or inside the app the Mac installs. */
const candidates = ['tailscale', '/Applications/Tailscale.app/Contents/MacOS/Tailscale'];

type Run = (command: string, args: string[]) => Promise<string>;

const run: Run = (command, args) =>
  new Promise((resolve, reject) => {
    execFile(command, args, { timeout: 5000, encoding: 'utf8' }, (error, stdout) => (error === null ? resolve(stdout) : reject(error)));
  });

/** Runs a Tailscale subcommand with the first command line that is there; throws the last error (ENOENT when none is). */
async function askTailscale(ask: Run, args: string[]): Promise<string> {
  let last: unknown = Object.assign(new Error('tailscale not found'), { code: 'ENOENT' });
  for (const command of candidates) {
    try {
      return await ask(command, args);
    } catch (error) {
      last = error;
      if ((error as NodeJS.ErrnoException).code !== 'ENOENT') break;
    }
  }
  throw last;
}

/** Who a device on the tailnet is, for whoever asks: its owner's id, or none for a device with tags (a server a person does not own). */
export type TailnetIdentity = { user: number | undefined; tagged: boolean };

/** `tailscale whois --json <ip>`: the user and tags of the device at a tailnet address; undefined when Tailscale does not know the address. */
export async function tailscaleWhois(ip: string, ask: Run = run): Promise<TailnetIdentity | undefined> {
  try {
    const value = JSON.parse(await askTailscale(ask, ['whois', '--json', ip])) as { Node?: { User?: unknown; Tags?: unknown }; UserProfile?: { ID?: unknown } };
    const user = typeof value.UserProfile?.ID === 'number' ? value.UserProfile.ID : typeof value.Node?.User === 'number' ? value.Node.User : undefined;
    return { user, tagged: Array.isArray(value.Node?.Tags) && value.Node.Tags.length > 0 };
  } catch {
    return undefined;
  }
}

/** The user this machine's Tailscale is signed in as (`Self.UserID`); undefined when it is not running. */
export async function tailscaleSelfUser(ask: Run = run): Promise<number | undefined> {
  try {
    const value = JSON.parse(await askTailscale(ask, ['status', '--json'])) as { BackendState?: unknown; Self?: { UserID?: unknown } };
    return value.BackendState === 'Running' && typeof value.Self?.UserID === 'number' ? value.Self.UserID : undefined;
  } catch {
    return undefined;
  }
}

const TTL_MS = 30_000;
const NO_TTL_MS = 5_000;

/**
 * Whether a connection that arrives on a tailnet address is one of this machine's owner's own devices, which is what lets it in with no token: Tailscale itself says who the device
 * belongs to (`whois`) and it is the user this machine is signed in as, and the device has no tags. An address outside the tailnet (a loopback client, an SSH tunnel) is never one, and
 * neither is one of this machine's own addresses: a local process that dials this host's tailnet IP arrives from that very IP, and `whois` would call it the owner's, so it goes to the token
 * like any local client. What Tailscale answered is kept for 30 seconds (5 for a refusal), so a removed device is out within the half minute and a connection costs no process.
 */
export function ownDeviceCheck({ whois = tailscaleWhois, selfUser = tailscaleSelfUser, now = Date.now, own = ownAddresses }: { whois?: (ip: string) => Promise<TailnetIdentity | undefined>; selfUser?: () => Promise<number | undefined>; now?: () => number; own?: () => string[] } = {}) {
  const kept = new Map<string, { until: number; ok: boolean }>();
  return async (remote: string | undefined): Promise<boolean> => {
    const ip = remote?.replace(/^::ffff:/, '');
    if (ip === undefined || isTailnetAddress(ip) === false || own().some((mine) => mine.toLowerCase().replace(/^::ffff:/, '') === ip)) return false;
    const known = kept.get(ip);
    if (known !== undefined && known.until > now()) return known.ok;
    const [who, me] = await Promise.all([whois(ip), selfUser()]);
    const ok = who !== undefined && me !== undefined && who.tagged === false && who.user === me;
    kept.set(ip, { until: now() + (ok ? TTL_MS : NO_TTL_MS), ok });
    return ok;
  };
}

/** Every address of this machine's network interfaces, loopback included. */
const ownAddresses = () => Object.values(networkInterfaces()).flatMap((list) => (list ?? []).map((entry) => entry.address));

/** An IPv4 address in Tailscale's range, 100.64.0.0/10. */
export function isTailnetAddress(ip: string): boolean {
  const parts = ip.split('.').map(Number);
  return parts.length === 4 && parts.every((part) => Number.isInteger(part) && part >= 0 && part <= 255) && parts[0] === 100 && parts[1]! >= 64 && parts[1]! <= 127;
}

/** Asks the first Tailscale command line that is there; `installed: false` when none is. A Tailscale that is installed but signed out still answers, with its state. */
export async function tailscaleInfo(ask: Run = run): Promise<TailscaleInfo> {
  for (const command of candidates) {
    try {
      return parseTailscaleStatus(await ask(command, ['status', '--json']));
    } catch (error) {
      const code = (error as NodeJS.ErrnoException).code;
      // a Tailscale that is there but stopped exits non-zero: it is installed, and its stdout (if any) says why
      if (code !== 'ENOENT') {
        const out = (error as { stdout?: unknown }).stdout;
        return typeof out === 'string' && out.trim() !== '' ? parseTailscaleStatus(out) : { installed: true, state: 'Stopped', ips: [], dnsName: null };
      }
    }
  }
  return { installed: false };
}
