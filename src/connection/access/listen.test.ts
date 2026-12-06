import { expect, test } from 'vitest';
import { isTailscaleListen, resolveListen } from './listen.ts';
import type { TailscaleInfo } from './tailscale.ts';

const running: TailscaleInfo = { installed: true, state: 'Running', ips: ['100.108.58.59'], dnsName: 'mac.tail1.ts.net' };

test('an address is checked as --listen always was, and tailscale is only a word for this machine\'s address', () => {
  expect(isTailscaleListen('tailscale')).toBe(true);
  expect(isTailscaleListen('tailscale:5000')).toBe(true);
  for (const value of ['tailscale:', 'tailscale:x', 'Tailscale', '100.64.0.1:1', ' tailscale']) expect(isTailscaleListen(value), value).toBe(false);
});

test('a plain address is the one parseListen gives, and a refused one still throws', async () => {
  expect(await resolveListen('127.0.0.1:47791')).toEqual({ host: '127.0.0.1', port: 47791 });
  await expect(resolveListen('192.168.1.5:47770')).rejects.toThrow('not a loopback or Tailscale');
});

test('tailscale is its IPv4 address on the default port, or the one given', async () => {
  expect(await resolveListen('tailscale', { info: async () => running })).toEqual({ host: '100.108.58.59', port: 47770 });
  expect(await resolveListen('tailscale:5000', { info: async () => running })).toEqual({ host: '100.108.58.59', port: 5000 });
  await expect(resolveListen('tailscale:70000', { info: async () => running })).rejects.toThrow('no port');
});

test('it waits for Tailscale to run, saying so once, and listens as soon as it does', async () => {
  const answers: TailscaleInfo[] = [{ installed: true, state: 'Stopped', ips: [], dnsName: null }, { installed: true, state: 'Starting', ips: ['100.108.58.59'], dnsName: null }, running];
  const said: string[] = [];
  const pauses: number[] = [];
  const address = await resolveListen('tailscale', { info: async () => answers.shift()!, pause: async (ms) => void pauses.push(ms), say: (text) => said.push(text) });
  expect(address.host).toBe('100.108.58.59');
  expect(pauses).toEqual([5000, 5000]);
  expect(said).toEqual(['waiting for Tailscale (it is Stopped) to listen on its address']);
});

test('no Tailscale on the machine is an error, not a wait', async () => {
  await expect(resolveListen('tailscale', { info: async () => ({ installed: false }), pause: async () => { throw new Error('must not wait'); } })).rejects.toThrow('not installed');
});
