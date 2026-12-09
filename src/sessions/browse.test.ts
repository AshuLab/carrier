import { mkdirSync, mkdtempSync, realpathSync, rmSync, symlinkSync, writeFileSync, chmodSync } from 'node:fs';
import { homedir, hostname, tmpdir } from 'node:os';
import { dirname, join } from 'node:path';
import { afterEach, beforeEach, expect, test, vi } from 'vitest';
import { FakeGit } from './fake.ts';
import { hostInfo, listDirectory, listProjects } from './browse.ts';
import { projectsRev } from './projects-rev.ts';
import { ChatRefused } from './runner.ts';

let root: string;
beforeEach(() => {
  root = realpathSync(mkdtempSync(join(tmpdir(), 'br-')));
  vi.stubEnv('CARRIER_HOME', root);
});
afterEach(() => {
  vi.unstubAllEnvs();
  rmSync(root, { recursive: true, force: true });
});

const refusedWith = async (call: Promise<unknown>) => {
  const error = await call.then(() => undefined, (e: unknown) => e);
  expect(error).toBeInstanceOf(ChatRefused);
  return (error as ChatRefused).code;
};

test('hostInfo answers the user home, the projects folder of sessions.json (~ expanded), the Carrier folder, the host name and the server id (null until the server ran)', () => {
  expect(hostInfo()).toEqual({ home: homedir(), projectsFolder: join(root, 'projects'), carrierFolder: root, hostname: hostname(), serverId: null });
  const id = '0a1b2c3d-0000-4000-8000-00000000abcd';
  writeFileSync(join(root, 'server.id'), `${id}\n`);
  expect(hostInfo().serverId).toBe(id);
  writeFileSync(join(root, 'server.id'), 'not an id');
  expect(hostInfo().serverId).toBeNull();
  rmSync(join(root, 'server.id'));
  writeFileSync(join(root, 'sessions.json'), JSON.stringify({ projectsFolder: '~/code' }));
  expect(hostInfo().projectsFolder).toBe(join(homedir(), 'code'));
});

test('listProjects keeps each entry as the file has it and adds status, isGit and the GitHub repo of origin', async () => {
  const git = new FakeGit();
  git.sshHosts = { 'github.com-work': 'github.com' };
  const make = (name: string, origin?: string) => {
    mkdirSync(join(root, name, '.git'), { recursive: true });
    if (origin !== undefined) git.repos.set(join(root, name), { head: 'main', branches: ['main'], origin });
    return join(root, name);
  };
  const https = make('https', 'https://github.com/acme/web.git');
  const scp = make('scp', 'git@github.com:acme/app.git');
  const aliased = make('aliased', 'git@github.com-work:acme/api.git');
  const gitlab = make('gitlab', 'git@gitlab.com:acme/app.git');
  const noOrigin = make('none');
  const plain = join(root, 'plain');
  mkdirSync(plain);
  const entries = [
    { path: https, origin: 'cloned', pinned: true, tags: ['a'] },
    { path: scp, origin: 'added', hidden: true },
    { path: aliased, origin: 'added' },
    { path: gitlab, origin: 'added', name: 'Lab' },
    { path: noOrigin, origin: 'created' },
    { path: plain, origin: 'added' },
    { path: join(root, 'gone'), origin: 'added' },
  ];
  writeFileSync(join(root, 'projects.json'), JSON.stringify({ projects: entries }));
  const { projects, rev } = await listProjects(git);
  // the revision is the one the change hub says (ADR 0081): the same bytes from the entries and what the host sees of each folder, and the origin is not in it
  expect(rev).toBe(projectsRev(root));
  expect(projects).toEqual([
    { ...entries[0], status: 'ok', isGit: true, repo: 'acme/web' },
    { ...entries[1], status: 'ok', isGit: true, repo: 'acme/app' },
    { ...entries[2], status: 'ok', isGit: true, repo: 'acme/api' },
    { ...entries[3], status: 'ok', isGit: true, repo: null },
    { ...entries[4], status: 'ok', isGit: true, repo: null },
    { ...entries[5], status: 'ok', isGit: false, repo: null },
    { ...entries[6], status: 'notFound', isGit: false, repo: null },
  ]);
});

