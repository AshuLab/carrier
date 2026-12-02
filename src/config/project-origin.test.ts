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

test('projects.json is read each time: a project added or removed while the engine runs is followed', () => {
  const clone = projectClone(folder);
  expect(clone('acme/web')).toBeUndefined(); // no file: no projects
  addProjects(folder, ['acme/web']);
  expect(clone('acme/web')).toBe(join(folder, 'projects', 'acme/web'));
  writeFileSync(projectsPathOf(folder), JSON.stringify({ projects: [] }));
  expect(clone('acme/web')).toBeUndefined();
});

test('a projects.json that cannot be read, and a project whose folder is not a repository, answer none', () => {
  writeFileSync(projectsPathOf(folder), '{ not json');
  expect(projectClone(folder)('acme/web')).toBeUndefined();
  writeFileSync(projectsPathOf(folder), JSON.stringify({ projects: [{ path: join(folder, 'gone'), origin: 'added' }] }));
  expect(projectClone(folder)('acme/web')).toBeUndefined();
});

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

test('a project whose origin is an ssh alias of GitHub is the clone of that repository once ssh says the host is GitHub (ADR 0063)', () => {
  const path = join(folder, 'aliased');
  mkdirSync(path, { recursive: true });
  execFileSync('git', ['init', '--quiet', path]);
  const origin = (url: string) => execFileSync('git', ['-C', path, 'config', 'remote.origin.url', url]);
  const projects = [{ path, origin: 'added' as const }];
  const asked: string[] = [];
  const hostOf = (host: string) => {
    asked.push(host);
    return { 'github.com-emu': 'github.com', work: 'ssh.github.com', 'gitlab-me': 'gitlab.com' }[host] ?? host;
  };
  origin('git@github.com-emu:acme/app.git');
  expect(cloneOf(projects, 'acme/app', hostOf)).toBe(path);
  expect(cloneOf(projects, 'ACME/App', hostOf)).toBe(path); // the same repository, whatever its case
  expect(cloneOf(projects, 'acme/other', hostOf)).toBeUndefined();
  origin('ssh://git@work:443/acme/app.git');
  expect(cloneOf(projects, 'acme/app', hostOf)).toBe(path);
  // a host that ssh does not send to GitHub, or cannot say, is no GitHub repository
  origin('git@gitlab-me:acme/app.git');
  expect(cloneOf(projects, 'acme/app', hostOf)).toBeUndefined();
  origin('git@unknown:acme/app.git');
  expect(cloneOf(projects, 'acme/app', hostOf)).toBeUndefined();
  // a plain GitHub origin is read without asking ssh anything
  asked.length = 0;
  origin('https://github.com/acme/app.git');
  expect(cloneOf(projects, 'acme/app', hostOf)).toBe(path);
  expect(asked).toEqual([]);
});

test('the repository of an ssh alias of GitHub is `owner/name` as written, and none for any other remote', () => {
  const hostOf = (host: string) => ({ 'github.com-emu': 'github.com', work: 'ssh.github.com', 'gitlab-me': 'gitlab.com' }[host] ?? host);
  expect(aliasedRepo('git@github.com-emu:Acme/App.git', hostOf)).toBe('Acme/App');
  expect(aliasedRepo('ssh://git@work:443/acme/app', hostOf)).toBe('acme/app');
  for (const origin of ['git@gitlab-me:acme/app.git', 'git@unknown:acme/app.git', 'git@github.com-emu:acme', 'git@github.com-emu:../app', 'https://github.com-emu/acme/app', '']) expect(aliasedRepo(origin, hostOf), origin).toBeNull();
});

test('ssh is not asked for the host of GitHub\'s own address, whatever repository is looked for', () => {
  const path = join(folder, 'plain');
  mkdirSync(path, { recursive: true });
  execFileSync('git', ['init', '--quiet', path]);
  execFileSync('git', ['-C', path, 'config', 'remote.origin.url', 'git@github.com:acme/a.git']);
  const asked: string[] = [];
  const hostOf = (host: string) => (asked.push(host), host);
  expect(aliasedRepo('git@github.com:acme/a.git', hostOf)).toBeNull();
  expect(cloneOf([{ path, origin: 'added' as const }], 'acme/zzz', hostOf)).toBeUndefined(); // another repository: the origin is not looked up through ssh
  expect(asked).toEqual([]);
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
