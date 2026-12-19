import { encode } from 'uqr';
import { isAllowedHost } from '../../../connection/access/address.ts';
import type { TailscaleInfo } from '../../../connection/access/tailscale.ts';

/** The server code: what a phone scans to add this server (`carrier://server?url=ws://<host>:<port>&id=<serverId>[&token=<token>]`, the contract fixture of `apple/Tests/Fixtures/server-code.json`). */
export type ServerCode = { address: string; link: string };

const isLoopback = (host: string) => host === '::1' || host.startsWith('127.');

/**
 * The address a phone reaches, as the Mac's Server page gives it (`serverShareAddress`): the Tailscale name and port when the server listens on Tailscale, else host:port.
 * Null when the server listens only on this machine, which no phone reaches.
 */
export function serverCodeAddress(listen: { host: string; port: number }, tailscale: TailscaleInfo): string | null {
  if (isLoopback(listen.host) || isAllowedHost(listen.host) === false) return null;
  const name = tailscale.installed && tailscale.state === 'Running' && tailscale.ips.includes(listen.host) ? tailscale.dnsName : null;
  return `${name ?? listen.host}:${listen.port}`;
}

/** The code of a running server: null when it does not run or no phone reaches it. */
export function serverCode(running: { host: string; port: number; serverId: string } | undefined, tailscale: TailscaleInfo, token?: string): ServerCode | null {
  const address = running === undefined ? null : serverCodeAddress(running, tailscale);
  return running === undefined || address === null ? null : { address, link: serverCodeLink(address, running.serverId, token) };
}

// `:` and `/` are legal in a query, so the address stays readable; every other character that is not unreserved is percent-encoded
const part = (value: string) => encodeURIComponent(value).replace(/%3A/g, ':').replace(/%2F/g, '/');

/** The link of the code. The token goes in only when given: the person asked for it. */
export const serverCodeLink = (address: string, id: string, token?: string): string =>
  `carrier://server?url=${part(`ws://${address}`)}&id=${part(id)}${token === undefined ? '' : `&token=${part(token)}`}`;

/**
 * The QR of `text`, two rows of modules to a line with half blocks so a phone reads it from a terminal. With `color` each line is black on white whatever the terminal's theme;
 * without it (a pipe, a file) the light modules are the blocks, which reads right on a dark background.
 */
export function qrLines(text: string, color: boolean): string[] {
  const { data } = encode(text, { border: 2 });
  const lines: string[] = [];
  for (let row = 0; row < data.length; row += 2) {
    let line = '';
    for (let column = 0; column < data.length; column++) {
      // a block is drawn where the module is dark on black-on-white, and where it is light on a dark background
      const [top, bottom] = [data[row]![column]! === color, (data[row + 1]?.[column] ?? false) === color];
      line += ' ▀▄█'[(top ? 1 : 0) + (bottom ? 2 : 0)];
    }
    lines.push(color ? `\x1b[30;107m${line}\x1b[0m` : line);
  }
  return lines;
}
