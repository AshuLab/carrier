import { expect, test } from 'vitest';
import { commandOf } from './account-words.ts';

test('an account is signed in with its own program and folder', () => {
  expect(commandOf({ harness: 'claude' }, 'signIn')).toBe('claude auth login');
  expect(commandOf({ harness: 'codex', command: "/my apps/it's/codex", configDir: '/me/.codex-work' }, 'signIn')).toBe("CODEX_HOME=/me/.codex-work '/my apps/it'\\''s/codex' login");
  expect(commandOf({ harness: 'agy', command: '/opt/agy' }, 'update')).toBe('/opt/agy update');
});
