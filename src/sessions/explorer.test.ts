import { execFileSync } from 'node:child_process';
import { chmodSync, mkdirSync, mkdtempSync, readFileSync, realpathSync, rmSync, symlinkSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { isAbsolute, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { afterEach, beforeEach, expect, test } from 'vitest';
import { GENERATED_FOLDERS, MAX_ENTRIES, MAX_IMAGE_BYTES, MAX_TEXT_BYTES, sessionFile, sessionFolder, sessionRoot } from './explorer.ts';
import { realGit } from './git.ts';
import { sessionLinks } from './links.ts';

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

const read = (path: string, secret?: boolean) => sessionFile(folder, path, secret);

test('a text file is read whole with a digest of its content, a script too, and past the cap it is cut between characters', async () => {
  file('a.ts', 'const a = 1\n');
  file('run.sh', '#!/bin/sh\n');
  chmodSync(join(folder, 'run.sh'), 0o755);
  const first = await read('a.ts');
  expect(first).toEqual({ state: 'text', text: 'const a = 1\n', cut: false, rev: expect.stringMatching(/^[0-9a-f]{64}$/) });
  file('a.ts', 'const a = 2\n');
  expect((await read('a.ts') as { rev: string }).rev).not.toBe((first as { rev: string }).rev);
  expect(await read('run.sh')).toMatchObject({ state: 'text', text: '#!/bin/sh\n' });
  file('exact', 'x'.repeat(MAX_TEXT_BYTES));
  expect(await read('exact')).toMatchObject({ state: 'text', cut: false });
  // the cap falls in the middle of the two bytes of the last character
  file('big', `${'x'.repeat(MAX_TEXT_BYTES - 1)}é and more`);
  const big = await read('big') as { text: string; cut: boolean };
  expect(big.cut).toBe(true);
  expect(big.text).toBe('x'.repeat(MAX_TEXT_BYTES - 1));
});

test('what is not drawn says why: binary, an image that is too large, app or installer, empty, missing, and a link that leads out', async () => {
  file('blob', 'a\0b');
  file('huge.jpg', 'x'.repeat(MAX_IMAGE_BYTES + 1));
  file('setup.pkg');
  file('Tool.app/Contents/Info.plist');
  file('empty', '');
  writeFileSync(join(dir, 'outside'), 'private');
  symlinkSync('../outside', join(folder, 'away'));
  symlinkSync('nowhere', join(folder, 'broken'));
  execFileSync('mkfifo', [join(folder, 'pipe')]);
  expect(await read('blob')).toEqual({ state: 'binary', size: 3 });
  expect(await read('huge.jpg')).toEqual({ state: 'tooLarge', size: MAX_IMAGE_BYTES + 1 });
  expect(await read('setup.pkg')).toEqual({ state: 'app', size: 1 });
  expect(await read('Tool.app')).toEqual({ state: 'app' });
  expect(await read('empty')).toEqual({ state: 'empty', size: 0 });
  expect(await read('away')).toEqual({ state: 'outside' });
  for (const path of ['gone', 'gone/deeper', 'blob/deeper', 'broken', 'pipe', 'Tool.app/Contents', '']) expect(await read(path), path).toEqual({ state: 'missing' });
  file('locked');
  chmodSync(join(folder, 'locked'), 0);
  expect(await code(read('locked'))).toBe('files.unreadable');
  rmSync(folder, { recursive: true, force: true });
  expect(await read('a')).toEqual({ state: 'missing' });
});

test('an image up to 5 MiB is sent as its bytes with its type and a digest, a bigger one is too large, and an empty one is empty', async () => {
  const bytes = Buffer.from([0x89, 0x50, 0x4e, 0x47, 0, 1, 2, 3]);
  writeFileSync(join(folder, 'logo.PNG'), bytes);
  const first = await read('logo.PNG');
  expect(first).toEqual({ state: 'image', mime: 'image/png', data: bytes.toString('base64'), rev: expect.stringMatching(/^[0-9a-f]{64}$/), size: 8 });
  writeFileSync(join(folder, 'logo.PNG'), Buffer.from([0x89, 0x50, 0x4e, 0x47, 0, 1, 2, 4]));
  expect((await read('logo.PNG') as { rev: string }).rev).not.toBe((first as { rev: string }).rev);
  for (const [name, mime] of [['a.jpg', 'image/jpeg'], ['a.JPEG', 'image/jpeg'], ['a.gif', 'image/gif'], ['a.webp', 'image/webp'], ['a.heic', 'image/heic'], ['a.tiff', 'image/tiff'], ['a.bmp', 'image/bmp'], ['a.ico', 'image/x-icon'], ['a.avif', 'image/avif']]) {
    file(name!, 'bytes');
    expect(await read(name!), name).toMatchObject({ state: 'image', mime });
  }
  // exactly the cap is drawn, a byte over is not sent
  file('exact.png', 'x'.repeat(MAX_IMAGE_BYTES));
  expect(await read('exact.png')).toMatchObject({ state: 'image', size: MAX_IMAGE_BYTES });
  // in base64 and in a reply, still under the 8 MiB of a message
  expect(JSON.stringify({ id: 1, ok: true, data: await read('exact.png') }).length).toBeLessThan(8 * 1024 * 1024);
  file('over.png', 'x'.repeat(MAX_IMAGE_BYTES + 1));
  expect(await read('over.png')).toEqual({ state: 'tooLarge', size: MAX_IMAGE_BYTES + 1 });
  file('none.png', '');
  expect(await read('none.png')).toEqual({ state: 'empty', size: 0 });
  // the name it leads to says it is an image, and a secret's name still withholds it
  symlinkSync('logo.PNG', join(folder, 'link'));
  expect(await read('link')).toMatchObject({ state: 'image', mime: 'image/png' });
  file('.env.png', 'KEY=1');
  expect(await read('.env.png')).toEqual({ state: 'secret', size: 5 });
  expect(await read('.env.png', true)).toMatchObject({ state: 'image' });
});

test('an image that leaves the folder, or is not there, is not read', async () => {
  writeFileSync(join(dir, 'outside.png'), 'private');
  symlinkSync('../outside.png', join(folder, 'away.png'));
  expect(await read('away.png')).toEqual({ state: 'outside' });
  expect(await read('gone.png')).toEqual({ state: 'missing' });
});

test('a file read refuses what a folder read refuses', async () => {
  git('init', '-q');
  symlinkSync('.git/HEAD', join(folder, 'head'));
  expect(await code(read(join(folder, 'head')))).toBe('files.absolute');
  expect(await code(read('../outside'))).toBe('files.climbs');
  for (const path of ['.git/config', '.GIT/config', 'head']) expect(await code(read(path)), path).toBe('files.git');
});

test('a probable secret sends nothing until it is asked for, by the name asked or the name it resolves to', async () => {
  // a line break in the name does not get a file out of the rule
  for (const name of ['.env', '.ENV.local', 'server.pem', 'a.key', 'b.p12', 'id_rsa', 'id_ed25519', 'sub/.env.production', 'a\nb.pem', '.env.a\nb']) {
    file(name, 'TOKEN=1');
    expect(await read(name), name).toEqual({ state: 'secret', size: 7 });
    expect(await read(name, true), name).toMatchObject({ state: 'text', text: 'TOKEN=1' });
  }
  // the name asked is a secret's and what it leads to is not, and the other way round
  file('plain', 'TOKEN=2');
  symlinkSync('plain', join(folder, 'x.pem'));
  symlinkSync('.env', join(folder, 'innocent'));
  expect(await read('x.pem')).toMatchObject({ state: 'secret' });
  expect(await read('innocent')).toMatchObject({ state: 'secret' });
  expect(await read('./.env/.')).toMatchObject({ state: 'secret' });
  for (const name of ['id_rsa.pub', 'env', 'keys.ts']) {
    file(name);
    expect(await read(name), name).toMatchObject({ state: 'text' });
  }
});

test('no filter, textconv or fsmonitor of the repository runs on a file read, and what is on disk is what is read', async () => {
  git('init', '-q');
  const ran = join(dir, 'ran');
  const hook = join(dir, 'hook.sh');
  writeFileSync(hook, `#!/bin/sh\ntouch '${ran}'\ncat\n`);
  chmodSync(hook, 0o755);
  file('.gitattributes', '*.txt filter=spy diff=spy\n');
  file('a.txt', 'as it is');
  git('add', '.');
  for (const [key, value] of [['core.fsmonitor', hook], ['filter.spy.clean', hook], ['filter.spy.smudge', hook], ['diff.spy.textconv', hook]]) git('config', key!, value!);
  rmSync(ran, { force: true }); // `git add` ran the filter
  expect(await read('a.txt')).toMatchObject({ text: 'as it is' });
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
  file('empty', '');
  file('.env');
  file('logo.png', 'bytes');
  const replies = await Promise.all(['src/a', 'empty', '.env', 'gone', 'logo.png'].map((path) => sessionFile(folder, path)));
  const fields = new Map<string, string[]>(replies.map((reply) => [reply.state, Object.keys(reply).sort()]));
  for (const [path, reply] of Object.entries<any>(golden.files)) {
    if (reply.state === undefined) continue;
    // a state that is not `text`, `missing` or `outside` says its size, as `secret` and `empty` do
    expect(Object.keys(reply.shown ?? {}).sort(), path).toEqual(reply.shown === undefined ? [] : fields.get('text'));
    const { shown: _, ...content } = reply;
    expect(Object.keys(content).sort(), path).toEqual(fields.get(reply.state) ?? (reply.state === 'outside' ? fields.get('missing') : fields.get('empty')));
  }
  // a link says its name, what it is and whether and where it is; only one with a line says it
  writeFileSync(join(dir, 'outside.txt'), 'x');
  const { links } = await sessionLinks(folder, ['src/a:3', 'src', join(dir, 'outside.txt')]);
  const said = new Set(links.flatMap((link) => Object.keys(link)));
  expect([...said].sort()).toEqual(['inside', 'kind', 'line', 'name', 'path']);
  for (const [name, link] of Object.entries<any>(golden.links)) {
    expect(link.name, name).toBe(name);
    expect(Object.keys(link).filter((key) => said.has(key) === false), name).toEqual([]);
    expect(['file', 'folder'], name).toContain(link.kind);
    expect(link.inside === false ? isAbsolute(link.path) : isAbsolute(link.path) === false, name).toBe(true);
  }
});
