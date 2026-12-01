import { execFileSync } from 'node:child_process';
import { mkdirSync, mkdtempSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { afterEach, beforeEach, expect, test } from 'vitest';
import { projectsPathOf } from './places.ts';
import { cloneOf, projectClone, projectFinder } from './project-origin.ts';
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
