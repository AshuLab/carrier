import { expect, test, vi } from 'vitest';
import { Disconnected, Refused } from '../../../../src/client/connection/service.ts';
import type { HostConnection } from '../../../../src/client/host/host.ts';
import { preferencesStore } from '../../../../src/client/preferences/preferences.ts';
import { serverSwitch } from './server-switch.ts';

test('a server the person stopped is not started by the next connection, until they start it', async () => {
  const preferences = preferencesStore({ getItem: () => null, setItem: () => {} });
  const connection = { ask: vi.fn(async (): Promise<unknown> => undefined), again: vi.fn() };
  const server = serverSwitch(preferences, () => connection as unknown as HostConnection);
  expect(server.starts()).toBe(true);
  connection.ask.mockRejectedValueOnce(new Refused('no', undefined));
  await expect(server.stop()).rejects.toThrow('no');
  expect(server.starts()).toBe(true);
  connection.ask.mockRejectedValueOnce(new Disconnected('the connection ended'));
  await server.stop();
  expect(server.starts()).toBe(false);
  server.start();
  expect([server.starts(), connection.again.mock.calls.length]).toEqual([true, 1]);
});
