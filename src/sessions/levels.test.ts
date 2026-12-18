import { expect, test } from 'vitest';
import { childOptions, createdOptions, delegationRefusal, levelOf, type Level } from './levels.ts';

const claude = (permissionMode: string) => ({ permissionMode });
const codex = (sandbox: string, approvalPolicy?: string) => ({ sandbox, ...(approvalPolicy && { approvalPolicy }) });

test('a level 0 agent under a level 2 parent stays at 0 and is not lowered', () => {
  expect(childOptions('claude', claude('dontAsk'), 2)).toEqual({ options: claude('dontAsk'), level: 0, lowered: false });
  expect(childOptions('codex', codex('read-only', 'on-request'), 2)).toEqual({ options: codex('read-only', 'on-request'), level: 0, lowered: false });
});

test('a parent in auto has a Claude child in auto and a Codex child at 2, and a parent at 0 has a child that only reads', () => {
  expect(childOptions('claude', claude('auto'), 3)).toEqual({ options: claude('auto'), level: 3, lowered: false });
  expect(childOptions('claude', claude('acceptEdits'), 3)).toEqual({ options: claude('acceptEdits'), level: 2, lowered: false });
  expect(childOptions('claude', {}, 3)).toEqual({ options: claude('auto'), level: 3, lowered: false }); // sets no permission: takes the parent's
  expect(childOptions('codex', codex('workspace-write', 'on-request'), 3)).toEqual({ options: codex('workspace-write', 'on-request'), level: 2, lowered: false });
  expect(childOptions('codex', codex('danger-full-access', 'never'), 3)).toEqual({ options: codex('workspace-write', 'on-request'), level: 2, lowered: true });
  expect(childOptions('claude', claude('auto'), 2)).toEqual({ options: claude('acceptEdits'), level: 2, lowered: true });
  expect(childOptions('claude', claude('plan'), 3)).toEqual({ options: claude('plan'), level: 0, lowered: false });
  for (const own of [claude('auto'), claude('acceptEdits'), codex('workspace-write', 'never'), {}]) expect(levelOf('claude', childOptions('claude', own, 0).options)).toBe(0);
  expect(childOptions('codex', codex('workspace-write', 'never'), 0)).toEqual({ options: codex('read-only', 'untrusted'), level: 0, lowered: true });
});

test('an agent that sets no permission takes its parent\'s level, and the model and the effort do not count as setting one', () => {
  for (const parent of [0, 1, 2, 3] as Level[]) {
    const options = ['dontAsk', 'default', 'acceptEdits', 'auto'][parent]!;
    expect(childOptions('claude', {}, parent)).toEqual({ options: claude(options), level: parent, lowered: false });
    expect(childOptions('claude', { model: 'opus', effort: 'high' }, parent)).toEqual({ options: { model: 'opus', effort: 'high', permissionMode: options }, level: parent, lowered: false });
  }
  // Codex has nothing above 2: a parent at 3 gives its child 2, and that is not lowering what the agent never set
  expect(childOptions('codex', {}, 1)).toEqual({ options: codex('workspace-write', 'untrusted'), level: 1, lowered: false });
  expect(childOptions('codex', {}, 3)).toEqual({ options: codex('workspace-write', 'on-request'), level: 2, lowered: false });
  expect(childOptions('codex', {}, 0)).toEqual({ options: codex('read-only', 'untrusted'), level: 0, lowered: false });
});

test('delegation is refused only for what the mechanism cannot do: options off the scale, another harness, a Codex app-server that is unknown or older than the floor', () => {
  for (const permissionMode of ['dontAsk', 'plan', 'default', 'acceptEdits', 'auto']) expect(delegationRefusal('claude', claude(permissionMode)), permissionMode).toBeUndefined();
  for (const approvalPolicy of ['untrusted', 'on-request', 'never']) expect(delegationRefusal('codex', codex('workspace-write', approvalPolicy), '0.122.0'), approvalPolicy).toBeUndefined();
  expect(delegationRefusal('codex', codex('read-only', 'never'), '0.130.0')).toBeUndefined();
  expect(delegationRefusal('claude', claude('bypassPermissions'))).toMatch(/off the permission scale/);
  expect(delegationRefusal('codex', codex('danger-full-access', 'on-request'), '0.130.0')).toMatch(/off the permission scale/);
  expect(delegationRefusal('gemini', {})).toBe('Sessions on gemini cannot start provider runs');
  expect(delegationRefusal('agy', {})).toBe('Sessions on Antigravity cannot start provider runs');
  expect(delegationRefusal('codex', {})).toMatch(/not known/);
  expect(delegationRefusal('codex', {}, '0.121.9')).toMatch(/older than 0.122.0/);
});

test('a created session takes the higher of the creator\'s level and the agent\'s own, and an own default off the scale gives way', () => {
  expect(createdOptions('claude', claude('auto'), 0)).toEqual(claude('auto'));
  expect(createdOptions('claude', claude('plan'), 3)).toEqual(claude('auto'));
  expect(createdOptions('claude', { model: 'opus', ...claude('dontAsk') }, 2)).toEqual({ model: 'opus', ...claude('acceptEdits') });
  expect(createdOptions('claude', {}, 0)).toEqual(claude('default')); // the adapter's default is the person's
  expect(createdOptions('claude', {}, 3)).toEqual(claude('auto'));
  expect(createdOptions('claude', claude('bypassPermissions'), 1)).toEqual(claude('default'));
  expect(createdOptions('codex', codex('read-only', 'untrusted'), 3)).toEqual(codex('workspace-write', 'on-request'));
});
