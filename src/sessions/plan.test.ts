import { expect, test } from 'vitest';
import { plan } from './plan.ts';

test('a plan for a new project still parses with the kind an older app sends', () => {
  const sent = { workspace: { kind: 'project', name: 'my-app' }, agent: 'claude', text: 'hi' };
  expect(plan.parse(sent).workspace).toEqual({ kind: 'project', name: 'my-app' });
  expect(plan.safeParse({ ...sent, branch: 'main' }).success).toBe(false); // a new project has no commits
});

test('a plan may name no provider: the host starts it with the defaults of its sessions.json', () => {
  const parsed = plan.parse({ workspace: { kind: 'project', name: 'my-app' }, text: 'hi' });
  expect(parsed.agent).toBeUndefined();
});

test('a plan for a scratch session names no folder, and gives it no branch and no worktree', () => {
  const sent = { workspace: { kind: 'scratch' }, text: 'hi' };
  expect(plan.parse(sent).workspace).toEqual({ kind: 'scratch' });
  expect(plan.safeParse({ ...sent, branch: 'main' }).success).toBe(false);
  expect(plan.safeParse({ ...sent, worktree: {} }).success).toBe(false);
  expect(plan.safeParse({ workspace: { kind: 'scratch', folder: '/tmp' }, text: 'hi' }).success).toBe(false);
  expect(plan.parse({ workspace: { kind: 'folder', folder: '/tmp' }, text: 'hi', branch: 'main', worktree: {} }).branch).toBe('main'); // the other kinds are as they were
});
