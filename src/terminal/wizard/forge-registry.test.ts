import { join } from 'node:path';
import { writeFileSync } from 'node:fs';
import { expect, test } from 'vitest';
import { forgeAgentsOf, readForgeAgents } from './forge-registry.ts';
import { useTempDir } from './testing.ts';

const dir = useTempDir();

test('the Forge registry yields names and labels, and nothing when there is none', () => {
  const file = join(dir, 'agents.json');
  writeFileSync(file, JSON.stringify({ agents: [{ name: 'a', label: 'A', privateKeyPath: '/secret' }, { name: 'b' }, { nope: 1 }] }));
  expect(readForgeAgents(file)).toEqual([{ name: 'a', label: 'A' }, { name: 'b' }]);
  expect(readForgeAgents(join(dir, 'missing.json'))).toEqual([]);
  writeFileSync(file, '{');
  expect(() => readForgeAgents(file)).toThrow();
});

test('forgeAgentsOf keeps the name, the label and a numeric app id, and never any other field; it says none, found or unreadable', () => {
  const file = join(dir, 'agents.json');
  writeFileSync(file, JSON.stringify({ agents: [{ name: 'a', appId: 1234, privateKeyPath: '/secret', clientSecret: 'x' }, { name: 'b', appId: '12 34' }, { name: 'c', appId: '1'.repeat(13) }] }));
  expect(forgeAgentsOf(file)).toEqual({ agents: [{ name: 'a', appId: '1234' }, { name: 'b' }, { name: 'c' }], registry: 'found' });
  expect(forgeAgentsOf(join(dir, 'missing.json'))).toEqual({ agents: [], registry: 'none' });
  writeFileSync(file, '{ "agents": [secret-token');
  expect(forgeAgentsOf(file)).toEqual({ agents: [], registry: 'unreadable' });
  writeFileSync(file, JSON.stringify({ agents: [{ name: 'a', pad: 'x'.repeat(1024 * 1024) }] }));
  expect(forgeAgentsOf(file)).toEqual({ agents: [], registry: 'unreadable' });
});
