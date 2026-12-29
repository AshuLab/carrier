import { expect, test } from 'vitest';
import type { CatalogState } from '../../../../src/client/host/catalog.ts';
import { branchRows } from '../projects/branches.ts';
import { fakeService, settled } from '../../../../src/client/base/fake.ts';
import { hostConnection } from '../../../../src/client/host/host.ts';
import { foldersStore, repositoryIn } from './place-options.ts';
import { sendSteps } from './send-steps.ts';
import type { NewSessionState } from './state.ts';

const info = {
  folder: '/w/app', git: true, bare: false, linkedWorktree: false, repo: { owner: 'acme', name: 'app' }, branch: 'main', defaultBranch: 'main', dirty: 0, fetchedAt: null,
  branches: [{ name: 'main', remote: false, behind: 2 }, { name: 'dev', remote: false }, { name: 'origin/main', remote: true }],
};
const has = { info: { home: '/h', projectsFolder: '/h/projects' }, settings: { worktreeStart: 'remote' } } as unknown as CatalogState;
const steps = (more: object) => sendSteps({ place: { kind: 'folder', folder: '/w/app' }, info, worktree: false, name: '', ...more } as unknown as NewSessionState, has);

test('says what sending does, in order', () => {
  expect(steps({})).toEqual([]);
  expect(steps({ picked: 'dev' })).toEqual([{ does: 'change', from: 'main', to: 'dev' }]);
  expect(steps({ worktree: true, name: 'fox' })).toEqual([{ does: 'fetch', ref: 'origin/main' }, { does: 'cut', name: 'fox', ref: 'origin/main', isClone: false }]);
  expect(steps({ worktree: true, side: 'local' })).toEqual([{ does: 'cut', name: '', ref: 'main', isClone: false }]);
  const repo = { kind: 'repo', repo: 'acme/app', folder: '/h/projects/acme/app' };
  expect(steps({ place: { ...repo, toClone: true }, picked: 'dev' })).toEqual([{ does: 'download', repo: 'acme/app', into: '/h/projects' }]);
  expect(steps({ place: { ...repo, toClone: false }, worktree: true, name: 'fox' }).map(({ does }) => does)).toEqual(['update', 'cut']);
});

test('lists the branches by where they are', () => {
  const { local, remote } = branchRows(info, ' MA');
  expect(local).toEqual([{ name: 'main', behind: 2, ahead: 0, isDefault: true, checkedOut: true, localOnly: false }]);
  expect(remote.map(({ name, checkedOut }) => [name, checkedOut])).toEqual([['origin/main', false]]);
  expect(branchRows(info, 'dev').local[0]).toMatchObject({ localOnly: true, isDefault: false });
});

test('finds the repository in an address', () => {
  for (const typed of ['acme/app', ' https://github.com/acme/app.git ', 'github.com/acme/app/', 'git@github.com:acme/app.git', 'ssh://git@github.com/acme/app']) expect(repositoryIn(typed)).toBe('acme/app');
  for (const typed of ['', 'app', 'acme/app/x', 'https://gitlab.com/acme/app', '../app']) expect(repositoryIn(typed)).toBeUndefined();
});

test('opens the nearest folder over one that is not there yet, only when asked to', async () => {
  const fake = fakeService();
  const host = hostConnection(fake.open, 100);
  host.start();
  const service = fake.opened[0]!;
  service.hello();
  const folders = foldersStore(host);
  void folders.open('/w/projects', true);
  await service.refuse(service.take('listDirectory'), 'folder.missing');
  await service.reply(service.take('listDirectory'), { path: '/w', parent: '/', entries: [], truncated: false });
  expect(folders.state()).toMatchObject({ listing: { path: '/w' }, problem: undefined, loading: false });
  void folders.open('/w/none');
  await service.refuse(service.take('listDirectory'), 'folder.missing');
  await settled();
  expect(folders.state().problem).toBeDefined();
  host.stop();
});
