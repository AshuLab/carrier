import { afterEach, beforeEach, expect, test, vi } from 'vitest';
import type { DesktopUpdate } from '../../platform/desktop-bridge.ts';
import { store } from '../../../../src/client/base/store.ts';
import { preferencesStore } from '../../../../src/client/preferences/preferences.ts';
import { isOldEnough, updatesStore, updateWords } from './updates.ts';

beforeEach(() => void vi.useFakeTimers({ now: Date.parse('2026-12-20T00:00:00Z') }));
afterEach(() => void vi.useRealTimers());

async function open(chosen: Partial<Record<'updates.check' | 'updates.install', boolean> & { 'updates.delayDays': number }> = {}) {
  const kept = new Map<string, string>();
  const preferences = preferencesStore({ getItem: (key: string) => kept.get(key) ?? null, setItem: (key: string, value: string) => void kept.set(key, value), removeItem: (key: string) => void kept.delete(key) } as Storage);
  for (const [name, value] of Object.entries(chosen)) preferences.set(name as 'updates.check', value as boolean);
  const steps: string[] = [];
  const app = store<{ update: DesktopUpdate }>({ update: { is: 'none' } });
  let picked = (_id: string) => {};
  const updates = (await updatesStore({
    preferences,
    bridge: { ask: (async () => app.state().update) as never, send: (command) => void (command.do === 'update' && steps.push(command.step)), onPick: (listener) => void (picked = listener) },
  }))!;
  const says = async (update: DesktopUpdate) => {
    app.set({ update });
    picked('update');
    await vi.advanceTimersByTimeAsync(0);
  };
  return { updates, steps, says };
}
const found: DesktopUpdate = { is: 'available', version: '1.2.3', date: '2026-12-19T00:00:00Z', checkedAt: 5 };

test('it looks when it opens and each hour, until something is on its way', async () => {
  const { updates, steps, says } = await open();
  await vi.advanceTimersByTimeAsync(3_600_000);
  expect(steps).toEqual(['check', 'check']);
  await says(found);
  expect(updates.state()).toMatchObject({ phase: found, checkedAt: 5, isUnchecked: false });
  updates.press();
  await says({ is: 'downloading', version: '1.2.3', percent: 4 });
  await vi.advanceTimersByTimeAsync(3_600_000);
  updates.press();
  await says({ is: 'ready', version: '1.2.3' });
  updates.press();
  expect(steps).toEqual(['check', 'check', 'download', 'install']);
  updates.stop();
});

test('with the looks turned off only the person looks, and a look that fails is said', async () => {
  const { updates, steps, says } = await open({ 'updates.check': false });
  await vi.advanceTimersByTimeAsync(7_200_000);
  expect(steps).toEqual([]);
  updates.checkNow();
  await says({ is: 'none', checkedAt: 9, isUnchecked: true });
  expect(steps).toEqual(['check']);
  expect(updates.state()).toEqual({ phase: { is: 'none', checkedAt: 9, isUnchecked: true }, checkedAt: 9, isUnchecked: true, isChecking: false });
  updates.stop();
});

test('a release younger than the delay is held back, and is not downloaded, unless the person looked', async () => {
  const { updates, steps, says } = await open({ 'updates.delayDays': 3, 'updates.install': true });
  await says(found);
  expect(updates.state()).toMatchObject({ phase: { is: 'none' }, held: '1.2.3' });
  updates.checkNow();
  expect(updates.state().isChecking).toBe(true);
  await says(found);
  expect(updates.state()).toEqual({ phase: found, checkedAt: 5, isUnchecked: false, isChecking: false, held: undefined });
  expect(steps).toEqual(['check', 'check', 'download']);
  updates.stop();
  expect([isOldEnough('2026-12-17T00:00:00Z', 3, Date.now()), isOldEnough(undefined, 3, Date.now()), isOldEnough('2026-12-19T00:00:00Z', 5, Date.now())]).toEqual([true, true, true]);
});

test('one the person puts in place is never downloaded by itself', async () => {
  const { updates, steps, says } = await open({ 'updates.install': true });
  await says({ ...found, isByHand: true });
  expect(steps).toEqual(['check']);
  updates.press();
  expect(steps).toEqual(['check', 'download']);
  expect(updateWords(updates.state().phase, 'en')?.button).toBe('Download');
  updates.stop();
});

test('each step has its words, and nothing new has none', () => {
  expect(updateWords({ is: 'none' }, 'en')).toBeUndefined();
  expect(updateWords({ is: 'downloading', version: '1.2.3', percent: 40 }, 'en')).toEqual({ says: 'Downloading Carrier 1.2.3, 40%', button: 'Update', isWorking: true });
  expect(updateWords({ is: 'failed', version: '1.2.3' }, 'es')?.isWorking).toBe(false);
});

test('an app that does not update itself has none of this', async () => {
  const { updates } = { updates: await updatesStore({ preferences: undefined as never, bridge: { ask: (async () => undefined) as never, send: () => {}, onPick: () => {} } }) };
  expect(updates).toBeUndefined();
});
