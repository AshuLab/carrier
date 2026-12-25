import { afterEach, beforeEach, expect, test, vi } from 'vitest';
import { Disconnected } from '../../connection/service.ts';
import { fakeService } from '../base/fake.ts';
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
