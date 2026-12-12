import { execFileSync } from 'node:child_process';
import { chmodSync, mkdirSync, mkdtempSync, readFileSync, realpathSync, rmSync, symlinkSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { afterEach, beforeEach, expect, test } from 'vitest';
import { GENERATED_FOLDERS, MAX_ENTRIES, sessionFolder, sessionRoot } from './explorer.ts';
import { realGit } from './git.ts';

let dir: string;
let folder: string;
beforeEach(() => {
  dir = realpathSync(mkdtempSync(join(tmpdir(), 'ex-')));
  folder = join(dir, 'work');
  mkdirSync(folder);
});
afterEach(() => rmSync(dir, { recursive: true, force: true }));

const git = (...args: string[]) => execFileSync('git', ['-c', 'user.name=t', '-c', 'user.email=t@t', '-c', 'commit.gpgsign=false', ...args], { cwd: folder, encoding: 'utf8' }).trim();
const file = (path: string, content = 'x') => {
  mkdirSync(join(folder, path, '..'), { recursive: true });
  writeFileSync(join(folder, path), content);
};
const names = async (path = '', generated?: boolean) => (await sessionFolder(realGit, folder, path, generated)).entries.map((entry) => entry.name);
const code = (read: Promise<unknown>) => read.then(() => 'read', (error: { code: string }) => error.code);

test('the root says its name and its branch when it is a repository, with no commit too, and none on a detached head or with no git', async () => {
  expect(await sessionRoot(realGit, folder)).toEqual({ name: 'work', path: folder, branch: null, git: false, tracked: false });
  git('init', '-q', '-b', 'trunk');
  expect(await sessionRoot(realGit, folder)).toMatchObject({ branch: 'trunk', git: true, tracked: false });
  file('a');
  git('add', 'a');
  git('commit', '-qm', 'a');
  git('checkout', '-q', '--detach');
  expect(await sessionRoot(realGit, folder)).toMatchObject({ branch: null, git: true });
  rmSync(folder, { recursive: true });
  expect(await code(sessionRoot(realGit, folder))).toBe('folder.missing');
  expect(await code(sessionFolder(realGit, folder, ''))).toBe('folder.missing');
});

test('a folder lists folders first and then by name, with each kind, size, time and whether it runs', async () => {
  file('b.txt', 'four');
  file('A.sh');
  chmodSync(join(folder, 'A.sh'), 0o755);
  mkdirSync(join(folder, 'zeta'));
  file('.env.local');
  symlinkSync('zeta', join(folder, 'to-folder'));
  symlinkSync('b.txt', join(folder, 'to-file'));
  symlinkSync('nowhere', join(folder, 'broken'));
  const { entries, truncated, hidden } = await sessionFolder(realGit, folder, '');
  expect({ truncated, hidden }).toEqual({ truncated: false, hidden: 0 });
  expect(entries.map((e) => [e.name, e.kind, e.folder, e.executable])).toEqual([
    ['to-folder', 'link', true, false],
    ['zeta', 'folder', undefined, false],
    ['.env.local', 'file', undefined, false],
    ['A.sh', 'file', undefined, true],
    ['b.txt', 'file', undefined, false],
    ['broken', 'link', undefined, false],
    ['to-file', 'link', undefined, false],
  ]);
  expect(entries[4]).toMatchObject({ size: 4, ignored: false, modifiedAt: expect.any(Number) });
  expect(await names('to-folder')).toEqual([]);
  expect(await code(sessionFolder(realGit, folder, 'b.txt'))).toBe('folder.notDirectory');
  expect(await code(sessionFolder(realGit, folder, 'gone'))).toBe('folder.missing');
});

test('.git is never listed, and a generated folder is left out when git ignores it: an ignored file is shown, and so is a generated folder git keeps', async () => {
  git('init', '-q');
  file('.gitignore', 'node_modules/\ndist/\nsecret/\n.env.local\n');
  for (const path of ['node_modules/a/x', 'dist/y', 'build/kept', 'secret/z', '.env.local', 'src/dist/y', 'src/node_modules/a']) file(path);
  expect(GENERATED_FOLDERS.has('build')).toBe(true);
  const root = await sessionFolder(realGit, folder, '');
  expect(root.entries.map((e) => [e.name, e.ignored])).toEqual([['build', false], ['secret', true], ['src', false], ['.env.local', true], ['.gitignore', false]]);
  expect(root.hidden).toBe(2);
  expect(await sessionFolder(realGit, folder, 'src')).toEqual({ entries: [], truncated: false, hidden: 2 });
  expect(await names('', true)).toEqual(['build', 'dist', 'node_modules', 'secret', 'src', '.env.local', '.gitignore']);
  // a tracked file is not ignored, whatever the patterns say
  git('add', '-f', '.env.local');
  expect((await sessionFolder(realGit, folder, '')).entries.find((e) => e.name === '.env.local')?.ignored).toBe(false);
});

test('with no git, the list of generated names alone decides', async () => {
  for (const path of ['node_modules/a', 'dist/y', 'src/z', 'out']) file(path);
  expect(await names()).toEqual(['src', 'out']);
  expect(await names('', true)).toEqual(['dist', 'node_modules', 'src', 'out']);
});

test('an absolute path, `..`, `.git` in any case, and a symlink out of the folder or into .git are refused', async () => {
  git('init', '-q');
  mkdirSync(join(dir, 'outside'));
  mkdirSync(join(folder, 'sub'));
  symlinkSync(join(dir, 'outside'), join(folder, 'away'));
  symlinkSync('..', join(folder, 'up'));
  symlinkSync('.git', join(folder, 'inner'));
  symlinkSync('../.git/refs', join(folder, 'sub', 'refs'));
  const refused = async (path: string) => code(sessionFolder(realGit, folder, path));
  expect(await refused(folder)).toBe('files.absolute');
  expect(await refused('/etc')).toBe('files.absolute');
  for (const path of ['..', 'sub/..', 'sub/../..', '../outside']) expect(await refused(path), path).toBe('files.climbs');
  for (const path of ['.git', '.GIT', 'sub/.Git/x', './.git/refs']) expect(await refused(path), path).toBe('files.git');
  for (const path of ['away', 'up', 'up/outside']) expect(await refused(path), path).toBe('files.outside');
  expect(await refused('inner')).toBe('files.git');
  expect(await refused('sub/refs')).toBe('files.git');
  // none of them is offered to be expanded either
  expect((await sessionFolder(realGit, folder, '')).entries.filter((e) => e.folder === true)).toEqual([]);
});

test('a folder past the cap answers its first entries and says it was cut', async () => {
  for (let i = 0; i <= MAX_ENTRIES; i++) writeFileSync(join(folder, `f${i}`), '');
  const read = await sessionFolder(realGit, folder, '');
  expect(read.entries).toHaveLength(MAX_ENTRIES);
  expect(read.truncated).toBe(true);
});

test('no hook of the repository runs on a read', async () => {
  git('init', '-q');
  const ran = join(dir, 'ran');
  const hook = join(dir, 'fsmonitor.sh');
  writeFileSync(hook, `#!/bin/sh\ntouch '${ran}'\n`);
  chmodSync(hook, 0o755);
  file('a');
  git('add', 'a');
  git('config', 'core.fsmonitor', hook);
  await sessionRoot(realGit, folder);
  await sessionFolder(realGit, folder, '');
  expect(() => readFileSync(ran)).toThrow();
});

// the app's fixture server answers from this file, so its shapes are those of real replies
test('the golden replies of the app have the fields of real ones', async () => {
  const golden = JSON.parse(readFileSync(fileURLToPath(new URL('../../macos/Tests/Fixtures/chat-explorer.json', import.meta.url)), 'utf8'));
  file('src/a');
  symlinkSync('src', join(folder, 'link'));
  const read = await sessionFolder(realGit, folder, '');
  expect(Object.keys(golden.root).sort()).toEqual(Object.keys(await sessionRoot(realGit, folder)).sort());
  const keys = new Set(read.entries.flatMap((entry) => Object.keys(entry)));
  for (const listing of Object.values<any>(golden.folders)) {
    if (listing.entries === undefined) continue;
    expect(Object.keys(listing).sort()).toEqual(Object.keys(read).sort());
    for (const entry of listing.entries) expect(Object.keys(entry).filter((key) => keys.has(key) === false)).toEqual([]);
  }
});
