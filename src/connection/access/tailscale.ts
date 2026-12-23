import { execFile } from 'node:child_process';
import { networkInterfaces } from 'node:os';
import { createScopedLogger } from '@ashulab/universal-logger';

const log = createScopedLogger('tailscale');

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

type Run = (command: string, args: string[], timeout?: number) => Promise<string>;

const run: Run = (command, args, timeout = 5000) =>
  new Promise((resolve, reject) => {
    // without it, the binary inside the Mac app run with no terminal around tries to open the app: it prints that it failed and exits 0
    execFile(command, args, { timeout, killSignal: 'SIGKILL', encoding: 'utf8', env: { ...process.env, TAILSCALE_BE_CLI: '1' } }, (error, stdout) => (error === null ? resolve(stdout) : reject(error)));
  });

/** Runs a Tailscale subcommand with the first command line that is there; throws the last error (ENOENT when none is). */
async function askTailscale(ask: Run, args: string[], timeout: number): Promise<string> {
  let last: unknown = Object.assign(new Error('tailscale not found'), { code: 'ENOENT' });
  for (const command of candidates) {
    try {
      return await ask(command, args, timeout);
    } catch (error) {
      last = error;
      if ((error as NodeJS.ErrnoException).code !== 'ENOENT') break;
    }
  }
  throw last;
}

/** Whether a failure is itself the answer: no Tailscale here, or `whois` not knowing the address. */
const saysNo = (error: unknown) => (error as NodeJS.ErrnoException).code === 'ENOENT' || /\bpeer not found\s*$/m.test((error as Error).message);

/** The JSON a subcommand prints. The command line hangs now and then, so a short try and then a longer one; it throws when neither was an answer. */
async function askJson(ask: Run, args: string[]): Promise<unknown> {
  const attempt = async (timeout: number): Promise<unknown> => JSON.parse(await askTailscale(ask, args, timeout));
  return attempt(1500).catch((error) => {
    if (saysNo(error)) throw error;
    return attempt(3000);
  });
}

/** Who a device on the tailnet is: its owner's id (or none for a device with tags, a server a person does not own) and, when Tailscale says them, its stable id, names and system. */
export type TailnetIdentity = { user: number | undefined; tagged: boolean; id?: string; name?: string; dnsName?: string; os?: string };

/** A name of the tailnet as it can be shown: other people name their devices, so no control characters and no endless ones. */
const shown = (value: unknown): string | undefined => {
  const name = typeof value === 'string' ? value.replace(/\p{C}/gu, '').slice(0, 100) : '';
  return name === '' ? undefined : name;
};

/** `tailscale whois --json <ip>`: the user, tags and names of the device at a tailnet address; undefined when Tailscale does not know the address, and it throws when Tailscale did not answer. */
export async function tailscaleWhois(ip: string, ask: Run = run): Promise<TailnetIdentity | undefined> {
  try {
    const value = (await askJson(ask, ['whois', '--json', ip])) as { Node?: { User?: unknown; Tags?: unknown; StableID?: unknown; Name?: unknown; ComputedName?: unknown; Hostinfo?: { OS?: unknown } | null }; UserProfile?: { ID?: unknown } };
    const user = typeof value.UserProfile?.ID === 'number' ? value.UserProfile.ID : typeof value.Node?.User === 'number' ? value.Node.User : undefined;
    const dnsName = shown(value.Node?.Name)?.replace(/\.$/, '');
    // the name is the machine's in Tailscale: the host name an iPhone gives is "localhost"
    return { user, tagged: Array.isArray(value.Node?.Tags) && value.Node.Tags.length > 0, id: shown(value.Node?.StableID), name: shown(value.Node?.ComputedName) ?? dnsName?.split('.')[0], dnsName, os: shown(value.Node?.Hostinfo?.OS) };
  } catch (error) {
    if (saysNo(error)) return undefined;
    throw error;
  }
}

