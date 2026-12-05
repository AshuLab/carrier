import { isIP } from 'node:net';

/** Where `carrier server` listens when `--listen` is not given: this machine only. */
export const defaultPort = 47_770;
export const defaultListen = `127.0.0.1:${defaultPort}`;

export type ListenAddress = { host: string; port: number };

/** A loopback address or one of Tailscale's (100.64.0.0/10): an allowlist, so an address that reaches the open internet is refused. */
export function isAllowedHost(host: string): boolean {
  if (isIP(host) === 6) return host === '::1';
  if (isIP(host) !== 4) return false;
  const [first, second] = host.split('.').map(Number) as [number, number];
  return first === 127 || (first === 100 && second >= 64 && second <= 127);
}

/** `host:port`, as `--listen` gives it. Throws with the reason when the port is not 1 to 65535 or the host is not allowed. */
export function parseListen(value: string): ListenAddress {
  const split = value.lastIndexOf(':');
  const host = split < 0 ? '' : value.slice(0, split).replace(/^\[|\]$/g, '');
  const port = split < 0 ? Number.NaN : Number(value.slice(split + 1));
  if (Number.isInteger(port) === false || port < 1 || port > 65_535) throw new Error(`"${value}" has no port between 1 and 65535 (expected host:port)`);
  if (isAllowedHost(host) === false) throw new Error(`"${host}" is not a loopback or Tailscale (100.64.0.0/10) address`);
  return { host, port };
}
