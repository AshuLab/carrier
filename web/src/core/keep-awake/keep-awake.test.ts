import { afterEach, beforeEach, expect, test, vi } from 'vitest';
import { preferencesStore, type Preferences } from '../../../../src/client/preferences/preferences.ts';
import { keepAwake } from './keep-awake.ts';
import { decideAwake, holds, type Power } from './rules.ts';
import { lengthWords, remainingWords, statusWords, toggleWords } from './words.ts';

const minute = 60_000;
beforeEach(() => void vi.useFakeTimers({ now: 1_000_000 }));
afterEach(() => void vi.useRealTimers());

function setUp(chosen: Partial<Preferences> = {}) {
  const memory = new Map<string, string>();
  const preferences = preferencesStore({ getItem: (key) => memory.get(key) ?? null, setItem: (key, value) => void memory.set(key, value) });
  for (const [name, value] of Object.entries(chosen)) preferences.set(name as 'awake.agents', value as boolean);
  const [hold, notify] = [vi.fn(), vi.fn()];
  const awake = keepAwake({ preferences, hold, notify, locale: 'es' });
  return { preferences, hold, notify, awake, last: () => hold.mock.lastCall?.[0] };
}

test('the battery forbids it only when it is the one that powers the machine', () => {
  const { preferences } = setUp();
  const decide = (battery: Preferences['awake.battery'], power: Power) => decideAwake({ now: 0, byHand: { minutes: 0 }, preferences: { ...preferences.state(), 'awake.battery': battery }, working: false, power });
  expect(decide('below20', { onBattery: true, percent: 15 }).blocked).toEqual({ by: 'low', percent: 15 });
  expect(holds(decide('below20', { onBattery: true, percent: 20 }))).toBe(true);
  expect(holds(decide('below20', { onBattery: true }))).toBe(true);
  expect(holds(decide('below20', { onBattery: false, percent: 15 }))).toBe(true);
  expect(holds(decide('never', { onBattery: true, percent: 1 }))).toBe(true);
  expect(decide('pluggedIn', { onBattery: true, percent: 90 }).blocked).toEqual({ by: 'unplugged' });
});

test('one asked for by hand holds for its time, and its end is told', () => {
  const { awake, last, notify } = setUp({ 'awake.screen': true });
  awake.toggle();
  expect(last()).toEqual({ system: true, screen: true });
  vi.advanceTimersByTime(59 * minute);
  expect(last().system).toBe(true);
  vi.advanceTimersByTime(minute);
  expect(last()).toEqual({ system: false, screen: false });
  expect(notify).toHaveBeenCalledExactlyOnceWith({ title: 'Mantener despierto terminó', body: 'Tu Mac puede volver a dormirse.' });
});

test('one the person stops says nothing', () => {
  const { awake, last, notify } = setUp();
  awake.start(0);
  vi.advanceTimersByTime(24 * 60 * minute);
  expect(last().system).toBe(true);
  awake.toggle();
  expect(last().system).toBe(false);
  expect(notify).not.toHaveBeenCalled();
});

test('the agents hold it only when the person chose so, and for a while after they end', () => {
  const { awake, last, notify, preferences, hold } = setUp();
  awake.setWorking(true);
  expect(hold).not.toHaveBeenCalled();
  preferences.set('awake.agents', true);
  expect(last().system).toBe(true);
  vi.advanceTimersByTime(60 * minute);
  awake.setWorking(false);
  vi.advanceTimersByTime(4 * minute);
  expect(last().system).toBe(true);
  vi.advanceTimersByTime(minute);
  expect(last().system).toBe(false);
  expect(notify).not.toHaveBeenCalled();
});

test('a low battery pauses it, says so, and it goes on once plugged in', () => {
  const { awake, last, notify } = setUp();
  awake.start(0);
  awake.setPower({ onBattery: true, percent: 9 });
  expect(last().system).toBe(false);
  expect(notify.mock.lastCall![0].title).toBe('Mantener despierto en pausa');
  awake.start(30);
  expect(notify.mock.lastCall![0].title).toBe('Mantener despierto está esperando');
  awake.setPower({ onBattery: false, percent: 9 });
  expect(last().system).toBe(true);
});

test('the words are the Mac app\'s', () => {
  const { preferences } = setUp();
  const chosen = preferences.state();
  expect([30, 60, 120, 300, 0].map((minutes) => lengthWords(minutes, 'en'))).toEqual(['30 min', '1 hour', '2 hours', '5 hours', 'Until I turn it off']);
  expect([4320_000, 7200_000, 10_000, 0].map((left) => remainingWords(left, 'es'))).toEqual(['1 h 12 min', '2 h', '1 min', 'menos de 1 min']);
  expect(statusWords({}, chosen, 0, 'es')).toBe('Apagado');
  expect(statusWords({ reason: { by: 'hand', until: 1200_000 } }, chosen, 0, 'es')).toBe('Despierto · quedan 20 min');
  expect(statusWords({ reason: { by: 'agents' }, blocked: { by: 'low', percent: 18 } }, chosen, 0, 'es')).toBe('En pausa: batería al 18 %');
  expect(toggleWords({}, chosen, 'en')).toBe('Keep awake for 1 hour');
  expect(toggleWords({ reason: { by: 'hand' } }, chosen, 'en')).toBe('Stop keeping awake');
});
