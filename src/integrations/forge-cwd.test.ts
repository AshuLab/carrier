import { execFileSync } from 'node:child_process';
import { mkdirSync, mkdtempSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { afterEach, beforeEach, expect, test } from 'vitest';
import { enginePlacesOf } from '../config/places.ts';
import { forgeCwd } from './forge-cwd.ts';

let root: string;
beforeEach(() => {
  root = mkdtempSync(join(tmpdir(), 'carrier-forge-cwd-'));
});
afterEach(() => rmSync(root, { recursive: true, force: true }));

const origin = (cwd: string) => execFileSync('git', ['remote', 'get-url', 'origin'], { cwd, encoding: 'utf8' }).trim();

const none = () => undefined;

test('with no project it is a stub repo whose origin is the repo, reused afterwards; once the repo has a project, the project\'s folder', () => {
  const project = join(root, 'projects', 'carrier');
  let clone: string | undefined;
  const cwd = forgeCwd(enginePlacesOf(root), () => clone);
  const stub = cwd('AshuLab/carrier');
  expect(stub).toBe(join(root, 'engine', 'state', 'forge-cwd', 'AshuLab', 'carrier'));
  expect(origin(stub)).toBe('https://github.com/AshuLab/carrier.git');
  expect(cwd('AshuLab/carrier')).toBe(stub);

  clone = project;
  expect(cwd('AshuLab/carrier')).toBe(stub); // a project whose folder is not a repository any more is not run in
  mkdirSync(project, { recursive: true });
  execFileSync('git', ['init', '-q'], { cwd: project });
  expect(cwd('AshuLab/carrier')).toBe(project);
});

test('a stub left without origin by a killed process is completed', () => {
  const stub = forgeCwd(enginePlacesOf(root), none)('AshuLab/carrier');
  execFileSync('git', ['remote', 'remove', 'origin'], { cwd: stub });
  expect(origin(forgeCwd(enginePlacesOf(root), none)('AshuLab/carrier'))).toBe('https://github.com/AshuLab/carrier.git');
});

test('rejects a repo that is not owner/name before touching the disk', () => {
  for (const bad of ['carrier', '../x', 'a/..', 'a/b/c']) expect(() => forgeCwd(enginePlacesOf(root), none)(bad)).toThrow('invalid repo');
});
