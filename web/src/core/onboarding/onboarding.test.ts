import { expect, test, vi } from 'vitest';
import { preferencesStore } from '../../../../src/client/preferences/preferences.ts';
import { onboarding, onboardingSteps, permissionsInTheWay, type Permissions } from './onboarding.ts';

function setUp({ memory = new Map<string, string>(), permissions = {} }: { memory?: Map<string, string>; permissions?: Partial<Permissions> } = {}) {
  const preferences = preferencesStore({ getItem: (key) => memory.get(key) ?? null, setItem: (key, value) => void memory.set(key, value) });
  const checks = { start: vi.fn(), stop: vi.fn(), look: vi.fn(async () => {}) };
  const land = vi.fn();
  const flow = onboarding({ preferences, checks, land, permissions: { look: async () => ({ notifications: 'notAsked' }), ask: async () => {}, ...permissions } });
  flow.start();
  return { memory, checks, flow, land };
}

test('it goes through its steps, ends once and comes back only when it is asked for', () => {
  const { memory, flow, checks, land } = setUp();
  expect(flow.state()).toMatchObject({ showing: true, step: 'welcome' });
  flow.back();
  const seen = onboardingSteps.map(() => [flow.state().step, flow.next()][0]);
  expect(seen).toEqual(onboardingSteps);
  expect(flow.state().step).toBe('permissions');
  flow.back();
  expect(flow.state().step).toBe('look');
  flow.finish();
  expect(checks.stop).toHaveBeenCalledOnce();
  expect(land).toHaveBeenCalledOnce();

  const again = setUp({ memory });
  expect(again.flow.state().showing).toBe(false);
  expect(again.checks.start).not.toHaveBeenCalled();
  again.flow.look();
  expect(again.checks.look).not.toHaveBeenCalled();
  again.flow.show();
  expect(again.flow.state()).toMatchObject({ showing: true, step: 'welcome' });
  expect(again.checks.start).toHaveBeenCalledOnce();
  again.flow.finish();
  expect(again.land).not.toHaveBeenCalled();
});

test('one left half way is shown again', () => {
  const { memory, flow } = setUp();
  flow.next();
  expect(setUp({ memory }).flow.state()).toMatchObject({ showing: true, step: 'welcome' });
});

test('a permission offers what can be done about it here', async () => {
  const look = async () => ({ notifications: 'denied', fullDiskAccess: 'unknown', screenRecording: 'allowed' }) as const;
  const offers = async (permissions: Partial<Permissions>) => {
    const { flow } = setUp({ permissions });
    await vi.waitFor(() => expect(flow.state().permissions).toBeDefined());
    return flow.state().permissions!.map(({ offer }) => offer);
  };
  expect(await offers({ look })).toEqual(['nothing', 'nothing', 'allowed']);
  expect(await offers({ look, openSettings: () => {} })).toEqual(['openSettings', 'openSettings', 'allowed']);
  expect(await offers({})).toEqual(['ask']);
});

test('what the person answers is read again', async () => {
  let is: 'notAsked' | 'allowed' = 'notAsked';
  const { flow } = setUp({ permissions: { look: async () => ({ notifications: is }), ask: async () => (is = 'allowed') } });
  await flow.ask('notifications');
  expect(flow.state().permissions).toEqual([{ name: 'notifications', is: 'allowed', offer: 'allowed' }]);
});

test('a permission is in the way only of what is turned on', () => {
  const rows = (['microphone', 'accessibility', 'notifications', 'fullDiskAccess'] as const).map((name) => ({ name, is: 'denied', offer: 'openSettings' }) as const);
  const inTheWay = (dictates: boolean, anywhere: boolean) => permissionsInTheWay(rows, { 'dictation.enabled': dictates, 'dictation.global': anywhere });
  expect(inTheWay(true, true)).toEqual(['microphone', 'accessibility', 'notifications']);
  expect(inTheWay(true, false)).toEqual(['microphone', 'notifications']);
  expect(inTheWay(false, true)).toEqual(['notifications']);
});
