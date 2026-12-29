import { readFileSync } from 'node:fs';
import { expect, test } from 'vitest';
import type { ChatOption, WorkspaceInfo } from '../../../../src/client/connection/protocol.ts';
import { chooseAll, choose, shownOptions } from '../../../../src/client/message/agent-options.ts';
import { keptPick, startPoint, startWarning, worktreeClash } from './workspace.ts';

const info: WorkspaceInfo = {
  folder: '/w', git: true, bare: false, linkedWorktree: false, repo: null, branch: 'dev', defaultBranch: 'main', dirty: 0, fetchedAt: null,
  branches: [{ name: 'dev', remote: false }, { name: 'main', remote: false, ahead: 2, behind: 3 }, { name: 'origin/main', remote: true }, { name: 'origin/new', remote: true }],
};
const from = (picked?: string, side?: 'remote' | 'local', more: Partial<WorkspaceInfo> = {}, toClone = false) => startPoint({ ...info, ...more }, { picked, side, setting: 'remote', toClone });

test('a worktree starts from the picked branch on the side that has it, that was chosen or that the host says', () => {
  expect(from()).toEqual({ branch: 'main', side: 'remote' }); // the default one, whatever is checked out
  expect(from(undefined, undefined, { defaultBranch: 'gone' })).toEqual({ branch: 'dev', side: 'local' });
  expect(from('main')).toEqual({ branch: 'main', side: 'remote' });
  expect(from('main', 'local')).toEqual({ branch: 'main', side: 'local' });
  expect(from('origin/new', 'local')).toEqual({ branch: 'new', side: 'remote' }); // only there
  expect(from(undefined, undefined, { branch: null })).toEqual({ branch: 'main', side: 'remote' });
  expect(from(undefined, undefined, { branch: null, defaultBranch: null })).toBeUndefined();
  expect(from('main', undefined, {}, true)).toEqual({ branch: 'main' });
  expect(startWarning(info, { branch: 'main', side: 'local' })).toEqual({ kind: 'behind', count: 3 });
  expect(startWarning(info, { branch: 'main', side: 'remote' })).toEqual({ kind: 'notPushed', count: 2 });
  expect(startWarning(info, { branch: 'dev', side: 'local' })).toBeUndefined();
});

test('the branch of a kept plan is a pick only when the draft would not have it by itself', () => {
  expect([keptPick(info, 'main', true), keptPick(info, 'dev', false), keptPick(info, undefined, true)]).toEqual([undefined, undefined, undefined]);
  expect([keptPick(info, 'dev', true), keptPick(info, 'main', false)]).toEqual(['dev', 'main']);
  const remote = { ...info, branches: [{ name: 'dev', remote: false }, { name: 'origin/main', remote: true }] };
  expect([keptPick(remote, 'main', true), keptPick(remote, 'origin/main', true), keptPick(remote, 'main', false)]).toEqual([undefined, undefined, 'main']);
});

test('two projects cannot share the folder of their worktrees, by the table the Mac app and the host use', () => {
  const { cases } = JSON.parse(readFileSync(new URL('../../../../apple/Tests/Fixtures/worktree-clash.json', import.meta.url), 'utf8')) as {
    cases: { name: string; folder: string; repo?: string; others: { path: string; name?: string; repo?: string }[]; refusal: string | null }[];
  };
  for (const { name, folder, repo, others, refusal } of cases) {
    const clash = worktreeClash(others.map((other) => ({ ...other, repo: other.repo ?? null })), folder, repo ?? null);
    expect(clash ? `The worktrees of ${clash.project} already use the folder ${clash.directory}; two projects cannot share it` : null, name).toBe(refusal);
  }
});

const offered: ChatOption[] = [
  { id: 'model', label: 'Model', current: 'big', values: [{ id: 'big', label: 'Big', efforts: ['low', 'max'], defaultEffort: 'max' }, { id: 'mid', label: 'Mid', efforts: ['low', 'high'], defaultEffort: 'high' }, { id: 'tiny', label: 'Tiny', efforts: [] }] },
  { id: 'effort', label: 'Effort', current: 'low', values: [{ id: 'low', label: 'low' }, { id: 'max', label: 'max' }] },
  { id: 'access', label: 'Access', current: 'ask', values: [{ id: 'ask', label: 'Ask' }, { id: 'all', label: 'All' }] },
];

test('the reasoning levels are the ones of the chosen model, and what an agent does not list is not chosen', () => {
  const effort = (chosen: Record<string, string>) => shownOptions(offered, chosen).find((option) => option.id === 'effort');
  expect(effort({ model: 'mid' })).toMatchObject({ current: 'high', values: [{ id: 'low' }, { id: 'high' }] });
  expect(effort({ model: 'tiny' })).toBeUndefined();
  expect(choose(offered, { model: 'big', effort: 'max', access: 'all' }, 'model', 'mid')).toEqual({ model: 'mid', access: 'all' });
  expect(choose(offered, { effort: 'low' }, 'model', 'mid')).toEqual({ model: 'mid', effort: 'low' });
  expect(chooseAll(offered, { effort: 'high', access: 'nope', model: 'mid', gone: 'x' })).toEqual({ model: 'mid', effort: 'high' });
});

test('an access the agent does not list becomes asking, and one that was not wanted stays the agent’s', () => {
  const access: ChatOption[] = [{ id: 'permissionMode', label: 'Access', current: 'free', values: ['default', 'free'].map((id) => ({ id, label: id })) }];
  expect(chooseAll(access, { permissionMode: 'plan' })).toEqual({ permissionMode: 'default' });
  expect(chooseAll(access, { approvalPolicy: 'untrusted', sandbox: 'read-only' })).toEqual({ permissionMode: 'default' });
  expect(chooseAll(access, { permissionMode: 'free' })).toEqual({ permissionMode: 'free' });
  expect(chooseAll(access, { model: 'gone', effort: 'high', permissionMode: '' })).toEqual({});
});
