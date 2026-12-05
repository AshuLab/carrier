import { expect, test } from 'vitest';
import { parseTailscaleStatus, tailscaleInfo } from './tailscale.ts';

const running = JSON.stringify({ BackendState: 'Running', Self: { TailscaleIPs: ['100.101.102.103', 'fd7a:115c:a1e0::1'], DNSName: 'mac-casa.tail1234.ts.net.' } });

test('Tailscale running gives its IPv4 addresses and its name without the final dot', () => {
  expect(parseTailscaleStatus(running)).toEqual({ installed: true, state: 'Running', ips: ['100.101.102.103'], dnsName: 'mac-casa.tail1234.ts.net' });
});

test('a signed-out Tailscale has a state and no addresses; text that is not JSON is an unknown state', () => {
  expect(parseTailscaleStatus(JSON.stringify({ BackendState: 'NeedsLogin' }))).toEqual({ installed: true, state: 'NeedsLogin', ips: [], dnsName: null });
  expect(parseTailscaleStatus('nope')).toEqual({ installed: true, state: 'Unknown', ips: [], dnsName: null });
});

test('no Tailscale command line is not installed; the app inside Applications is tried after the PATH', async () => {
  const tried: string[] = [];
  const missing = Object.assign(new Error('no'), { code: 'ENOENT' });
  expect(await tailscaleInfo(async (command) => { tried.push(command); throw missing; })).toEqual({ installed: false });
  expect(tried).toEqual(['tailscale', '/Applications/Tailscale.app/Contents/MacOS/Tailscale']);
  expect((await tailscaleInfo(async (command) => { if (command === 'tailscale') throw missing; return running; })).installed).toBe(true);
});

test('a Tailscale that fails is installed and stopped', async () => {
  expect(await tailscaleInfo(async () => { throw new Error('exit 1'); })).toEqual({ installed: true, state: 'Stopped', ips: [], dnsName: null });
});
