import { setTimeout as sleep } from 'node:timers/promises';
import { defaultPort, parseListen, type ListenAddress } from './address.ts';
import { tailscaleInfo, type TailscaleInfo } from './tailscale.ts';

/** `--listen tailscale` (or `tailscale:<port>`): this machine's Tailscale address, whatever it turns out to be. */
const tailscaleListen = /^tailscale(?::(\d+))?$/;

export const isTailscaleListen = (value: string): boolean => tailscaleListen.test(value);

const WAIT_MS = 5000;

/**
 * Where `--listen` says to listen. An address is checked as `parseListen` does; `tailscale` is resolved to this machine's Tailscale IPv4 once Tailscale runs, and waits for that (looking again
 * every five seconds, saying once what it waits for): at login Tailscale may not be up yet, and a server that exits for it would be started again by launchd in a loop with nothing to bind to.
 * Throws when Tailscale is not installed at all, which no wait fixes.
 */
export async function resolveListen(
  value: string,
  { info = tailscaleInfo, pause = (ms: number) => sleep(ms), say = (_text: string) => {} }: { info?: () => Promise<TailscaleInfo>; pause?: (ms: number) => Promise<unknown>; say?: (text: string) => void } = {},
): Promise<ListenAddress> {
  const match = tailscaleListen.exec(value);
  if (match === null) return parseListen(value);
  const port = match[1] === undefined ? defaultPort : Number(match[1]);
  if (Number.isInteger(port) === false || port < 1 || port > 65_535) throw new Error(`"${value}" has no port between 1 and 65535`);
  let told = false;
  for (;;) {
    const tailscale = await info();
    if (tailscale.installed === false) throw new Error('Tailscale is not installed on this machine, so there is no Tailscale address to listen on');
    const ip = tailscale.state === 'Running' ? tailscale.ips[0] : undefined;
    if (ip !== undefined) return { host: ip, port };
    if (told === false) say(`waiting for Tailscale (it is ${tailscale.state}) to listen on its address`);
    told = true;
    await pause(WAIT_MS);
  }
}
