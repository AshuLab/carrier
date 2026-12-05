import { chmodSync, mkdirSync, mkdtempSync, readFileSync, realpathSync, rmSync, symlinkSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { afterEach, beforeEach, expect, test } from 'vitest';
import { checkFolder, checkProjectFolder, checkProjectsFolder, sameRepository, sshAliasOf } from './folder.ts';

let base: string;
let home: string;
let work: string;
beforeEach(() => {
  base = mkdtempSync(join(tmpdir(), 'fo-'));
  home = join(base, 'home');
  work = join(base, 'work');
  for (const dir of ['engine/repos/acme/app', 'sessions/state', 'sessions/logs', 'sessions/worktrees/acme']) mkdirSync(join(home, dir), { recursive: true });
  mkdirSync(work);
});
afterEach(() => rmSync(base, { recursive: true, force: true }));

test('an existing folder is accepted and comes back as its real path', () => {
  expect(checkFolder(work, home)).toBe(realpathSync(work));
  // the sessions service's own folders are the chat's to work in (its worktrees are session folders), and so is the Carrier folder itself
  for (const inside of ['', 'sessions', 'sessions/worktrees/acme']) expect(checkFolder(join(home, inside), home)).toBe(realpathSync(join(home, inside)));
});

test('a folder that does not exist, a file and a relative path are refused with a reason', () => {
  writeFileSync(join(work, 'file.txt'), '');
  expect(() => checkFolder(join(work, 'missing'), home)).toThrow('does not exist');
  expect(() => checkFolder(join(work, 'file.txt'), home)).toThrow('not a folder');
  expect(() => checkFolder('work', home)).toThrow('absolute');
});

test.each(['engine', 'engine/repos/acme/app'])('%s of the Carrier folder is refused', (inside) => {
  expect(() => checkFolder(join(home, inside), home)).toThrow(/inside Carrier's own engine folder/);
});

test('a symlink into the engine folder is refused too', () => {
  symlinkSync(join(home, 'engine', 'repos', 'acme', 'app'), join(work, 'link'));
  expect(() => checkFolder(join(work, 'link'), home)).toThrow(/inside Carrier's own engine folder/);
});

test('a Carrier folder that is itself reached through a symlink is still protected', () => {
  symlinkSync(home, join(base, 'alias'));
  expect(() => checkFolder(join(home, 'engine'), join(base, 'alias'))).toThrow(/engine/);
  expect(() => checkFolder(join(base, 'alias', 'engine'), home)).toThrow(/engine/);
});

test('a folder that only starts with the name of the engine folder is fine', () => {
  mkdirSync(join(home, 'engine-old'));
  expect(checkFolder(join(home, 'engine-old'), home)).toBe(realpathSync(join(home, 'engine-old')));
});

test("a projects folder may not exist yet, but not be relative nor lie in the engine's folder or the sessions service's own state, logs and worktrees, even through a symlink", () => {
  expect(checkProjectsFolder(join(home, 'projects'), home)).toBe(join(home, 'projects'));
  expect(checkProjectsFolder(home, home)).toBe(home); // the Carrier folder itself is checked again below, per project
  expect(checkProjectsFolder(join(work, 'a', 'b'), home)).toBe(join(work, 'a', 'b'));
  expect(() => checkProjectsFolder('projects', home)).toThrow('absolute');
  for (const name of ['engine', join('sessions', 'state'), join('sessions', 'logs'), join('sessions', 'worktrees'), join('sessions', 'pending'), join('sessions', 'data')]) {
    expect(() => checkProjectsFolder(join(home, name), home)).toThrow(`inside Carrier's own ${name} folder`);
    expect(() => checkProjectsFolder(join(home, name, 'new', 'deeper'), home)).toThrow(`inside Carrier's own ${name} folder`);
  }
  symlinkSync(join(home, 'engine'), join(work, 'link'));
  expect(() => checkProjectsFolder(join(work, 'link', 'x'), home)).toThrow("inside Carrier's own engine folder");
  symlinkSync(join(home, 'sessions', 'state'), join(work, 'state-link'));
  expect(() => checkProjectsFolder(join(work, 'state-link', 'x'), home)).toThrow(/sessions.state folder/);
});

type ProjectFolderFixture = {
  carrier: string;
  layout: {
    dirs: string[];
    files: Record<string, string>;
    symlinks: Record<string, string>;
    unreadable: string[];
  };
  cases: {
    name: string;
    path: string;
    carrier?: string;
    relative?: boolean;
    refusal: string | null;
  }[];
};

const projectFolderFixture = JSON.parse(readFileSync(fileURLToPath(new URL('../../macos/Tests/Fixtures/project-folder.json', import.meta.url)), 'utf8')) as ProjectFolderFixture;

test.each(projectFolderFixture.cases)('checkProjectFolder: $name', (entry) => {
  const root = mkdtempSync(join(tmpdir(), 'pf-'));
  try {
    for (const dir of projectFolderFixture.layout.dirs) mkdirSync(join(root, dir), { recursive: true });
    for (const [file, body] of Object.entries(projectFolderFixture.layout.files)) {
      mkdirSync(dirname(join(root, file)), { recursive: true });
      writeFileSync(join(root, file), body);
    }
    for (const [link, target] of Object.entries(projectFolderFixture.layout.symlinks)) {
      symlinkSync(join(root, target), join(root, link));
    }
    for (const dir of projectFolderFixture.layout.unreadable) chmodSync(join(root, dir), 0o000);

    const carrier = join(root, entry.carrier ?? projectFolderFixture.carrier);
    const target = entry.relative === true ? entry.path : join(root, entry.path);
    if (entry.refusal === null) {
      expect(checkProjectFolder(target, carrier)).toBe(realpathSync(target));
    } else {
      expect(() => checkProjectFolder(target, carrier)).toThrow(entry.refusal);
    }
  } finally {
    for (const dir of projectFolderFixture.layout.unreadable) chmodSync(join(root, dir), 0o755);
    rmSync(root, { recursive: true, force: true });
  }
});

// The origin function: one table, `same-repository.json`, which the app's `sameRepository` runs too.
const sameRepositoryTable = JSON.parse(readFileSync(fileURLToPath(new URL('../../macos/Tests/Fixtures/same-repository.json', import.meta.url)), 'utf8')) as { one: string[]; different: string[]; notAddresses: string[] };

test('every form of one repository is the same repository as every other', () => {
  expect(sameRepositoryTable.one.length).toBeGreaterThanOrEqual(4);
  for (const a of sameRepositoryTable.one) for (const b of sameRepositoryTable.one) expect(sameRepository(a, b), `${a} ${b}`).toBe(true);
});

test('another owner, another name and a host that is not GitHub are other repositories', () => {
  for (const other of sameRepositoryTable.different) for (const one of sameRepositoryTable.one) expect(sameRepository(other, one), `${other} ${one}`).toBe(false);
});

test('an empty string and what is not an address match nothing, not even themselves', () => {
  for (const value of sameRepositoryTable.notAddresses) for (const other of [...sameRepositoryTable.one, value]) expect(sameRepository(value, other), `${value} ${other}`).toBe(false);
});

// The ssh remote function: one table, `ssh-alias.json`, which the app's `sshAliasedRemote` runs too, so the engine and the app read the same remotes as aliases.
const sshAliasTable = JSON.parse(readFileSync(fileURLToPath(new URL('../../macos/Tests/Fixtures/ssh-alias.json', import.meta.url)), 'utf8')) as { aliased: { remote: string; host: string; path: string }[]; notAliased: string[] };

test('an ssh remote is read as its host and path, and the port only in the URL form', () => {
  expect(sshAliasTable.aliased.length).toBeGreaterThanOrEqual(6);
  for (const { remote, host, path } of sshAliasTable.aliased) expect(sshAliasOf(remote), remote).toEqual({ host, path });
});

test('what is not an ssh remote of a host that could be one of an ssh config is not read as one', () => {
  for (const remote of sshAliasTable.notAliased) expect(sshAliasOf(remote), remote).toBeNull();
});
