import { expect, test } from 'vitest';
import { commandOf, knowsUpdate, type Account } from './account-words.ts';

test('an account is signed in with its own program and folder', () => {
  expect(commandOf({ harness: 'claude' }, 'signIn')).toBe('claude auth login');
  expect(commandOf({ harness: 'codex', command: "/my apps/it's/codex", configDir: '/me/.codex-work' }, 'signIn')).toBe("CODEX_HOME=/me/.codex-work '/my apps/it'\\''s/codex' login");
  expect(commandOf({ harness: 'agy', command: '/opt/agy' }, 'update')).toBe('/opt/agy update');
});

test('an agent that only chats has its own words to sign in and to update', () => {
  const line = (harness: Account['harness'], command?: string) => commandOf({ harness, command }, 'signIn');
  expect([line('opencode'), line('goose'), line('qwen'), line('grok', '/opt/grok'), line('pi-acp', '/opt/pi-acp'), line('devin')]).toEqual(['opencode auth login', 'goose configure', 'qwen', '/opt/grok login', 'pi', 'devin']);
  expect(commandOf({ harness: 'opencode' }, 'update')).toBe('opencode upgrade');
  expect([knowsUpdate('qwen'), knowsUpdate('grok')]).toEqual([true, false]);
});
