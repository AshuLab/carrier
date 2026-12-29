import { afterEach, beforeEach, expect, test, vi } from 'vitest';
import type { OpenTransport } from '../../../../src/client/connection/transport.ts';
import { fakeMemory, fakeService, settled } from '../../../../src/client/base/fake.ts';
import { executionOutput } from './epics/readings.ts';
import { AWAY_MS, fleetConnection, LOOKING_MS } from './fleet.ts';

beforeEach(() => void vi.useFakeTimers());
afterEach(() => void vi.useRealTimers());

test('Fleet is off until it is started, then read at each turn, slower when nobody looks', async () => {
  const { open, opened } = fakeService();
  const problem = new Error('no config');
  const startIt = vi.fn(() => Promise.reject(problem));
  const fleet = fleetConnection(open, startIt, fakeMemory());
  fleet.start();
  opened[0]!.end('noService');
  expect(fleet.state().status).toBe('noService');
  await fleet.startFleet();
  expect(fleet.starting.state()).toEqual({ starting: false, problem });

  await vi.advanceTimersByTimeAsync(LOOKING_MS);
  const service = opened[1]!;
  service.hello();
  await service.reply(service.take('snapshot'), { epics: [] });
  expect(fleet.snapshot.state().value).toEqual({ epics: [] });
  fleet.setLooking(false);
  await vi.advanceTimersByTimeAsync(AWAY_MS - 1);
  expect(service.sent).toEqual([]);
  await vi.advanceTimersByTimeAsync(1);
  await service.refuse(service.take('snapshot'), 'busy');
  expect(fleet.snapshot.state()).toMatchObject({ value: { epics: [] }, refused: { code: 'busy' } }); // what was read stays
  fleet.stop();
});

test('the output of an execution is read to its end and no further', async () => {
  const { open, opened } = fakeService();
  const fleet = fleetConnection(open, async () => ({}), fakeMemory());
  fleet.start();
  const service = opened[0]!;
  service.hello();
  const output = executionOutput(fleet, 'x');
  output.start();
  await service.reply(service.take('events'), { events: [{ id: 1 }], next: 1, running: false, structured: true });
  const second = service.take('events');
  expect(second).toMatchObject({ after: 1 });
  await service.reply(second, { events: [], next: 1, running: false, structured: true });
  expect(output.state()).toMatchObject({ events: [{ id: 1 }], running: false, loaded: true });
  await vi.advanceTimersByTimeAsync(LOOKING_MS);
  await settled();
  expect(service.sent.filter(({ cmd }) => cmd === 'events')).toEqual([]);
  fleet.stop();
});

test('what waits for git goes on a connection of its own, so a pause is not held back', () => {
  const sent: string[][] = [];
  const connections: Parameters<OpenTransport>[1][] = [];
  const fleet = fleetConnection((_service, on) => {
    const mine: string[] = [];
    sent.push(mine);
    connections.push(on);
    return { send: (text) => void mine.push(JSON.parse(text).cmd), close: () => {} };
  }, async () => ({}), fakeMemory());
  fleet.start();
  connections[0]!.message(JSON.stringify({ event: 'hello', protocol: 3 }));
  void fleet.ask('files', { repo: 'o/r', issue: 1 }).catch(() => {});
  void fleet.ask('pause', {}).catch(() => {});
  expect(sent).toEqual([['snapshot', 'pause'], ['files']]);
  fleet.stop();
});
