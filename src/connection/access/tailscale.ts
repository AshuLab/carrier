import { execFile } from 'node:child_process';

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