test('the revision of the projects moves with the file and with a folder that appears or goes, and is the same for the same content', async () => {
  const folder = join(root, 'app');
  writeFileSync(join(root, 'projects.json'), JSON.stringify({ projects: [{ path: folder, origin: 'added' }] }));
  const gone = projectsRev(root);
  expect((await listProjects(new FakeGit())).rev).toBe(gone);
  mkdirSync(folder);
  const there = projectsRev(root);
  expect(there).not.toBe(gone);
  mkdirSync(join(folder, '.git'));
  const repo = projectsRev(root);
  expect(repo).not.toBe(there);
  writeFileSync(join(root, 'projects.json'), JSON.stringify({ projects: [{ origin: 'added', path: folder }] })); // the same entry, written in another key order
  expect(projectsRev(root)).toBe(repo);
  writeFileSync(join(root, 'projects.json'), JSON.stringify({ projects: [{ path: folder, origin: 'added', pinned: true }] }));
  expect(projectsRev(root)).not.toBe(repo);
  writeFileSync(join(root, 'projects.json'), '{ not json');
  expect(projectsRev(root)).toMatch(/^[0-9a-f]{16}$/); // a file that cannot be read has a revision, so mending it moves it
});

test('listProjects answers none for no file and refuses a file that does not match, with the key path', async () => {
  expect(await listProjects(new FakeGit())).toEqual({ rev: projectsRev(root), projects: [] });
  writeFileSync(join(root, 'projects.json'), JSON.stringify({ projects: [{ path: 'relative', origin: 'added' }] }));
  expect(await refusedWith(listProjects(new FakeGit()))).toBe('config.problem');
});

test('listDirectory lists only folders, sorted without regard to case, with symlinks to folders followed, git and hidden', async () => {
  for (const name of ['beta', 'Alpha', '.hidden', 'repo/.git', 'target']) mkdirSync(join(root, name), { recursive: true });
  writeFileSync(join(root, 'file.txt'), '');
  symlinkSync(join(root, 'target'), join(root, 'link'));
  symlinkSync(join(root, 'file.txt'), join(root, 'filelink'));
  symlinkSync(join(root, 'nowhere'), join(root, 'dangling'));
  const listed = await listDirectory({ path: root });
  expect(listed).toEqual({
    path: root,
    parent: dirname(root),
    entries: [
      { name: '.hidden', path: join(root, '.hidden'), git: false, hidden: true },
      { name: 'Alpha', path: join(root, 'Alpha'), git: false, hidden: false },
      { name: 'beta', path: join(root, 'beta'), git: false, hidden: false },
      { name: 'link', path: join(root, 'link'), git: false, hidden: false },
      { name: 'repo', path: join(root, 'repo'), git: true, hidden: false },
      { name: 'target', path: join(root, 'target'), git: false, hidden: false },
    ],
    truncated: false,
  });
});

test('listDirectory expands ~ with the host home, resolves .., and has no parent at the root', async () => {
  vi.stubEnv('HOME', root);
  mkdirSync(join(root, 'work', 'app'), { recursive: true });
  expect((await listDirectory({ path: '~/work' })).entries.map((entry) => entry.name)).toEqual(['app']);
  expect(await listDirectory({ path: `${root}/work/app/..` })).toMatchObject({ path: join(root, 'work'), parent: root });
  expect(await listDirectory({ path: '/' })).toMatchObject({ path: '/', parent: null });
});

test('listDirectory stops at 2000 folders and says so', async () => {
  for (let at = 0; at < 2001; at++) mkdirSync(join(root, `d${String(at).padStart(4, '0')}`));
  const listed = await listDirectory({ path: root });
  expect(listed.entries).toHaveLength(2000);
  expect(listed.entries[0]!.name).toBe('d0000');
  expect(listed.truncated).toBe(true);
});

test('listDirectory refuses a relative, a missing, a file and an unreadable path, each with its code', async () => {
  writeFileSync(join(root, 'file'), '');
  mkdirSync(join(root, 'locked'));
  chmodSync(join(root, 'locked'), 0o000);
  try {
    expect(await refusedWith(listDirectory({ path: 'work' }))).toBe('folder.notAbsolute');
    expect(await refusedWith(listDirectory({ path: join(root, 'missing') }))).toBe('folder.missing');
    expect(await refusedWith(listDirectory({ path: join(root, 'file') }))).toBe('folder.notDirectory');
    if (process.getuid?.() !== 0) expect(await refusedWith(listDirectory({ path: join(root, 'locked') }))).toBe('folder.unreadable');
  } finally {
    chmodSync(join(root, 'locked'), 0o700);
  }
});
