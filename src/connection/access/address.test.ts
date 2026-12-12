import { expect, test } from 'vitest';
import { defaultListen, isAllowedHost, parseListen } from './address.ts';

test('hosts: loopback and Tailscale only', () => {
  for (const host of ['127.0.0.1', '127.8.9.1', '::1', '100.64.0.1', '100.127.255.254']) expect(isAllowedHost(host), host).toBe(true);
  for (const host of ['0.0.0.0', '::', '192.168.1.5', '10.0.0.1', '100.63.0.1', '100.128.0.1', '8.8.8.8', 'localhost', 'example.com', '']) expect(isAllowedHost(host), host).toBe(false);
});

test('parseListen reads host:port and refuses a bad port or a host that is not allowed', () => {
  expect(parseListen('127.0.0.1:7788')).toEqual({ host: '127.0.0.1', port: 7788 });
  expect(parseListen('[::1]:7788')).toEqual({ host: '::1', port: 7788 });
  expect(parseListen('100.101.102.103:1')).toEqual({ host: '100.101.102.103', port: 1 });
  expect(() => parseListen('0.0.0.0:7788')).toThrow(/not a loopback/);
  expect(() => parseListen('127.0.0.1')).toThrow(/no port/);
  expect(() => parseListen('127.0.0.1:0')).toThrow(/no port/);
  expect(() => parseListen('127.0.0.1:70000')).toThrow(/no port/);
});

test('the default is this machine only', () => {
  expect(parseListen(defaultListen).host).toBe('127.0.0.1');
});
