import { execFileSync } from 'node:child_process';
import { chmodSync, existsSync, mkdirSync, mkdtempSync, readFileSync, realpathSync, rmSync, symlinkSync, truncateSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { afterEach, beforeEach, expect, test, vi } from 'vitest';
import { MAX_DIFF_ROWS, MAX_LINE } from '../control/files.ts';
import { FakeClock } from '../orchestration/fake.ts';
import { MAX_DIFF_BYTES } from './diff.ts';
import { openSessionsDatabase } from './db.ts';
import { FakeChatRunner, FakeShell, fakeProjects } from './fake.ts';
import { realGit } from './git.ts';
import { createSessions } from './sessions.ts';

// How one file differs from the folder before the first message (docs/specs/file-explorer.md, ADR 0092), over real repositories with a fake agent.

let dir: string;
let work: string;
beforeEach(() => {
  dir = realpathSync(mkdtempSync(join(tmpdir(), 'df-')));
  work = join(dir, 'work');
  mkdirSync(work);
  vi.stubEnv('CARRIER_HOME', join(dir, 'home'));
});
afterEach(() => {
  rmSync(dir, { recursive: true, force: true, maxRetries: 5, retryDelay: 100 });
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

/** A session of the folder whose first message is sent, so its starting state is what the folder holds now. */
async function begun(folder = work) {
  const claude = new FakeChatRunner();
  claude.setup = (conversation) => void (conversation.nativeId = 'native');
  const clock = new FakeClock();
  const sessions = createSessions({ db: openSessionsDatabase(join(dir, 'sessions.db')), agents: [{ name: 'claude', account: 'claude' }], clock, runners: { claude }, env: {}, git: realGit, shell: new FakeShell(), projects: fakeProjects(realGit, clock), binaryFound: () => true, ages: () => ({ archiveAfterDays: 15, deleteAfterDays: 30 }), onLiveChange: () => {} });
  const sessionId = (await sessions.open({ agent: 'claude', folder })).session.id;
  await sessions.send({ sessionId, text: 'go' });
  claude.conversations.at(-1)!.emit({ kind: 'turn_end', outcome: 'ok' });
  return { sessions, sessionId, diff: (path: string, secret?: boolean) => sessions.sessionDiff({ sessionId, path, secret }) as Promise<{ rows: { sign: string; text: string }[]; truncated: boolean; note: string | null }> };
}
const text = (rows: { sign: string; text: string }[]) => rows.map((row) => (row.sign === '@' ? row.text : `${row.sign}${row.text}`));

test('a modified file shows its hunks, a deleted one its removed lines and a new one its added lines, whoever wrote them', async () => {
  repository('edited', 'committed', 'gone', 'kept', 'sub/deep');
  file('edited', 'a\nb\nc\nd\ne\nf\ng\nh\ni\nj\nk\nl\n');
  run(['commit', '-qam', 'before the session']);
  const s = await begun();

  file('edited', 'a\nb\nc\nd\ne\nF\ng\nh\ni\nj\nk\nl\n');
  file('committed', 'one\ntwo\n');
  run(['commit', '-qam', 'by the agent']);
  rmSync(join(work, 'gone'));
  file('new', 'x\ny\n');
  file('added', 'z\n');
  run(['add', 'added']);
  file('sub/deep', 'changed\n');

  expect(await s.diff('edited')).toEqual({
    rows: [
      { sign: '@', text: '@@ -3,7 +3,7 @@' },
      ...['c', 'd', 'e'].map((line) => ({ sign: ' ', text: line })),
      { sign: '-', text: 'f' },
      { sign: '+', text: 'F' },
      ...['g', 'h', 'i'].map((line) => ({ sign: ' ', text: line })),
    ],
    truncated: false,
    note: null,
  });
  expect(text((await s.diff('committed')).rows)).toEqual(['@@ -1 +1,2 @@', ' one', '+two']);
  expect(text((await s.diff('gone')).rows)).toEqual(['@@ -1 +0,0 @@', '-one']);
  expect(text((await s.diff('new')).rows)).toEqual(['@@ -0,0 +1,2 @@', '+x', '+y']);
  expect(text((await s.diff('added')).rows)).toEqual(['@@ -0,0 +1 @@', '+z']);
  expect(text((await s.diff('sub/deep')).rows)).toEqual(['@@ -1 +1 @@', '-one', '+changed']);
});

test('a file with nothing to draw says why: no changes, a folder, a file that was never there, an ignored one, one too big to keep, a binary and one too big to draw', async () => {
  repository('kept', 'binary');
  file('.gitignore', 'ignored*\n');
  file('big');
  truncateSync(join(work, 'big'), 10 * 1024 * 1024 + 1);
  file('sub/one');
  writeFileSync(join(work, 'binary'), Buffer.from([1, 2, 0, 3]));
  run(['commit', '-qam', 'binary']);
  const s = await begun();

  expect(await s.diff('kept')).toEqual({ rows: [], truncated: false, note: 'no-changes' });
  expect(await s.diff('sub')).toMatchObject({ note: 'no-changes' });
  expect(await s.diff('')).toMatchObject({ note: 'no-changes' });
  expect(await s.diff('never/there')).toMatchObject({ note: 'no-changes' });
  file('ignored-after');
  expect(await s.diff('ignored-after')).toMatchObject({ note: 'no-changes' });
  file('big', 'small now\n'); // too big to keep at the start: not a change
  expect(await s.diff('big')).toMatchObject({ note: 'no-changes' });

  writeFileSync(join(work, 'binary'), Buffer.from([9, 8, 0, 7]));
  expect(await s.diff('binary')).toEqual({ rows: [], truncated: false, note: 'binary' });
  writeFileSync(join(work, 'new-binary'), Buffer.from([1, 0]));
  expect(await s.diff('new-binary')).toMatchObject({ note: 'binary' });
  writeFileSync(join(work, 'new-big'), 'x\n'.repeat(600 * 1024));
  expect(await s.diff('new-big')).toMatchObject({ rows: [], note: 'too-big' });
  writeFileSync(join(work, 'kept'), 'line\n'.repeat(MAX_DIFF_ROWS * 25));
  expect(await s.diff('kept')).toMatchObject({ rows: [], note: 'too-big' });
});

test('a diff is cut at its rows, at a line and at its bytes, and says so', async () => {
  repository('many', 'wide', 'weird');
  const s = await begun();
  writeFileSync(join(work, 'many'), Array.from({ length: MAX_DIFF_ROWS + 200 }, (_, i) => `line ${i}`).join('\n') + '\n');
  const many = await s.diff('many');
  expect(many).toMatchObject({ truncated: true, note: null });
  expect(many.rows).toHaveLength(MAX_DIFF_ROWS);

  writeFileSync(join(work, 'wide'), `${'w'.repeat(MAX_LINE + 50)}\n`);
  const wide = await s.diff('wide');
  expect(wide.truncated).toBe(true);
  expect(wide.rows[2]!.text).toHaveLength(MAX_LINE);

  // a control character weighs six bytes as JSON: the reply stays far under the 8 MiB a message holds
  writeFileSync(join(work, 'weird'), `${'\u0001'.repeat(MAX_LINE)}\n`.repeat(MAX_DIFF_ROWS - 1));
  const weird = await s.diff('weird');
  expect(weird.truncated).toBe(true);
  expect(weird.rows.length).toBeLessThan(MAX_DIFF_ROWS);
  expect(Buffer.byteLength(JSON.stringify(weird))).toBeLessThan(MAX_DIFF_BYTES + 1024);
});

test('the diff of a probable secret is withheld until it is asked for, by the name asked and the name it resolves to, and git does not run for it', async () => {
  repository('.env', 'plain');
  file('.env', 'KEY=before\n');
  run(['commit', '-qam', 'env']);
  const s = await begun();
  file('.env', 'KEY=after\n');
  file('server.pem', 'pem\n');
  symlinkSync('.env', join(work, 'innocent'));
  rmSync(join(work, 'plain'));
  const secretLine = (rows: { text: string }[]) => rows.some((row) => row.text.includes('KEY=after'));

  for (const path of ['.env', 'server.pem', 'innocent']) {
    expect(await s.diff(path), path).toEqual({ rows: [], truncated: false, note: 'secret' });
  }
  const shown = await s.diff('.env', true);
  expect(shown.note).toBeNull();
  expect(secretLine(shown.rows)).toBe(true);
  expect(text((await s.diff('server.pem', true)).rows)).toEqual(['@@ -0,0 +1 @@', '+pem']);
  expect((await s.diff('plain')).note).toBeNull(); // not a secret

  // a deleted one too: its name is all there is to go by
  rmSync(join(work, '.env'));
  expect(await s.diff('.env')).toMatchObject({ note: 'secret' });
  expect(text((await s.diff('.env', true)).rows)).toEqual(['@@ -1 +0,0 @@', '-KEY=before']);
});

test('a path is refused as a read refuses it, a deleted file too, and a folder with no git has no diff', async () => {
  repository('a');
  mkdirSync(join(dir, 'outside'));
  writeFileSync(join(dir, 'outside', 'file'), 'x\n');
  symlinkSync(join(dir, 'outside'), join(work, 'door'));
  symlinkSync(join(work, '.git'), join(work, 'inner'));
  const s = await begun();
  const refused = (path: string, code: string) => expect(s.diff(path), path).rejects.toMatchObject({ code });
  await refused('/etc/passwd', 'files.absolute');
  await refused('../outside/file', 'files.climbs');
  await refused('a/../../x', 'files.climbs');
  await refused('.git/config', 'files.git');
  await refused('.GIT/config', 'files.git');
  await refused('inner/config', 'files.git');
  await refused('door/file', 'files.outside');
  await refused('door/gone', 'files.outside'); // not there, but through a link that leaves
  await refused('door', 'files.outside');

  mkdirSync(join(dir, 'bare'));
  const bare = await begun(join(dir, 'bare'));
  await expect(bare.diff('a')).rejects.toMatchObject({ code: 'files.notTracked' });
  await expect(bare.diff('.env')).resolves.toMatchObject({ note: 'secret' }); // withheld before anything is asked of git
});

test('no filter, hook, textconv or external diff of the repository runs on a diff', async () => {
  repository('plain', 'a.up');
  file('.gitattributes', '*.up filter=up diff=up\nplain diff=up\n');
  run(['add', '-A']);
  run(['commit', '-qm', 'attributes']);
  const ran = join(dir, 'ran');
  const script = join(dir, 'script.sh');
  writeFileSync(script, `#!/bin/sh\ntouch '${ran}'\ncat "$1" 2>/dev/null || tr a-z A-Z\n`);
  chmodSync(script, 0o755);
  for (const [key, value] of [['filter.up.clean', script], ['filter.up.smudge', script], ['filter.up.required', 'true'], ['diff.up.textconv', script], ['diff.up.command', script], ['diff.external', script], ['core.fsmonitor', script]] as const) run(['config', key, value]);
  mkdirSync(join(dir, 'hooks'));
  for (const hook of ['post-index-change', 'reference-transaction']) writeFileSync(join(dir, 'hooks', hook), `#!/bin/sh\ntouch '${ran}'\n`, { mode: 0o755 });
  run(['config', 'core.hooksPath', join(dir, 'hooks')]);
  rmSync(ran, { force: true });
  const s = await begun();

  file('plain', 'two\n');
  file('a.up', 'what the agent wrote\n');
  file('fresh.up', 'brand new\n');
  expect(text((await s.diff('plain')).rows)).toEqual(['@@ -1 +1 @@', '-one', '+two']);
  expect(text((await s.diff('a.up')).rows)).toEqual(['@@ -1 +1 @@', '-one', '+what the agent wrote']);
  expect(text((await s.diff('fresh.up')).rows)).toEqual(['@@ -0,0 +1 @@', '+brand new']);
  expect(existsSync(ran)).toBe(false);
});

test('a folder under a repository diffs what is under it, by its own paths', async () => {
  repository('app/a', 'outside');
  const s = await begun(join(work, 'app'));
  file('app/a', 'two\n');
  file('outside', 'two\n');
  expect(text((await s.diff('a')).rows)).toEqual(['@@ -1 +1 @@', '-one', '+two']);
  // above the session's folder is not under it
  await expect(s.diff('../outside')).rejects.toMatchObject({ code: 'files.climbs' });
});

test('the app\'s fixture host answers sessionDiff in the shape of a real reply', async () => {
  repository('a');
  const s = await begun();
  file('a', 'two\n');
  const real = await s.diff('a');
  const golden = JSON.parse(readFileSync(new URL('../../macos/Tests/Fixtures/chat-explorer.json', import.meta.url), 'utf8')).diffs as Record<string, Record<string, unknown>>;
  const notes = new Set(['binary', 'too-big', 'no-changes', 'secret']);
  for (const [path, reply] of Object.entries(golden)) {
    for (const answer of [reply, ...(reply.shown === undefined ? [] : [reply.shown as Record<string, unknown>])]) {
      if ('refusal' in answer || 'silent' in answer) continue; // a refusal and no answer at all
      expect(Object.keys(answer).filter((key) => key !== 'shown').sort(), path).toEqual(Object.keys(real).sort());
      for (const row of answer.rows as { sign: string; text: string }[]) {
        expect(Object.keys(row).sort(), path).toEqual(['sign', 'text']);
        expect(['+', '-', ' ', '@']).toContain(row.sign);
      }
      expect(answer.note === null || notes.has(answer.note as string), path).toBe(true);
    }
  }
});
