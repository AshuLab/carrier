import { afterEach, beforeEach, expect, test, vi } from 'vitest';
import type { AskMachine } from '../../connection/machine.ts';
import { settled } from '../base/fake.ts';
import { store } from '../base/store.ts';
import type { Calls, CallState } from '../call/call.ts';
import { dictation } from '../dictation/dictation.ts';
import type { Listen } from '../dictation/session.ts';
import { preferencesStore } from '../preferences/preferences.ts';
import { floating } from './floating.ts';

beforeEach(() => void vi.useFakeTimers());
afterEach(() => void vi.useRealTimers());

function setUp() {
  let kept: string | null = null;
  const preferences = preferencesStore({ getItem: () => kept, setItem: (_, value) => void (kept = value) });
  const call = store<Pick<CallState, 'phase'>>({ phase: 'off' });
  let on!: Parameters<Listen>[0];
  const listen: Listen = (told) => ((on = told), { stop: () => {}, cancel: () => {}, model: () => '' });
  const dictated = dictation({ ask: (async () => ({ entries: [] })) as unknown as AskMachine, preferences, copy: () => {}, recognizer: { listen, noModel: () => false, subscribe: () => () => {}, start: () => {} } });
  let isInSight = true;
  let changed = () => {};
  const over = floating({ calls: call as unknown as Calls, dictation: dictated, preferences, sight: { isInSight: () => isInSight, watch: (tell) => void (changed = tell) } });
  return { preferences, call, dictated, over, on: () => on, look: (now: boolean) => ((isInSight = now), changed()), shows: () => over.state().shows };
}

test('a call floats while the page is out of sight, unless the person turned it off or hid it in this call', () => {
  const { preferences, call, over, look, shows } = setUp();
  call.set({ phase: 'listening' });
  expect(shows()).toBeUndefined();
  look(false);
  expect(shows()).toBe('call');
  over.dragged('0.2,top,10');
  expect(over.place(preferences.state())).toEqual({ at: 'bottomRight', spot: '0.2,top,10' });
  over.hideCall();
  expect(shows()).toBeUndefined();
  call.set({ phase: 'off' });
  call.set({ phase: 'calling' });
  expect(shows()).toBe('call');
  preferences.set('call.widget.shown', false);
  expect(shows()).toBeUndefined();
});

test('a dictation in any app floats over a call too, until a moment after its text was copied or its failure is taken away', async () => {
  const { call, dictated, over, on, look, shows } = setUp();
  look(false);
  call.set({ phase: 'listening' });
  dictated.toggleAnywhere();
  expect(shows()).toBe('dictation');
  on().heard(1);
  on().ready();
  on().text({ final: 'hola' });
  dictated.toggleAnywhere();
  on().ended();
  await settled();
  expect([dictated.session!.state().status, shows()]).toEqual(['idle', 'dictation']);
  vi.advanceTimersByTime(4000);
  expect(shows()).toBe('call');

  call.set({ phase: 'off' });
  dictated.toggleAnywhere();
  on().failed(new Error('blocked'));
  vi.advanceTimersByTime(60_000);
  expect(shows()).toBe('dictation');
  over.dismiss();
  expect(shows()).toBeUndefined();
  dictated.dictate({ owner: 'box', text: () => '', caret: () => 0, put: () => {} });
  expect(shows()).toBeUndefined();
});
