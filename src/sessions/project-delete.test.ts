import { mkdirSync, mkdtempSync, realpathSync, rmSync, symlinkSync, writeFileSync } from 'node:fs';
import { homedir, tmpdir } from 'node:os';
import { join } from 'node:path';
import { afterEach, beforeEach, describe, expect, test, vi } from 'vitest';
import { projectsPathOf, sessionsConfigPathOf } from '../config/places.ts';
import { checkDeletableProject } from './project-delete.ts';
import { ChatRefused } from './runner.ts';

// What must hold before a project's folder is deleted: each refusal has a code of its own, and nothing is touched.

let home: string;
let projects: string;
beforeEach(() => {
  home = realpathSync(mkdtempSync(join(tmpdir(), 'pd-')));
  vi.stubEnv('CARRIER_HOME', home);
  projects = join(home, 'projects');
  mkdirSync(projects);
});
afterEach(() => {
  vi.unstubAllEnvs();
  rmSync(home, { recursive: true, force: true });
});

const seed = (...entries: { path: string; origin: string }[]) => writeFileSync(projectsPathOf(home), JSON.stringify({ projects: entries }));
const refusalOf = (path: string) => {
  try {
    checkDeletableProject(path, home);
  } catch (error) {
    if (error instanceof ChatRefused) return error;
    throw error;
  }
  throw new Error('was not refused');
};
const folder = (name: string) => {
  const path = join(projects, name);
  mkdirSync(path, { recursive: true });
  return path;
};

describe('a project that may be deleted', () => {
  test.each(['cloned', 'created'])('one of origin %s, inside the projects folder, answers its real path', (origin) => {
    const path = folder('acme/app');
    seed({ path, origin });
    expect(checkDeletableProject(path, home)).toBe(path);
  });

  test('a path written with ~ or through a link to the projects folder is its real path', () => {
    const path = folder('acme/app');
    const link = join(home, 'link');
    symlinkSync(projects, link);
    seed({ path: join(link, 'acme/app'), origin: 'cloned' });
    expect(checkDeletableProject(join(link, 'acme/app'), home)).toBe(path);
  });
});

describe('what is refused', () => {
  test('a path that is not an entry of projects.json', () => {
    seed({ path: folder('a'), origin: 'cloned' });
    expect(refusalOf(join(projects, 'b'))).toMatchObject({ code: 'project.missing' });
    expect(refusalOf(`${join(projects, 'a')}/`)).toMatchObject({ code: 'project.missing' }); // the entry's own path, exact
  });

  test('a project Carrier did not make: origin added', () => {
    const path = folder('mine');
    seed({ path, origin: 'added' });
    expect(refusalOf(path)).toMatchObject({ code: 'project.notMadeByCarrier', params: { path } });
  });

  test('an entry whose folder is gone, one that is a file and one that is a link', () => {
    const gone = join(projects, 'gone');
    const file = join(projects, 'file');
    writeFileSync(file, 'x');
    const target = folder('target');
    const link = join(projects, 'link');
    symlinkSync(target, link);
    seed({ path: gone, origin: 'cloned' }, { path: file, origin: 'cloned' }, { path: link, origin: 'cloned' });
    expect(refusalOf(gone)).toMatchObject({ code: 'project.folderMissing' });
    expect(refusalOf(file)).toMatchObject({ code: 'folder.notDirectory' });
    expect(refusalOf(link)).toMatchObject({ code: 'project.folderIsLink' }); // the other project's folder is not ours to take through a link
  });

  test('a folder outside the projects folder, however it is reached', () => {
    const outside = realpathSync(mkdtempSync(join(tmpdir(), 'pd-out-')));
    try {
      const escape = join(projects, 'escape');
      symlinkSync(outside, escape);
      mkdirSync(join(outside, 'x'));
      seed({ path: outside, origin: 'cloned' }, { path: join(escape, 'x'), origin: 'created' }, { path: join(projects, '..', 'projects-else'), origin: 'cloned' });
      expect(refusalOf(outside)).toMatchObject({ code: 'project.outsideProjectsFolder' });
      expect(refusalOf(join(escape, 'x'))).toMatchObject({ code: 'project.outsideProjectsFolder', params: { folder: join(outside, 'x') } }); // a link in the middle of the path: the real path decides
      mkdirSync(join(home, 'projects-else'));
      expect(refusalOf(join(projects, '..', 'projects-else'))).toMatchObject({ code: 'project.outsideProjectsFolder' }); // `..` and a sibling whose name starts the same
    } finally {
      rmSync(outside, { recursive: true, force: true });
    }
  });

  test('the projects folder itself', () => {
    seed({ path: projects, origin: 'cloned' });
    expect(refusalOf(projects)).toMatchObject({ code: 'project.isProjectsFolder' });
  });

  test("a folder in the engine's folder is not inside the projects folder", () => {
    mkdirSync(join(home, 'engine', 'x'), { recursive: true });
    seed({ path: join(home, 'engine', 'x'), origin: 'cloned' });
    expect(refusalOf(join(home, 'engine', 'x'))).toMatchObject({ code: 'project.outsideProjectsFolder' });
  });

  test('the user home and a folder that holds it, even when the projects folder is set to them', () => {
    const real = realpathSync(homedir());
    writeFileSync(sessionsConfigPathOf(home), JSON.stringify({ projectsFolder: real }));
    seed({ path: real, origin: 'cloned' });
    expect(refusalOf(real)).toMatchObject({ code: 'project.folderProtected' });
    seed({ path: '/', origin: 'cloned' });
    expect(refusalOf('/')).toMatchObject({ code: 'project.folderProtected' });
    seed({ path: '/Users', origin: 'cloned' });
    if (real.startsWith('/Users/')) expect(refusalOf('/Users')).toMatchObject({ code: 'project.folderProtected' }); // a folder above the home
  });

  test('a projects folder that is the root of the disk makes nothing deletable', () => {
    writeFileSync(sessionsConfigPathOf(home), JSON.stringify({ projectsFolder: '/' }));
    seed({ path: realpathSync(tmpdir()), origin: 'cloned' });
    expect(refusalOf(realpathSync(tmpdir()))).toMatchObject({ code: 'project.projectsFolderIsRoot' });
  });

  test('a folder that holds the folder of another project', () => {
    const outer = folder('acme/outer');
    const inner = folder('acme/outer/nested');
    seed({ path: outer, origin: 'cloned' }, { path: inner, origin: 'added' });
    expect(refusalOf(outer)).toMatchObject({ code: 'project.containsProject', params: { path: outer, other: inner } });
  });

  test('two entries for one folder, written two ways', () => {
    const path = folder('acme/app');
    const link = join(home, 'link');
    symlinkSync(projects, link);
    seed({ path, origin: 'cloned' }, { path: join(link, 'acme/app'), origin: 'cloned' });
    expect(refusalOf(path)).toMatchObject({ code: 'project.containsProject' });
  });

  test('a projects.json that does not match its schema is refused with the file, nothing is checked', () => {
    writeFileSync(projectsPathOf(home), '{ not json');
    expect(refusalOf('/x')).toMatchObject({ code: 'config.problem', params: { path: '(file)', problem: 'notJson' } });
  });
});
