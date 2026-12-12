import { execFileSync } from 'node:child_process';
import { chmodSync, existsSync, mkdirSync, mkdtempSync, readFileSync, realpathSync, rmSync, truncateSync, utimesSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { afterEach, beforeEach, expect, test, vi } from 'vitest';
import { FakeClock } from '../orchestration/fake.ts';
import { openSessionsDatabase } from './db.ts';
import { FakeChatRunner, FakeShell, fakeProjects } from './fake.ts';
import { type Git, realGit } from './git.ts';
import { createSessions } from './sessions.ts';
import { MAX_CHANGES } from './snapshot.ts';

// The starting state and what changed since (docs/specs/file-explorer.md, ADR 0092), over real repositories with a fake agent.

let dir: string;
let work: string;
beforeEach(() => {
  dir = realpathSync(mkdtempSync(join(tmpdir(), 'st-')));
  work = join(dir, 'work');
  mkdirSync(work);
  vi.stubEnv('CARRIER_HOME', join(dir, 'home'));
});
afterEach(() => {
  rmSync(dir, { recursive: true, force: true });
  vi.unstubAllEnvs();
});

const run = (args: string[], cwd = work) => execFileSync('git', ['-c', 'user.name=t', '-c', 'user.email=t@t', '-c', 'commit.gpgsign=false', ...args], { cwd, encoding: 'utf8' });
const file = (path: string, content = 'one\n') => {
  mkdirSync(join(work, path, '..'), { recursive: true });
  writeFileSync(join(work, path), content);
};
const repository = (...committed: string[]) => {
  run(['init', '-q', '-b', 'main']);
  for (const path of committed) file(path);
  if (committed.length === 0) return;
  run(['add', '-f', ...committed]);
  run(['commit', '-qm', 'base']);
};

function setup(git: Git = realGit) {
  const claude = new FakeChatRunner();
  claude.setup = (conversation) => void (conversation.nativeId = 'native');
  const clock = new FakeClock();
  const sessions = createSessions({ db: openSessionsDatabase(join(dir, 'sessions.db')), agents: [{ name: 'claude', account: 'claude' }], clock, runners: { claude }, env: {}, git, shell: new FakeShell(), projects: fakeProjects(git, clock), binaryFound: () => true, ages: () => ({ archiveAfterDays: 15, deleteAfterDays: 30 }), onLiveChange: () => {} });
  const open = async (folder = work) => (await sessions.open({ agent: 'claude', folder })).session.id;
  /** A message, and the turn it starts ended. */
  const say = async (sessionId: string, text = 'go', end: { providerTurnId?: string } = {}) => {
    await sessions.send({ sessionId, text });
    claude.conversations.at(-1)!.emit({ kind: 'turn_end', outcome: 'ok', ...end });
  };
  const changes = async (sessionId: string) => (await sessions.sessionChanges({ sessionId })).files.map((change) => [change.status, change.path, change.added, change.removed]);
  const tracked = async (sessionId: string) => (await sessions.sessionRoot({ sessionId })).tracked;
  return { sessions, claude, open, say, changes, tracked };
}
const refs = () => run(['for-each-ref', '--format=%(refname)', 'refs/carrier']).split('\n').filter(Boolean);

test('what differs from the folder before the first message is listed, committed or not, and what nobody touched is not', async () => {
  repository('kept', 'committed', 'edited', 'gone', 'sub/kept');
  file('.gitignore', 'ignored*\n');
  file('untouched');
  file('dirty');
  run(['add', 'dirty']);
  file('dirty', 'two\n'); // staged one way and on disk another, before the session
  file('edited', 'before the session\n');
  file('big');
  truncateSync(join(work, 'big'), 10 * 1024 * 1024 + 1);
  file('ignored-before');
  const index = () => readFileSync(join(work, '.git', 'index'));
  const before = index();
  const s = setup();
  const id = await s.open();
  expect(await s.tracked(id)).toBe(false); // nothing said yet

  await s.say(id);
  expect(await s.tracked(id)).toBe(true);
  expect(await s.changes(id)).toEqual([]);
  expect(index().equals(before)).toBe(true);

  file('committed', 'one\ntwo\nthree\n');
  run(['commit', '-qm', 'by the agent', 'committed']);
  file('edited', 'after\nmore\n');
  rmSync(join(work, 'gone'));
  file('new', 'a\nb\n');
  file('added', 'a\n');
  run(['add', 'added']);
  file('ignored-after');
  file('ignored-before', 'changed\n');
  file('big', 'small now\n');
  run(['add', 'big']);
  utimesSync(join(work, 'kept'), new Date(), new Date()); // touched, the same bytes
  const listed = await s.sessions.sessionChanges({ sessionId: id });
  expect(listed).toMatchObject({ total: 5, truncated: false });
  // the app's fixture server answers from this file, so its shape is that of a real reply
  const golden = JSON.parse(readFileSync(new URL('../../macos/Tests/Fixtures/chat-explorer.json', import.meta.url), 'utf8')).changes;
  expect(Object.keys(golden).sort()).toEqual(Object.keys(listed).sort());
  for (const change of golden.files) expect(Object.keys(change).sort()).toEqual(Object.keys(listed.files[0]!).sort());
  expect(await s.changes(id)).toEqual([
    ['A', 'added', 1, 0],
    ['M', 'committed', 2, 0],
    ['M', 'edited', 2, 1],
    ['D', 'gone', 0, 1],
    ['U', 'new', 2, 0],
  ]);

  // a second message counts from the same state
  await s.say(id);
  expect((await s.sessions.sessionChanges({ sessionId: id })).total).toBe(5);

  // the index of the session's own goes with a worktree's git folder: it is made again from the ref
  rmSync(join(work, '.git', `carrier-start-${id}`));
  expect((await s.sessions.sessionChanges({ sessionId: id })).total).toBe(5);
});

test('a repository with no commit has a starting state too, an empty one as well', async () => {
  repository();
  const s = setup();
  const empty = await s.open();
  await s.say(empty);
  expect(await s.tracked(empty)).toBe(true);
  file('a');
  expect(await s.changes(empty)).toEqual([['U', 'a', 1, 0]]);

  const second = await s.open();
  await s.say(second);
  expect(await s.changes(second)).toEqual([]);
  run(['add', 'a']);
  expect(await s.changes(second)).toEqual([]); // staging is not a change of what the folder holds
});

test('no filter, hook or fsmonitor runs, and a file a filter rewrote that nobody touched is not marked', async () => {
  repository('plain');
  file('.gitattributes', '*.up filter=up\n');
  file('a.up', 'lower\n');
  run(['add', '-A']);
  run(['commit', '-qm', 'attributes']);
  const ran = join(dir, 'ran');
  const script = join(dir, 'script.sh');
  writeFileSync(script, `#!/bin/sh\ntouch '${ran}'\ntr a-z A-Z\n`);
  chmodSync(script, 0o755);
  run(['config', 'filter.up.clean', script]);
  run(['config', 'filter.up.smudge', script]);
  run(['config', 'filter.up.required', 'true']);
  run(['config', 'core.fsmonitor', script]);
  mkdirSync(join(dir, 'hooks'));
  for (const hook of ['post-index-change', 'reference-transaction']) writeFileSync(join(dir, 'hooks', hook), `#!/bin/sh\ntouch '${ran}'\n`, { mode: 0o755 });
  run(['config', 'core.hooksPath', join(dir, 'hooks')]);
  rmSync(ran, { force: true });
  file('a.up', 'WHAT A SMUDGE WROTE\n'); // on disk before the session, unlike what git has

  const s = setup();
  const id = await s.open();
  await s.say(id);
  expect(await s.tracked(id)).toBe(true);
  expect(await s.changes(id)).toEqual([]);
  file('plain', 'two\n');
  expect(await s.changes(id)).toEqual([['M', 'plain', 1, 1]]);
  expect(existsSync(ran)).toBe(false);
});

test('a folder under a repository counts only what is under it, and a repository inside the folder is no change', async () => {
  repository('app/a', 'outside');
  mkdirSync(join(work, 'app', 'nested'));
  run(['init', '-q'], join(work, 'app', 'nested'));
  const s = setup();
  const id = await s.open(join(work, 'app'));
  await s.say(id);
  expect(await s.tracked(id)).toBe(true);
  file('outside', 'two\n');
  file('beside');
  file('app/a', 'two\n');
  file('app/deeper/b');
  file('app/nested/inside');
  expect(await s.changes(id)).toEqual([['M', 'a', 1, 1], ['U', 'deeper/b', 1, 0]]);
});

test('a folder with no git, or a capture that fails, is not tracked, and the message is sent all the same, once', async () => {
  const s = setup();
  const bare = await s.open();
  expect(s.sessions.send({ sessionId: bare, text: 'go' })).toEqual({});
  expect(s.claude.conversations[0]!.sent).toEqual(['go']);
  expect(await s.tracked(bare)).toBe(false);
  await expect(s.sessions.sessionChanges({ sessionId: bare })).rejects.toMatchObject({ code: 'files.notTracked' });

  repository('a');
  let failing = true;
  const broken = setup({ ...realGit, run: (folder, args, options) => (failing && args.includes('write-tree') ? Promise.resolve({ ok: false, code: 128, stderr: 'no' }) : realGit.run(folder, args, options)) });
  const id = await broken.open();
  await broken.say(id);
  expect(broken.claude.conversations[0]!.sent).toEqual(['go']);
  expect(existsSync(join(work, '.git', `carrier-start-${id}`))).toBe(false);
  failing = false;
  await broken.say(id, 'again');
  expect(await broken.tracked(id)).toBe(false); // what is there now is not where it began
  expect(refs()).toEqual([]);
});

test('a second message is refused while the state is taken, and a delete takes it away from a session with no turn snapshot', async () => {
  repository('a');
  const s = setup();
  const id = await s.open();
  const first = s.sessions.send({ sessionId: id, text: 'one' });
  expect(() => s.sessions.send({ sessionId: id, text: 'two' })).toThrow(expect.objectContaining({ code: 'session.answering' }));
  await expect(s.sessions.delete({ sessionId: id })).rejects.toMatchObject({ code: 'session.busy' });
  expect(s.claude.conversations[0]!.sent).toEqual([]);
  await first;
  expect(s.claude.conversations[0]!.sent).toEqual(['one']);
  expect(refs()).toEqual([`refs/carrier/snapshots/${id}/start`]);

  s.claude.conversations[0]!.emit({ kind: 'turn_end', outcome: 'error' }); // no turn snapshot
  await s.sessions.delete({ sessionId: id });
  expect(refs()).toEqual([]);
  expect(existsSync(join(work, '.git', `carrier-start-${id}`))).toBe(false);
});

test('a plan takes it before the first message reaches the agent', async () => {
  repository('a');
  const s = setup();
  let atSend: string[] = [];
  const spy = s.claude.setup;
  s.claude.setup = (conversation) => {
    spy(conversation);
    const send = conversation.send.bind(conversation);
    conversation.send = (text, command) => {
      atSend = refs();
      send(text, command);
    };
  };
  const { session } = await s.sessions.openPlan({ plan: { agent: 'claude', workspace: { kind: 'folder', folder: work }, text: 'build it' } });
  await vi.waitFor(() => expect(atSend).toEqual([`refs/carrier/snapshots/${session.id}/start`]));
  s.claude.conversations.at(-1)!.emit({ kind: 'turn_end', outcome: 'ok' });
  // the turn's own snapshot is taken beside the test: wait for it, or the folder goes while git still writes in it
  await vi.waitFor(() => expect(refs()).toHaveLength(2));
  file('a', 'two\n');
  expect(await s.changes(session.id)).toEqual([['M', 'a', 1, 1]]);
});

test('a fork counts from the files it was opened with, not from where its source began', async () => {
  repository('a');
  const s = setup();
  const source = await s.open();
  await s.say(source);
  file('a', 'by the source\n');
  file('made-by-the-source');
  await s.say(source, 'more', { providerTurnId: 'turn' });
  const eventId = await vi.waitFor(() => {
    const found = s.sessions.events({ sessionId: source, limit: 200 }).events.findLast((event: any) => event.forkable) as any;
    expect(found).toBeDefined();
    return found.id as number;
  });
  const { session: fork } = await s.sessions.fork({ sessionId: source, eventId });
  await vi.waitFor(() => expect(s.sessions.list({}).sessions.find((row) => row.id === fork.id)).toMatchObject({ preparation: null, state: 'idle' }));
  await s.say(fork.id);
  expect(await s.tracked(fork.id)).toBe(true);
  expect(await s.changes(fork.id)).toEqual([]);
  expect(await s.changes(source)).toEqual([['M', 'a', 1, 1], ['U', 'made-by-the-source', 1, 0]]);
  const { path } = s.sessions.list({}).sessions.find((row) => row.id === fork.id)!.workspace as { path: string };
  writeFileSync(join(path, 'a'), 'by the fork\n');
  expect(await s.changes(fork.id)).toEqual([['M', 'a', 1, 1]]);
});

test('past the cap the first files are listed and the total says how many there are', async () => {
  repository();
  const s = setup();
  const id = await s.open();
  await s.say(id);
  for (let i = 0; i <= MAX_CHANGES; i++) writeFileSync(join(work, `f${i}`), '');
  const listed = await s.sessions.sessionChanges({ sessionId: id });
  expect([listed.files.length, listed.total, listed.truncated]).toEqual([MAX_CHANGES, MAX_CHANGES + 1, true]);
});
