import { expect, test } from 'vitest';
import { childOptions, createdOptions, delegationRefusal, levelOf, type Level } from './levels.ts';

const at = (permissionMode: string) => ({ permissionMode });
const harnesses = ['claude', 'codex'] as const;

test('an agent under its parent\'s level stays at its own, and one over it is lowered to the parent\'s', () => {
  expect(childOptions('claude', at('dontAsk'), 2)).toEqual({ options: at('dontAsk'), level: 0, lowered: false });
  for (const harness of harnesses) {
    expect(childOptions(harness, at('plan'), 3)).toEqual({ options: at('plan'), level: 0, lowered: false });
    expect(childOptions(harness, at('acceptEdits'), 3)).toEqual({ options: at('acceptEdits'), level: 2, lowered: false });
    expect(childOptions(harness, at('auto'), 2)).toEqual({ options: at('acceptEdits'), level: 2, lowered: true });
    expect(childOptions(harness, at('free'), 1)).toEqual({ options: at('default'), level: 1, lowered: true });
    for (const own of [at('free'), at('auto'), at('acceptEdits'), at('other'), {}]) expect(levelOf(harness, childOptions(harness, own, 0).options)).toBe(0);
  }
});

test('an agent that sets no permission takes its parent\'s level, and the model and the effort do not count as setting one', () => {
  for (const parent of [0, 1, 2, 3, 4] as Level[]) {
    const step = ['dontAsk', 'default', 'acceptEdits', 'auto', 'free'][parent]!;
    expect(childOptions('claude', {}, parent)).toEqual({ options: at(step), level: parent, lowered: false });
    expect(childOptions('claude', { model: 'opus', effort: 'high' }, parent)).toEqual({ options: { model: 'opus', effort: 'high', ...at(step) }, level: parent, lowered: false });
    expect(childOptions('codex', {}, parent)).toEqual({ options: at(parent === 0 ? 'plan' : step), level: parent, lowered: false });
  }
});

test('delegation is refused only for what the mechanism cannot do: options off the scale, another harness, a Codex app-server that is unknown or older than the floor', () => {
  for (const step of ['dontAsk', 'plan', 'default', 'acceptEdits', 'auto', 'free']) expect(delegationRefusal('claude', at(step)), step).toBeUndefined();
  for (const step of ['plan', 'default', 'acceptEdits', 'auto', 'free']) expect(delegationRefusal('codex', at(step), '0.122.0'), step).toBeUndefined();
  expect(delegationRefusal('claude', at('bypassPermissions'))).toMatch(/off the permission scale/);
  expect(delegationRefusal('codex', at('dontAsk'), '0.130.0')).toMatch(/off the permission scale/);
  expect(delegationRefusal('gemini', {})).toBe('Sessions on Gemini cannot start provider runs');
  expect(delegationRefusal('agy', {})).toBe('Sessions on Antigravity cannot start provider runs');
  expect(delegationRefusal('codex', {})).toMatch(/not known/);
  expect(delegationRefusal('codex', {}, '0.121.9')).toMatch(/older than 0.122.0/);
});

test('a created session takes the higher of the creator\'s level and the agent\'s own, and an own default off the scale gives way', () => {
  expect(createdOptions('claude', at('auto'), 0)).toEqual(at('auto'));
  expect(createdOptions('claude', at('plan'), 3)).toEqual(at('auto'));
  expect(createdOptions('claude', { model: 'opus', ...at('dontAsk') }, 2)).toEqual({ model: 'opus', ...at('acceptEdits') });
  expect(createdOptions('claude', {}, 0)).toEqual(at('default')); // the adapter's default, never free: only the person starts one free
  expect(createdOptions('claude', {}, 4)).toEqual(at('free'));
  expect(createdOptions('claude', at('bypassPermissions'), 1)).toEqual(at('default'));
  expect(createdOptions('codex', at('plan'), 3)).toEqual(at('auto'));
});
