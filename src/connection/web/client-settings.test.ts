import { execFileSync } from 'node:child_process';
import { existsSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { expect, test } from 'vitest';
import { cleanupOf, losesWork, projectRefsStore, removalOf } from '../../../web/src/core/projects/project-refs.ts';
import { projectsStore } from '../../../web/src/core/projects/projects.ts';
import { roleRows } from '../../../web/src/core/settings/roles.ts';
import { settingsStore } from '../../../web/src/core/settings/settings.ts';
import { usageStore } from '../../../web/src/core/usage/usage.ts';
import { carrier, ends, eventually, root } from './client.fixture.ts';

test('settings: an account, the setup of Fleet, a role of one repository and a refusal, each read back as the host has it', async () => {
  const { host } = await carrier();
  const settings = settingsStore(host);
  for (const reading of [settings.fleet, settings.accounts, settings.sessions]) reading.start();
  await eventually(() => expect(settings.fleet.state().value?.exists).toBe(false));

  await settings.change('add', 'addAccount', { account: { name: 'work', harness: 'claude' } });
  await eventually(() => expect(settings.accounts.state().value?.accounts.map(({ name }) => name)).toContain('work'));
  expect(await settings.change('add', 'addAccount', { account: { name: 'work', harness: 'claude' } })).toBeUndefined();
  expect(settings.changes.state()).toMatchObject({ saving: [], problems: { add: { code: 'account.taken' } } });

  const role = { identity: { kind: 'gh' as const }, provider: 'work' };
  await settings.change('setup', 'createEngineConfig', { author: role, reviewer: role, repos: [] });
  expect(settings.changes.state().problems.setup).toBeUndefined();
  await eventually(() => expect(settings.fleet.state().value?.exists).toBe(true));
  await settings.change('author', 'editRole', { role: 'author', changes: { model: 'other' } });
  expect(settings.changes.state().fleet).toEqual({ engine: 'notRunning' });
  const rows = () => {
    const read = settings.fleet.state().value;
    return read?.exists ? roleRows(read.config, ['work']) : [];
  };
  await eventually(() => expect(rows().map(({ key, value, problems }) => [key, value.model === 'other', problems])).toEqual([['author', true, []], ['reviewer', false, []]]));

  await settings.change('days', 'editSessionsSettings', { changes: { archiveAfterDays: 9 } });
  await eventually(() => expect(settings.sessions.state().value?.settings.archiveAfterDays).toBe(9));

  const usage = usageStore(host);
  await usage.filter({ days: 7, source: 'chat', search: ' ' });
  expect(usage.state()).toMatchObject({ loading: false, problem: undefined, value: { byModel: [] } });
});

test('projects: added once, changed, and its finished branches removed while the ones that hold work stay', async () => {
  const { host, work, catalog } = await carrier({ realGit: true });
  const git = (...args: string[]) => execFileSync('git', ['-c', 'user.name=t', '-c', 'user.email=t@t', ...args], { cwd: work, stdio: 'pipe' });
  git('init', '-q', '-b', 'main');
  git('commit', '-q', '--allow-empty', '-m', 'one');
  git('branch', 'done');
  git('checkout', '-q', '-b', 'mine');
  git('commit', '-q', '--allow-empty', '-m', 'only here');
  git('checkout', '-q', 'main');
  git('worktree', 'add', '-q', join(root, 'tree'), '-b', 'tree');
  writeFileSync(join(root, 'tree', 'new.txt'), 'not saved');

  const projects = projectsStore(host, catalog);
  projects.start();
  ends.push(projects.stop);
  const added = await projects.add(work);
  expect(added?.added).toBe(true);
  await eventually(() => expect(catalog.state().projects).toHaveLength(1));
  expect(await projects.add(`${work}/`)).toEqual({ path: added!.path, added: false });
  expect(await projects.add(join(root, 'tree'))).toBeUndefined();
  expect(projects.changes.state().problems.add).toMatchObject({ why: 'worktree' });
  await projects.change('name', 'updateProject', { path: added!.path, name: 'Mine' });
  await eventually(() => expect(catalog.state().projects[0]?.name).toBe('Mine'));
  await projects.measure([work]);
  await eventually(() => expect(Object.values(projects.state().disk)[0]?.bytes).toBeGreaterThan(0));

  const refs = projectRefsStore(host, work);
  await refs.show('other');
  expect(refs.state().problem).toBeUndefined();
  const named = (branch: string) => Object.values(refs.state().checked).find((ref) => ref.branch === branch)!;
  expect([losesWork(named('mine')), losesWork(named('tree')), named('tree').dirty]).toEqual([true, true, 1]);

  // what was seen is not what there is any more: it stays
  const seen = removalOf(named('tree'));
  writeFileSync(join(root, 'tree', 'more.txt'), 'nor this');
  await refs.remove([seen]);
  expect(Object.keys(refs.state().failed)).toEqual([seen.id]);
  expect(existsSync(join(root, 'tree', 'new.txt'))).toBe(true);

  await refs.remove([...cleanupOf(refs.state().finished), removalOf(named('done'))].slice(0, 1));
  expect(execFileSync('git', ['branch', '--format=%(refname:short)'], { cwd: work, encoding: 'utf8' }).trim().split('\n')).toEqual(['main', 'mine', 'tree']);
  expect(refs.state().removing).toEqual([]);
});
