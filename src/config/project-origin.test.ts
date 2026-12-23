import { execFileSync } from 'node:child_process';
import { chmodSync, mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { afterEach, beforeEach, expect, test, vi } from 'vitest';
import { projectsPathOf } from './places.ts';
import { aliasedRepo, cloneOf, projectClone, projectFinder } from './project-origin.ts';
import { readProjectsFile } from './projects.ts';
import { addProjects } from './testing.ts';

let folder: string;
beforeEach(() => {
  folder = mkdtempSync(join(tmpdir(), 'carrier-origin-'));
});
afterEach(() => rmSync(folder, { recursive: true, force: true }));

test('the clone of a repository is the folder of the project whose origin is that repository, and none when there is no such project', () => {
  addProjects(folder, ['AshuLab/carrier', 'acme/web']);
  const clone = projectClone(folder);
  expect(clone('AshuLab/carrier')).toBe(join(folder, 'projects', 'AshuLab/carrier'));
  expect(clone('acme/web')).toBe(join(folder, 'projects', 'acme/web'));
  expect(clone('ashulab/CARRIER')).toBe(join(folder, 'projects', 'AshuLab/carrier')); // the same repository, whatever its case
  expect(clone('acme/other')).toBeUndefined();
});

test('a projects.json that cannot be read, and a project whose folder is not a repository, answer none', () => {
  writeFileSync(projectsPathOf(folder), '{ not json');
  expect(projectClone(folder)('acme/web')).toBeUndefined();
  writeFileSync(projectsPathOf(folder), JSON.stringify({ projects: [{ path: join(folder, 'gone'), origin: 'added' }] }));
  expect(projectClone(folder)('acme/web')).toBeUndefined();
});

test('a git that does not answer in time is said in the log, and a folder that is not a repository is not', () => {
  addProjects(folder, ['acme/web']);
  const warn = vi.spyOn(console, 'warn').mockImplementation(() => {});
  mkdirSync(join(folder, 'plain'));
  expect(cloneOf([{ path: join(folder, 'plain'), origin: 'added' }], 'acme/web')).toBeUndefined();
  expect(warn).not.toHaveBeenCalled();
  const bin = join(folder, 'bin');
  mkdirSync(bin);
  writeFileSync(join(bin, 'git'), '#!/bin/sh\nexec sleep 20\n');
  chmodSync(join(bin, 'git'), 0o755);
  vi.stubEnv('PATH', `${bin}:${process.env.PATH}`);
  try {
    expect(projectClone(folder)('acme/web')).toBeUndefined();
    expect(warn.mock.calls.flat().join(' ')).toContain('git took more than 5 s');
  } finally {
    vi.unstubAllEnvs();
    warn.mockRestore();
  }
}, 15_000);

test('a repository is a project exactly when it has a clone', () => {
  addProjects(folder, ['acme/web']);
  const read = readProjectsFile(folder);
  if (!read.ok) throw new Error('projects.json should be readable');
  expect(cloneOf(read.projects, 'acme/web')).toBeDefined();
  expect([projectFinder(read.projects)('acme/web'), projectFinder(read.projects)('acme/api')]).toEqual([true, false]);
});

test('a project that is only a subfolder of a repository does not take its origin: it is no clone of that repository', () => {
  addProjects(folder, ['acme/web']);
  const nested = join(folder, 'projects', 'acme/web', 'packages', 'docs');
  mkdirSync(nested, { recursive: true });
  const projects = [{ path: nested, origin: 'added' as const }];
  expect(cloneOf(projects, 'acme/web')).toBeUndefined();
  expect(projectFinder(projects)('acme/web')).toBe(false);
  expect(cloneOf([...projects, { path: join(folder, 'projects', 'acme/web'), origin: 'added' as const }], 'acme/web')).toBe(join(folder, 'projects', 'acme/web'));
  execFileSync('git', ['init', '--quiet', nested]);
  execFileSync('git', ['-C', nested, 'config', 'remote.origin.url', 'https://github.com/acme/docs.git']);
  expect(cloneOf(projects, 'acme/docs')).toBe(nested); // a repository of its own is a project of its own
});

test('the repository of an ssh alias of GitHub is `owner/name` as written, and none for any other remote', () => {
  const hostOf = (host: string) => ({ 'github.com-emu': 'github.com', work: 'ssh.github.com', 'gitlab-me': 'gitlab.com' }[host] ?? host);
  expect(aliasedRepo('git@github.com-emu:Acme/App.git', hostOf)).toBe('Acme/App');
  expect(aliasedRepo('ssh://git@work:443/acme/app', hostOf)).toBe('acme/app');
  for (const origin of ['git@gitlab-me:acme/app.git', 'git@unknown:acme/app.git', 'git@github.com-emu:acme', 'git@github.com-emu:../app', 'https://github.com-emu/acme/app', '']) expect(aliasedRepo(origin, hostOf), origin).toBeNull();
});

test('an ssh that cannot say where a host goes is asked again after a minute, and one that answered is kept', () => {
  const bin = join(folder, 'bin');
  mkdirSync(bin);
  const ssh = join(bin, 'ssh');
  writeFileSync(ssh, '#!/bin/sh\necho "$@" >> "$SSH_LOG"\n[ -f "$SSH_OK" ] || exit 255\necho "hostname github.com"\n');
  chmodSync(ssh, 0o755);
  const log = join(folder, 'ssh.log');
  const path = join(folder, 'flaky');
  mkdirSync(path, { recursive: true });
  execFileSync('git', ['init', '--quiet', path]);
  execFileSync('git', ['-C', path, 'config', 'remote.origin.url', 'git@flaky-alias:acme/app.git']);
  const projects = [{ path, origin: 'added' as const }];
  const asked = () => (readFileSync(log, 'utf8').match(/-G -- flaky-alias/g) ?? []).length;
  writeFileSync(log, '');
  vi.stubEnv('PATH', `${bin}:${process.env.PATH}`);
  vi.stubEnv('SSH_LOG', log);
  vi.stubEnv('SSH_OK', join(folder, 'ok'));
  vi.useFakeTimers({ toFake: ['Date'] });
  try {
    expect(cloneOf(projects, 'acme/app')).toBeUndefined(); // ssh fails: the host stands for itself, and the repository is not a project
    expect(cloneOf(projects, 'acme/app')).toBeUndefined();
    expect(asked()).toBe(1); // not asked again within the minute
    writeFileSync(join(folder, 'ok'), '');
    vi.setSystemTime(Date.now() + 61_000);
    expect(cloneOf(projects, 'acme/app')).toBe(path); // asked again, and answered
    expect(cloneOf(projects, 'acme/app')).toBe(path);
    expect(asked()).toBe(2); // an answer is kept
  } finally {
    vi.useRealTimers();
    vi.unstubAllEnvs();
  }
});
