import { afterEach, beforeEach, expect, test, vi } from 'vitest';
import { Disconnected } from '../../connection/service.ts';
import type { OpenTransport } from '../../connection/transport.ts';
import { fakeService, settled } from '../base/fake.ts';
import { MOST_APART } from '../base/link.ts';
import { hostConnection } from './host.ts';

beforeEach(() => void vi.useFakeTimers());
afterEach(() => void vi.useRealTimers());

test('says everything that is followed at once, and tells each follower to read at the start, at its change and after a reconnection', () => {
  const { open, opened } = fakeService();
  const host = hostConnection(open, 100);
  const reads = { list: 0, a: 0, b: 0 };
  host.follow('sessions', () => void reads.list++);
  const leave = host.follow('session:a', () => void reads.a++);
  host.start();
  opened[0]!.hello();
  expect(opened[0]!.take('subscribe')).toMatchObject({ sessions: true, sessionIds: ['a'] });
  expect(reads).toEqual({ list: 1, a: 1, b: 0 });

  host.follow('session:b', () => void reads.b++);
  expect(opened[0]!.take('subscribe')).toMatchObject({ sessions: true, sessionIds: ['a', 'b'] });
  opened[0]!.say({ event: 'changed', topic: 'session', sessionId: 'a', cursor: 3 });
  opened[0]!.say({ event: 'changed', topic: 'sessions', rev: 2 });
  expect(reads).toEqual({ list: 2, a: 2, b: 1 });

  leave();
  expect(opened[0]!.take('subscribe')).toMatchObject({ sessionIds: ['b'] });
  opened[0]!.end('lost');
  expect(host.state().status).toBe('lost');
  vi.advanceTimersByTime(100);
  opened[1]!.hello();
  expect(opened[1]!.take('subscribe')).toMatchObject({ sessions: true, sessionIds: ['b'] });
  expect(reads).toEqual({ list: 3, a: 2, b: 2 });
});

test('does not try again with no access or with another protocol, nor after it is stopped', () => {
  for (const finish of ['denied', 'protocol', 'stop'] as const) {
    const { open, opened } = fakeService();
    const host = hostConnection(open, 100);
    host.start();
    if (finish === 'denied') opened[0]!.end('denied');
    if (finish === 'protocol') opened[0]!.hello(99);
    if (finish === 'stop') {
      opened[0]!.end('lost');
      host.stop();
    }
    vi.advanceTimersByTime(1000);
    expect(opened, finish).toHaveLength(1);
    expect(host.state().status).toBe({ denied: 'denied', protocol: 'otherVersion', stop: 'lost' }[finish]);
  }
});

test('a request with no connection, or whose connection ends, is rejected as not answered', async () => {
  const { open, opened } = fakeService();
  const host = hostConnection(open);
  await expect(host.ask('list', {})).rejects.toBeInstanceOf(Disconnected);
  host.start();
  opened[0]!.hello();
  const asked = expect(host.ask('list', {})).rejects.toBeInstanceOf(Disconnected);
  opened[0]!.end('lost');
  await asked;
});

test('what can take long goes on a connection of its own, which ends with its answer or with the host', async () => {
  const connections: { sent: string[]; closed: boolean; on: Parameters<OpenTransport>[1] }[] = [];
  const host = hostConnection((_service, on) => {
    const one = { sent: [] as string[], closed: false, on };
    connections.push(one);
    return { send: (text) => void one.sent.push(JSON.parse(text).cmd), close: () => void (one.closed = true) };
  });
  host.start();
  const [main] = connections;
  main!.on.message(JSON.stringify({ event: 'hello', protocol: 3 }));
  const slow = host.ask('providers', {});
  void host.ask('answer', { sessionId: 's', approvalId: 'a', choiceId: 'allow' }).catch(() => {});
  expect(connections.map(({ sent }) => sent)).toEqual([['subscribe', 'answer'], ['providers']]);
  connections[1]!.on.message(JSON.stringify({ id: 1, ok: true, data: { accounts: [] } }));
  expect([await slow, connections[1]!.closed, main!.closed]).toEqual([{ accounts: [] }, true, false]);

  const cut = host.ask('providers', {});
  connections[2]!.on.ended('lost');
  await expect(cut).rejects.toBeInstanceOf(Disconnected);
  const left = host.ask('providers', {});
  host.stop();
  await expect(left).rejects.toBeInstanceOf(Disconnected);
  expect(connections[3]!.closed).toBe(true);
});

test('of many slow requests at once, the ones over the limit wait for a connection to end, or for the host to', async () => {
  const connections: { closed: boolean; on: Parameters<OpenTransport>[1] }[] = [];
  const host = hostConnection((_service, on) => {
    const one = { closed: false, on };
    connections.push(one);
    return { send: () => {}, close: () => void (one.closed = true) };
  });
  host.start();
  connections[0]!.on.message(JSON.stringify({ event: 'hello', protocol: 3 }));
  const asked = Array.from({ length: MOST_APART + 2 }, () => host.ask('providers', {}));
  const answers = Promise.allSettled(asked);
  const apart = () => connections.slice(1);
  expect(apart()).toHaveLength(MOST_APART);
  apart()[0]!.on.message(JSON.stringify({ id: 1, ok: true, data: { accounts: [] } }));
  await settled();
  expect(apart()).toHaveLength(MOST_APART + 1);
  host.stop();
  expect((await answers).map(({ status }) => status)).toEqual(['fulfilled', ...Array(MOST_APART + 1).fill('rejected')]);
  expect(apart()).toHaveLength(MOST_APART + 1);
  expect(apart().every(({ closed }) => closed)).toBe(true);
});
