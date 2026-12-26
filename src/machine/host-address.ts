import { isAllowedHost, defaultPort } from '../connection/access/address.ts';
import { MachineRefused } from './refused.ts';

/** A place the network encrypts, or that never leaves the machine: loopback, Tailscale's addresses and its names. */
function isPrivate(host: string): boolean {
  const name = host.replace(/^\[|\]$/g, '');
  return name === 'localhost' || name.endsWith('.ts.net') || name.startsWith('fd7a:115c:a1e0:') || isAllowedHost(name);
}

/**
 * The URL of a `carrier server` from what the person typed (`mac.tail1.ts.net`, `100.101.102.103:47770`, `wss://host`), by the rules of the apps (`serverURL` of `ServerAddress.swift`):
 * `ws://` and the server's own port when they are left out, no path, query or credentials, and a plain `ws://` only to a private place, since the token would travel in the clear.
 */
export function hostUrl(text: string): string {
  const typed = text.trim();
  const invalid = new MachineRefused(`"${typed}" is not the address of a server`, 'host.addressInvalid');
  let url: URL;
  try {
    url = new URL(typed.includes('://') ? typed : `ws://${typed}`);
  } catch {
    throw invalid;
  }
  const plain = url.protocol === 'ws:';
  if ((plain || url.protocol === 'wss:') === false || url.hostname === '' || url.username !== '' || url.password !== '' || url.search !== '' || url.hash !== '' || url.pathname !== '/') throw invalid;
  if (plain && isPrivate(url.hostname) === false) throw new MachineRefused(`A plain ws:// address must be on Tailscale or this machine: use wss:// for ${url.hostname}`, 'host.addressInsecure', { host: url.hostname });
  const port = url.port === '' && plain && /:80\/?$/.test(typed) === false ? `:${defaultPort}` : url.port === '' ? '' : `:${url.port}`;
  return `${url.protocol}//${url.hostname}${port}`;
}

/** What a host nobody named is called: its address, and of a Tailscale name only the machine's own label. */
export function hostName(url: string): string {
  const { hostname } = new URL(url);
  return hostname.endsWith('.ts.net') ? hostname.split('.')[0]! : hostname;
}
