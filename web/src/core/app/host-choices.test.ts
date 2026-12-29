import { expect, test } from 'vitest';
import { preferencesStore } from '../../../../src/client/preferences/preferences.ts';
import { hostColors, setHostColor } from './host-choices.ts';

test('the color of a host is kept as the other apps keep it, and leaves with its host', () => {
  const kept = new Map<string, string>();
  const preferences = preferencesStore({ getItem: (key) => kept.get(key) ?? null, setItem: (key, value) => void kept.set(key, value) });
  const text = () => preferences.state()['sidebar.hostColors'];
  const hosts = [{ id: 'local' }, { id: 'b' }];
  setHostColor(preferences, hosts, 'local', 'lime');
  setHostColor(preferences, hosts, 'b', 'red');
  expect(text()).toBe('b=red,local=lime');
  expect(hostColors(text()).get('local')).toBe('lime');
  setHostColor(preferences, [{ id: 'local' }], 'local', 'blue');
  expect(text()).toBe('local=blue');
  setHostColor(preferences, hosts, 'local', undefined);
  expect(text()).toBe('');
});
