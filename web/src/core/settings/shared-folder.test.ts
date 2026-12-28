import { expect, test } from 'vitest';
import { accountWithFolder } from './shared-folder.ts';

test('an account shares its sign-in with the one of the same tool that has its folder, however it is written', () => {
  const accounts = [{ name: 'claude', harness: 'claude', displayName: 'Mine' }, { name: 'work', harness: 'claude', configDir: '~/work/' }, { name: 'codex', harness: 'codex', configDir: '~/work' }];
  const other = (folder: string, name?: string) => accountWithFolder(accounts, { name, harness: 'claude' }, folder, '/Users/me');
  expect(['~/.claude', '/Users/me/.claude/', '.claude', '~/work', '/elsewhere', ' '].map((folder) => other(folder))).toEqual(['Mine', 'Mine', 'Mine', 'work', undefined, undefined]);
  expect(other('~/work', 'work')).toBeUndefined();
});
