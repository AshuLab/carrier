import { mkdtempSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { expect, test, vi } from 'vitest';
import { FakeClock } from '../orchestration/fake.ts';
import { openSessionsDatabase } from './db.ts';
import { FakeGit, FakeRemoteHost, fakeProjects } from './fake.ts';
import { idleExit } from './idle.ts';
import { createOtherHosts } from './other-hosts.ts';
import { createdElsewhere } from './schema.ts';
import { createSessions } from './sessions.ts';

const minute = 60_000;
function setup(live = () => 0) {
  const clock = new FakeClock();
  const exit = vi.fn(async () => {});
  return { clock, exit, idle: idleExit({ clock, live, exit }) };
}

test('with no client and no session the host exits a minute after it started', async () => {
  const { clock, exit } = setup();
  await clock.advance(minute - 1);
  expect(exit).not.toHaveBeenCalled();
  await clock.advance(1);
  expect(exit).toHaveBeenCalledTimes(1);
});

test('a client keeps it up, and the minute counts from the moment the last one leaves', async () => {
  const { clock, exit, idle } = setup();
  await clock.advance(30_000);
  idle.joined();
  idle.joined();
  await clock.advance(10 * minute);
  idle.left();
  await clock.advance(10 * minute);
  expect(exit).not.toHaveBeenCalled();
  idle.left();
  await clock.advance(minute - 1);
  expect(exit).not.toHaveBeenCalled();
  await clock.advance(1);
  expect(exit).toHaveBeenCalledTimes(1);
});

test('a live session keeps it up, and the minute counts from the recheck that finds none', async () => {
  let live = 1;
  const { clock, exit, idle } = setup(() => live);
  await clock.advance(10 * minute);
  expect(exit).not.toHaveBeenCalled();
  live = 0;
  idle.recheck();
  await clock.advance(minute);
  expect(exit).toHaveBeenCalledTimes(1);
});

test('stop cancels the countdown', async () => {
  const { clock, exit, idle } = setup();
  idle.stop();
  await clock.advance(5 * minute);
  expect(exit).not.toHaveBeenCalled();
});

test('an answer still to come from another host keeps it up, with one client there, and the minute counts from when it came', async () => {
  const dir = mkdtempSync(join(tmpdir(), 'idle-'));
  const db = openSessionsDatabase(join(dir, 'sessions.db'));
  try {
    const serverId = '22222222-2222-4222-8222-222222222222';
    db.insert(createdElsewhere).values({ creatorSessionId: 'gone', serverId, requestId: 'r', sessionId: 'far', title: 'Far' }).run();
    let answered = false;
    const mini = Object.assign(new FakeRemoteHost(), { serverId });
    mini.answers = {
      subscribe: () => ({}),
      firstTasks: () => ({ sessions: [{ sessionId: 'far', title: 'Far', working: !answered, ...(answered && { ended: { outcome: 'ok', answer: 'done' } }) }] }),
    };
    const clock = new FakeClock();
    const git = new FakeGit();
    const exit = vi.fn(async () => {});
    let recheck = () => {};
    const otherHosts = createOtherHosts({ clock, allowed: () => [{ serverId, name: 'Mini', address: 'ws://mini' }], connect: mini.connect });
    const sessions = createSessions({ db, otherHosts, agents: () => [], clock, runners: {}, env: {}, git, projects: fakeProjects(git, clock), binaryFound: () => true, ages: () => ({ archiveAfterDays: 15, deleteAfterDays: 30 }), onLiveChange: () => recheck() });
    recheck = idleExit({ clock, live: sessions.liveCount, exit }).recheck;
    sessions.wakePending();
    await vi.waitFor(() => expect(mini.requests.at(-1)?.cmd).toBe('firstTasks'));
    await new Promise((resolve) => setImmediate(resolve)); // the connection's own time limits are over before the clock moves
    await clock.advance(10 * minute);
    expect(exit).not.toHaveBeenCalled();
    expect(mini.connections).toBe(1);
    answered = true;
    mini.notice({ event: 'changed', topic: 'sessions', rev: 1 });
    await vi.waitFor(() => expect(mini.connections).toBe(0));
    await clock.advance(minute - 1);
    expect(exit).not.toHaveBeenCalled();
    await clock.advance(1);
    expect(exit).toHaveBeenCalledTimes(1);
  } finally {
    db.$client.close();
    rmSync(dir, { recursive: true, force: true });
  }
});