/** The user this machine's Tailscale is signed in as (`Self.UserID`); undefined when it is not running, and it throws when Tailscale did not answer. */
export async function tailscaleSelfUser(ask: Run = run): Promise<number | undefined> {
  try {
    const value = (await askJson(ask, ['status', '--json'])) as { BackendState?: unknown; Self?: { UserID?: unknown } };
    if (typeof value.BackendState !== 'string') throw new Error('tailscale status has no BackendState');
    return value.BackendState === 'Running' && typeof value.Self?.UserID === 'number' ? value.Self.UserID : undefined;
  } catch (error) {
    if (saysNo(error)) return undefined;
    throw error;
  }
}

const TTL_MS = 30_000;
const NO_TTL_MS = 5_000;

/** The device behind a connection. `id` is its stable id in Tailscale, or its address when Tailscale did not say; `own` is whether it gets in with no token, and `unanswered` that Tailscale did not say, which is not a no. */
export type RemoteDevice = { id: string; name: string; dnsName: string | null; address: string; os: string | null; own: boolean; unanswered?: true };

/**
 * Which device a connection that arrives on a tailnet address is, and whether it is one of this machine's owner's own, which is what lets it in with no token: Tailscale itself says who the device
 * belongs to (`whois`) and it is the user this machine is signed in as, and the device has no tags. An address outside the tailnet (a loopback client, an SSH tunnel) is no device, and
 * neither is one of this machine's own addresses: a local process that dials this host's tailnet IP arrives from that very IP, and `whois` would call it the owner's, so it goes to the token
 * like any local client. What Tailscale answered is kept for 30 seconds (5 when it is not an own device), so a removed device is out within the half minute and a connection costs no process.
 * When Tailscale did not answer nothing is kept, so the next connection asks again, and the device is not an own one meanwhile.
 */
export function deviceLookup({ whois = tailscaleWhois, selfUser = tailscaleSelfUser, now = Date.now, own = ownAddresses }: { whois?: (ip: string) => Promise<TailnetIdentity | undefined>; selfUser?: () => Promise<number | undefined>; now?: () => number; own?: () => string[] } = {}) {
  const kept = new Map<string, { until: number; device: RemoteDevice }>();
  const asking = new Map<string, Promise<RemoteDevice>>();
  const ask = async (ip: string): Promise<RemoteDevice> => {
    const [whoAnswer, meAnswer] = await Promise.allSettled([whois(ip), selfUser()]);
    const who = whoAnswer.status === 'fulfilled' ? whoAnswer.value : undefined;
    const me = meAnswer.status === 'fulfilled' ? meAnswer.value : undefined;
    const mine = who !== undefined && me !== undefined && who.tagged === false && who.user === me;
    const device: RemoteDevice = { id: who?.id ?? ip, name: who?.name ?? ip, dnsName: who?.dnsName ?? null, address: ip, os: who?.os ?? null, own: mine };
    const failed = [whoAnswer, meAnswer].filter((answer) => answer.status === 'rejected');
    for (const { reason } of failed) log.warn(`Tailscale did not answer about ${ip}`, reason);
    // a no from one of the two settles it, whatever happened to the other
    const no = (whoAnswer.status === 'fulfilled' && (who === undefined || who.tagged)) || (meAnswer.status === 'fulfilled' && me === undefined);
    if (failed.length > 0 && no === false) return { ...device, unanswered: true };
    kept.set(ip, { until: now() + (mine ? TTL_MS : NO_TTL_MS), device });
    return device;
  };
  return async (remote: string | undefined): Promise<RemoteDevice | undefined> => {
    const ip = remote?.replace(/^::ffff:/, '');
    if (ip === undefined || isTailnetAddress(ip) === false || own().some((mine) => mine.toLowerCase().replace(/^::ffff:/, '') === ip)) return undefined;
    const known = kept.get(ip);
    if (known !== undefined && known.until > now()) return known.device;
    // an app opens several connections at once: they wait for one answer
    const answer = asking.get(ip) ?? ask(ip).finally(() => asking.delete(ip));
    asking.set(ip, answer);
    return answer;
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
