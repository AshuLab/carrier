import { expect, test } from 'vitest';
import { duration, serverStatusLines, supervised, type ServerFacts } from './server-status.ts';

const T0 = Date.UTC(2026, 11, 5, 15, 4);
const base: ServerFacts = {
  running: { pid: 7, host: '100.108.58.59', port: 47770, startedAt: T0, serverId: 'abc', version: '0.27.0' },
  job: { installed: true, loaded: true, listen: 'tailscale:47770', pid: 7 },
  tokenFile: '/c/server.token', logFile: '/c/server/logs/server.log',
  tailscale: { installed: true, state: 'Running', ips: ['100.108.58.59'], dnsName: 'mac.tail1.ts.net' },
  now: T0 + (3 * 3600 + 12 * 60 + 5) * 1000,
};

test('a time is said with its two biggest units', () => {
  expect(duration(40_000)).toBe('40s');
  expect(duration(12 * 60_000 + 5000)).toBe('12m 5s');
  expect(duration((3 * 3600 + 12 * 60) * 1000)).toBe('3h 12m');
  expect(duration((2 * 86_400 + 5 * 3600 + 59 * 60) * 1000)).toBe('2d 5h');
  expect(duration(-5)).toBe('0s');
});

test('the process is the supervised one only when launchd keeps the very process that runs', () => {
  expect(supervised(base)).toBe(true);
  expect(supervised({ ...base, job: { ...base.job, pid: 8 } })).toBe(false); // a server by hand beside the job
  expect(supervised({ ...base, job: { ...base.job, loaded: false } })).toBe(false);
  expect(supervised({ ...base, running: undefined })).toBe(false);
});

test('a running server says how long, where, who started it, the token, Tailscale and the log', () => {
  const text = serverStatusLines(base).join('\n');
  expect(text).toContain('Carrier server is running (pid 7, version 0.27.0).');
  expect(text).toContain('3h 12m');
  expect(text).toContain('100.108.58.59:47770');
  expect(text).toContain('yes: the login job starts it at login and again after a crash');
  expect(text).toContain('installed, listens on tailscale:47770');
  expect(text).toContain('mac.tail1.ts.net (100.108.58.59)');
  expect(text).toContain('/c/server.token');
  expect(text).toContain('carrier server logs');
});

test('a server by hand says it is not restarted, and how to have it be', () => {
  const byHand = serverStatusLines({ ...base, job: { installed: false, loaded: false, listen: undefined, pid: undefined } }).join('\n');
  expect(byHand).toContain('no: it was started by hand, so it is not started at login nor after a crash (`carrier server install` does)');
  expect(byHand).toContain('not installed');
  const beside = serverStatusLines({ ...base, job: { ...base.job, pid: 99 } }).join('\n');
  expect(beside).toContain('outside the login job');
});

test('a server that is not running says how to start it, and what the login job is', () => {
  const none = serverStatusLines({ ...base, running: undefined, job: { installed: false, loaded: false, listen: undefined, pid: undefined } }).join('\n');
  expect(none).toContain('Carrier server is not running.');
  expect(none).toContain('carrier server start [--listen');
  expect(none).toContain('carrier server install');
  const withJob = serverStatusLines({ ...base, running: undefined, job: { installed: true, loaded: false, listen: '127.0.0.1:47770', pid: undefined } }).join('\n');
  expect(withJob).toContain('installed, listens on 127.0.0.1:47770, not loaded');
  expect(withJob).not.toContain('install [--listen');
});

test('Tailscale is said in words for each state', () => {
  const words = (tailscale: ServerFacts['tailscale']) => serverStatusLines({ ...base, tailscale }).join('\n');
  expect(words({ installed: false })).toContain('not installed (another device needs the token');
  expect(words({ installed: true, state: 'NeedsLogin', ips: [], dnsName: null })).toContain('signed out: open Tailscale');
  expect(words({ installed: true, state: 'Stopped', ips: [], dnsName: null })).toContain('stopped: open Tailscale');
});
