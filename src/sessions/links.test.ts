import { existsSync, mkdirSync, mkdtempSync, realpathSync, rmSync, symlinkSync, writeFileSync } from 'node:fs';
import { homedir, tmpdir } from 'node:os';
import { join } from 'node:path';
import { afterEach, beforeEach, expect, test } from 'vitest';
import { MAX_LINK_NAMES, sessionLinks } from './links.ts';

let dir: string;
let folder: string;
beforeEach(() => {
  dir = realpathSync(mkdtempSync(join(tmpdir(), 'links-')));
  folder = join(dir, 'work');
  mkdirSync(folder);
});
afterEach(() => rmSync(dir, { recursive: true, force: true }));

const file = (path: string, content = 'x') => {
  mkdirSync(join(folder, path, '..'), { recursive: true });
  writeFileSync(join(folder, path), content);
};
const ask = async (...names: string[]) => (await sessionLinks(folder, names)).links;

test('a name in the folder is a link with its relative path, what it is and its line; a name with nothing behind it is not one', async () => {
  file('src/a.ts');
  mkdirSync(join(folder, 'docs'));
  expect(await ask('src/a.ts', 'src/a.ts:42', 'src/a.ts:42:7', 'src/a.ts:3-9', 'docs/', 'docs', 'src/missing.ts', 'src/a.ts:0', 'src/a.ts:x', '')).toEqual([
    { name: 'src/a.ts', kind: 'file', inside: true, path: 'src/a.ts' },
    { name: 'src/a.ts:42', kind: 'file', inside: true, path: 'src/a.ts', line: 42 },
    { name: 'src/a.ts:42:7', kind: 'file', inside: true, path: 'src/a.ts', line: 42 },
    { name: 'src/a.ts:3-9', kind: 'file', inside: true, path: 'src/a.ts', line: 3 },
    { name: 'docs/', kind: 'folder', inside: true, path: 'docs' },
    { name: 'docs', kind: 'folder', inside: true, path: 'docs' },
    { name: 'src/a.ts:0', kind: 'file', inside: true, path: 'src/a.ts' },
  ]);
});

test('an absolute name and one under the home are looked at where they are, and said inside only when the folder holds them', async () => {
  file('src/a.ts');
  writeFileSync(join(dir, 'outside.txt'), 'x');
  const home = realpathSync(homedir());
  expect(await ask(join(folder, 'src/a.ts'), join(dir, 'outside.txt'), `${dir}/outside.txt:5`, '~', '~/definitely-not-a-file-of-carrier', folder, `${folder}/src/../src/a.ts`)).toEqual([
    { name: join(folder, 'src/a.ts'), kind: 'file', inside: true, path: 'src/a.ts' },
    { name: join(dir, 'outside.txt'), kind: 'file', inside: false, path: join(dir, 'outside.txt') },
    { name: `${dir}/outside.txt:5`, kind: 'file', inside: false, path: join(dir, 'outside.txt'), line: 5 },
    { name: '~', kind: 'folder', inside: false, path: home },
    { name: folder, kind: 'folder', inside: true, path: '' },
    { name: `${folder}/src/../src/a.ts`, kind: 'file', inside: true, path: 'src/a.ts' },
  ]);
});

test('climbing out of the folder, a symlink that leads out and anything in .git are outside, and a link inside that stays inside is inside', async () => {
  file('src/a.ts');
  writeFileSync(join(dir, 'outside.txt'), 'x');
  mkdirSync(join(folder, '.git'));
  writeFileSync(join(folder, '.git', 'config'), 'x');
  symlinkSync(join(dir, 'outside.txt'), join(folder, 'leaves'));
  symlinkSync('src', join(folder, 'near'));
  const folds = existsSync(join(folder, '.GIT')); // the Mac's disk folds case, so `.GIT` is `.git`; Linux's does not, and `.GIT` is then nothing
  expect(await ask('../outside.txt', 'leaves', '.git/config', '.GIT', 'near/a.ts')).toEqual([
    { name: '../outside.txt', kind: 'file', inside: false, path: join(dir, 'outside.txt') },
    { name: 'leaves', kind: 'file', inside: false, path: join(folder, 'leaves') },
    { name: '.git/config', kind: 'file', inside: false, path: join(folder, '.git/config') },
    ...(folds ? [{ name: '.GIT', kind: 'folder' as const, inside: false, path: join(folder, '.GIT') }] : []),
    { name: 'near/a.ts', kind: 'file', inside: true, path: 'src/a.ts' },
  ]);
});

test('it says only whether, what and where: a name asked twice is answered once, and a file with a name like a folder is no folder', async () => {
  file('a.ts', 'secret contents');
  const links = await ask('a.ts', 'a.ts', 'a.ts/');
  expect(links).toEqual([{ name: 'a.ts', kind: 'file', inside: true, path: 'a.ts' }]);
  expect(Object.keys(links[0]!).sort()).toEqual(['inside', 'kind', 'name', 'path']);
});

test('a folder that is gone is refused as the explorer refuses it, and a request holds at most 200 names', async () => {
  rmSync(folder, { recursive: true });
  await expect(sessionLinks(folder, ['a'])).rejects.toMatchObject({ code: 'folder.missing' });
  expect(MAX_LINK_NAMES).toBe(200);
});
