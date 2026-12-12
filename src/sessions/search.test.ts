import { execFileSync } from 'node:child_process';
import { mkdirSync, mkdtempSync, readFileSync, realpathSync, rmSync, symlinkSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { afterEach, beforeEach, expect, test } from 'vitest';
import { realGit } from './git.ts';
import { MAX_MATCHES, rankFiles, sessionSearch } from './search.ts';

let dir: string;
let folder: string;
beforeEach(() => {
  dir = realpathSync(mkdtempSync(join(tmpdir(), 'search-')));
  folder = join(dir, 'work');
  mkdirSync(folder);
});
afterEach(() => rmSync(dir, { recursive: true, force: true }));

const git = (...args: string[]) => execFileSync('git', ['-c', 'user.name=t', '-c', 'user.email=t@t', '-c', 'commit.gpgsign=false', ...args], { cwd: folder, encoding: 'utf8' }).trim();
const file = (path: string, content = 'x') => {
  mkdirSync(join(folder, path, '..'), { recursive: true });
  writeFileSync(join(folder, path), content);
};
const find = async (query: string) => (await sessionSearch(realGit, folder, query)).matches.map((match) => match.path);

test('the name equal to the word goes first, then a name that starts with it, then one that holds it, then a path that holds it, then its letters in order', () => {
  const paths = ['docs/notes/readme.txt', 'src/read/a.ts', 'src/spread.ts', 'src/readme.md', 'README', 'r/e/a/d.ts', 'src/readonly.ts'];
  expect(rankFiles(paths, 'readme').found).toEqual(['README', 'src/readme.md', 'docs/notes/readme.txt']);
  expect(rankFiles(paths, 'read').found).toEqual(['README', 'src/readme.md', 'docs/notes/readme.txt', 'src/readonly.ts', 'src/spread.ts', 'src/read/a.ts', 'r/e/a/d.ts']);
  // the letters in order only from three, and the name before the path
  expect(rankFiles(['src/server.ts', 'docs/ui.md', 'src/sessions/explorer.ts'], 'sxr').found).toEqual([]);
  expect(rankFiles(['src/server.ts', 'docs/ui.md', 'src/sessions/explorer.ts'], 'srv').found).toEqual(['src/server.ts']);
  expect(rankFiles(['src/server.ts'], 'sv').found).toEqual([]);
});

test('every word has to match, in any order, ignoring case and accents, and a box with no words finds nothing', () => {
  const paths = ['src/sessions/Explorer.ts', 'src/sessions/search.ts', 'docs/Sesión.md'];
  expect(rankFiles(paths, 'EXPLO sess').found).toEqual(['src/sessions/Explorer.ts']);
  expect(rankFiles(['docs/Sesión.md', 'src/a.ts'], 'SESION').found).toEqual(['docs/Sesión.md']);
  expect(rankFiles(['docs/Sesion.md', 'src/a.ts'], 'sesión').found).toEqual(['docs/Sesion.md']);
  expect(rankFiles(paths, 'sessions/ex').found).toEqual(['src/sessions/Explorer.ts']);
  expect(rankFiles(paths, '   ')).toEqual({ found: [], more: false });
  expect(rankFiles(paths, 'nothing')).toEqual({ found: [], more: false });
});

test('a tie goes to the shorter path and then to the first by name, and more than the limit says so', () => {
  expect(rankFiles(['b/x.ts', 'a/x.ts', 'x.ts', 'long/dir/x.ts'], 'x.ts').found).toEqual(['x.ts', 'a/x.ts', 'b/x.ts', 'long/dir/x.ts']);
  const many = Array.from({ length: 80 }, (_, i) => `f${i}.ts`);
  const { found, more } = rankFiles(many, 'f');
  expect(found).toHaveLength(MAX_MATCHES);
  expect(more).toBe(true);
  expect(rankFiles(many.slice(0, 50), 'f').more).toBe(false);
});

test('a file is found from anywhere in the folder without having expanded its folder, with its path relative and with /', async () => {
  file('README.md');
  file('src/sessions/deep/er/explorer.ts');
  file('docs/a.md');
  expect(await find('explorer')).toEqual(['src/sessions/deep/er/explorer.ts']);
  expect(await find('md')).toEqual(['docs/a.md', 'README.md']);
  expect(await find('src deep')).toEqual(['src/sessions/deep/er/explorer.ts']);
  expect(await sessionSearch(realGit, folder, 'zzz')).toEqual({ matches: [], truncated: false });
});

test('at most 50 come back, best first, and the answer says it was cut', async () => {
  for (let i = 0; i < 60; i++) file(`many/item-${String(i).padStart(2, '0')}.ts`);
  file('item.ts');
  const found = await sessionSearch(realGit, folder, 'item');
  expect(found.matches).toHaveLength(MAX_MATCHES);
  expect(found.matches[0]).toEqual({ path: 'item.ts' });
  expect(found.truncated).toBe(true);
});

test('.git is never searched, in any case and at any depth', async () => {
  git('init', '-q');
  file('a/.GIT/config.txt');
  file('a/b/.git/config.txt');
  file('real/config.txt');
  git('add', 'real');
  expect(await find('config')).toEqual(['real/config.txt']);
});

test('a generated folder git ignores is left out, one it does not ignore is searched, and with no git every generated name is left out', async () => {
  file('src/needle.ts');
  file('node_modules/pkg/needle.js');
  file('dist/needle.js');
  file('build/needle.js');
  file('.gitignore', 'node_modules\ndist\n');
  // no git: every generated name is left out
  expect(await find('needle')).toEqual(['src/needle.ts']);
  git('init', '-q');
  // `build` is on the list and not ignored: it is shown, as the tree shows it
  expect(await find('needle')).toEqual(['src/needle.ts', 'build/needle.js']);
});

test('a single ignored file is found, as the tree shows it, and a probable secret is found by its name and never by its content', async () => {
  git('init', '-q');
  file('.gitignore', '.env.local\n');
  file('.env.local', 'API_KEY=hunter2');
  file('id_rsa', 'hunter2');
  file('notes.txt', 'hunter2 and .env and id_rsa');
  expect(await find('env')).toEqual(['.env.local']);
  expect(await find('id_rsa')).toEqual(['id_rsa']);
  // content is never read
  expect(await find('hunter2')).toEqual([]);
  expect(JSON.stringify(await sessionSearch(realGit, folder, 'env'))).not.toContain('API_KEY');
});

test('a link to a file inside the folder is found, and a link out of the folder, into .git, to a folder or a broken one is not', async () => {
  git('init', '-q');
  file('real/target.txt');
  file('outside-target.txt');
  writeFileSync(join(dir, 'secret-out.txt'), 'x');
  symlinkSync('real/target.txt', join(folder, 'link-in'));
  symlinkSync(join(dir, 'secret-out.txt'), join(folder, 'link-out'));
  symlinkSync('.git/HEAD', join(folder, 'link-git'));
  symlinkSync('real', join(folder, 'link-folder'));
  symlinkSync('nowhere', join(folder, 'link-broken'));
  symlinkSync('.', join(folder, 'link-loop'));
  expect(await find('link')).toEqual(['link-in']);
  // a folder reached through a link is not walked, so a loop ends and nothing is found twice
  expect(await find('target')).toEqual(['real/target.txt', 'outside-target.txt']);
});

test('a folder that is not there is refused as the explorer refuses it', async () => {
  rmSync(folder, { recursive: true });
  await expect(sessionSearch(realGit, folder, 'a')).rejects.toMatchObject({ code: 'folder.missing' });
});

test('a walk that reaches the limit of files answers with what it found and says it stopped', async () => {
  for (const path of ['a/f1.ts', 'a/b/f2.ts', 'a/b/c/f3.ts', 'a/b/c/d/f4.ts']) file(path);
  expect(await sessionSearch(realGit, folder, 'f', 100)).toMatchObject({ truncated: false });
  const cut = await sessionSearch(realGit, folder, 'f', 2);
  expect(cut.truncated).toBe(true);
  expect(cut.matches.map((match) => match.path)).toEqual(['a/f1.ts', 'a/b/f2.ts']);
});

// the app's fixture server answers from this file, so its shapes are those of real replies
test('the golden replies of the app have the fields of real ones', async () => {
  const golden = JSON.parse(readFileSync(fileURLToPath(new URL('../../macos/Tests/Fixtures/chat-explorer.json', import.meta.url)), 'utf8')).search as Record<string, Record<string, unknown>>;
  file('src/a.ts');
  const real = await sessionSearch(realGit, folder, 'a');
  for (const [query, reply] of Object.entries(golden)) {
    if ('refusal' in reply || 'silent' in reply) continue;
    expect(Object.keys(reply).sort(), query).toEqual(Object.keys(real).sort());
    for (const match of reply.matches as Record<string, unknown>[]) expect(Object.keys(match), query).toEqual(Object.keys(real.matches[0]!));
    expect((reply.matches as unknown[]).length, query).toBeLessThanOrEqual(MAX_MATCHES);
  }
});
