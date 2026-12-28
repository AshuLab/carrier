import { afterEach, beforeEach, expect, test, vi } from 'vitest';
import type { AskMachine } from '../../connection/machine.ts';
import { settled } from '../../../../src/client/base/fake.ts';
import { preferencesStore } from '../../../../src/client/preferences/preferences.ts';
import { dictation } from './dictation.ts';
import { dictationHistory, type DictationEntry } from './history.ts';
import { ANSWER_MS, dictationSession, QUICK_MS, type Dictated, type DictationField, type Listen } from './session.ts';
import { busiest, changeFrom, figures, hoursOfDay, records, timeSaved, type DictationCount } from './statistics.ts';
import { tentativeText, type Range } from './tentative-text.ts';

beforeEach(() => void vi.useFakeTimers({ now: new Date(2026, 11, 25, 12) }));
afterEach(() => void vi.useRealTimers());

function box(text = '', caret = text.length, owner = 'box') {
  const now = { text, caret, tentative: undefined as Range | undefined };
  const field: DictationField = { owner, text: () => now.text, caret: () => now.caret, put: (next, at, tentative) => void Object.assign(now, { text: next, caret: at, tentative }) };
  return { now, field };
}
function engines() {
  const all: { on: Parameters<Listen>[0]; stop: ReturnType<typeof vi.fn>; cancel: ReturnType<typeof vi.fn> }[] = [];
  const listen: Listen = (on) => {
    const one = { on, stop: vi.fn(), cancel: vi.fn(), model: () => 'voz' };
    all.push(one);
    return one;
  };
  return { all, listen };
}
function session() {
  const { all, listen } = engines();
  const ended: Dictated[] = [];
  return { all, ended, session: dictationSession({ listen, onEnd: (dictated) => void ended.push(dictated) }) };
}

test('a partial replaces the one before it at the caret, and what the person writes meanwhile is never written over', () => {
  const writing = tentativeText(4, 'hola fin');
  expect(writing.apply({ firm: 'uno ', tentative: 'dox' }, 'hola fin', 4)).toEqual({ text: 'hola uno dox fin', caret: 12 });
  expect(writing.tentative()).toEqual({ from: 9, to: 12 });
  expect(writing.apply({ final: 'uno dos.' }, '¡hola uno dox fin', 13)).toEqual({ text: '¡hola uno dos. fin', caret: 14 });
  expect(writing.written('¡hola uno dos. fin')).toEqual({ from: 6, to: 14 });
  writing.apply({ firm: '', tentative: 'tres' }, '¡hola uno dos. fin', 14);
  expect(writing.apply({ final: 'tres' }, '¡hola uno dos. trXes fin', 19)).toBeUndefined();
});

test('from the press to the text in the box, with what it took', async () => {
  const { all, ended, session: one } = session();
  const { now, field } = box();
  one.start({ field });
  const { on, stop } = all[0]!;
  expect(one.state()).toMatchObject({ status: 'gettingReady', owner: 'box' });
  on.heard(1);
  on.ready();
  on.text({ firm: 'hola ', tentative: 'mun' });
  expect([one.state().status, now]).toEqual(['listening', { text: 'hola mun', caret: 8, tentative: { from: 5, to: 8 } }]);
  one.stop();
  one.stop();
  expect(stop).toHaveBeenCalledTimes(1);
  expect(one.state()).toMatchObject({ status: 'transcribing', slow: false });
  vi.advanceTimersByTime(QUICK_MS);
  expect(one.state().slow).toBe(true);
  on.text({ final: 'hola mundo' });
  on.ended();
  await settled();
  expect([one.state().status, now.text, now.tentative]).toEqual(['idle', 'hola mundo', undefined]);
  expect(ended).toMatchObject([{ text: 'hola mundo', audio: 1, transcription: QUICK_MS / 1000, ending: 'stopped' }]);
});

test('stopped before the model is ready it waits for it; with nothing heard it ends', () => {
  const { all, ended, session: one } = session();
  one.start({ field: box().field });
  all[0]!.on.heard(1);
  one.stop();
  expect(one.state().status).toBe('gettingReady');
  all[0]!.on.ready();
  expect(one.state().status).toBe('transcribing');
  one.cancel();
  one.start({ field: box().field });
  one.stop();
  expect(one.state().status).toBe('idle');
  expect(ended.map(({ ending }) => ending)).toEqual(['cancelled', 'stopped']);
});

test('a failure keeps what was heard and says why, and a late word is not for the next one', async () => {
  const { all, ended, session: one } = session();
  const first = box();
  one.start({ field: first.field });
  const { on } = all[0]!;
  on.heard(1);
  on.ready();
  on.text({ firm: '', tentative: 'hola' });
  one.stop();
  vi.advanceTimersByTime(ANSWER_MS + 1000);
  expect(one.state()).toMatchObject({ status: 'idle', failure: { owner: 'box', cause: { what: 'answer' } } });
  expect([first.now.text, ended[0]]).toMatchObject(['hola', { text: 'hola', ending: 'failed' }]);

  const second = box();
  one.start({ field: second.field });
  on.text({ final: 'tarde' });
  expect([second.now.text, one.state().failure]).toEqual(['', undefined]);
  vi.advanceTimersByTime(ANSWER_MS);
  expect(one.state().failure?.cause).toMatchObject({ what: 'model' });
});

test('another box stops the first and begins when it ends; leaving a box stops only its own', async () => {
  const { all, session: one } = session();
  one.start({ field: box('', 0, 'a').field });
  all[0]!.on.heard(1);
  all[0]!.on.ready();
  one.start({ field: box('', 0, 'b').field });
  expect(all).toHaveLength(1);
  one.stop('c');
  all[0]!.on.ended();
  await settled();
  expect([all.length, one.state().owner]).toEqual([2, 'b']);
  one.stop('a');
  expect(one.state().status).toBe('gettingReady');
});

test('a cleanup changes what was dictated and nothing else, and one that fails, is left or comes late leaves it as heard', async () => {
  const dictate = async (clean: (text: string) => Promise<string>, meanwhile = (_: ReturnType<typeof session>, __: ReturnType<typeof box>) => {}) => {
    const all = session();
    const place = box('antes después', 5);
    all.session.start({ field: place.field, clean });
    const { on } = all.all[0]!;
    on.heard(1);
    on.ready();
    on.text({ final: 'eh hola' });
    all.session.stop();
    on.ended();
    expect(all.session.state().status).toBe('cleaning');
    meanwhile(all, place);
    await settled();
    return { text: place.now.text, caret: place.now.caret, ended: all.ended, state: all.session.state() };
  };
  expect(await dictate(async () => ' Hola $&. ')).toMatchObject({ text: 'antes Hola $&. después', caret: 14, ended: [{ text: 'eh hola', cleaned: 'Hola $&.', ending: 'stopped' }] });
  expect(await dictate(async () => Promise.reject(new Error('down')))).toMatchObject({ text: 'antes eh hola después', ended: [{ ending: 'stopped' }], state: { failure: { cause: { message: 'down' } } } });
  expect(await dictate(async () => 'x', ({ session: one }) => one.cancel())).toMatchObject({ text: 'antes eh hola después', ended: [{ ending: 'stopped' }] });
  expect((await dictate(async () => 'x', (_, { now }) => void (now.text = 'antes eh Xhola después'))).text).toBe('antes eh Xhola después');
});

test('what is dictated is recorded as the person chose, and cleaned with their model', async () => {
  const asked: [string, unknown][] = [];
  const ask = (async (cmd: string, fields: unknown) => {
    asked.push([cmd, fields]);
    return cmd === 'cleanUp' ? { text: 'Hola.' } : { entries: [], counts: [] };
  }) as unknown as AskMachine;
  let kept: string | null = null;
  const preferences = preferencesStore({ getItem: () => kept, setItem: (_, value) => void (kept = value) });
  expect(dictation({ ask, preferences }).missing()).toBe('noRecognizer');

  const { all, listen } = engines();
  const one = dictation({ ask, preferences, recognizer: { listen, noModel: () => false, subscribe: () => () => {}, start: () => {} } });
  expect(one.missing()).toBeUndefined();
  one.chooseServer('ollama');
  preferences.set('dictation.cleanup.enabled', true);
  preferences.set('dictation.cleanup.model', 'small');
  preferences.set('dictation.history.keepText', false);
  one.dictate(box().field);
  all[0]!.on.heard(1);
  all[0]!.on.ready();
  all[0]!.on.text({ final: 'hola' });
  all[0]!.on.ended();
  await settled();
  expect(asked.map(([cmd]) => cmd)).toEqual(['cleanUp', 'recordDictation', 'dictations']);
  expect(asked[1]![1]).toEqual({ keep: false, dictation: { started: new Date().toISOString(), text: 'hola', cleaned: 'Hola.', cleanupSeconds: 0, cleanupModel: 'small', audio: 1, transcription: 0, model: 'voz', outcome: 'pasted' } });
});

const count = (day: string, hour: number, words: number, more: Partial<DictationCount> = {}): DictationCount => ({ day, hour, model: 'm', dictations: 1, words, seconds: 6, longest: 6, ...more });
const now = new Date(2026, 11, 25, 12, 30);

test('the figures of a range, against the same time before it', () => {
  const counts = [count('2026-12-25', 12, 40), count('2026-12-25', 12, 10, { model: 'other' }), count('2026-12-24', 13, 100), count('2026-12-24', 12, 5), count('2026-12-12', 9, 20)];
  const day = figures(counts, 'day', now);
  expect([day.bars.length, day.total.words, day.before?.words]).toEqual([24, 150, 5]);
  const week = figures(counts, 7, now);
  expect([week.bars.length, week.total, week.before?.words]).toEqual([7, { dictations: 4, words: 155, seconds: 24 }, 20]);
  expect(busiest(week.bars)?.at).toEqual(new Date(2026, 11, 24));
  const all = figures(counts, 'all', now);
  expect([all.bars.length, all.before]).toEqual([14, undefined]);
  expect(figures([], 'all', now).bars).toHaveLength(1);
  expect(hoursOfDay(counts, 7, now).busiest).toBe(12);
  expect(hoursOfDay([], 7, now).busiest).toBeUndefined();
  expect([changeFrom(100, 112), changeFrom(0, 5), timeSaved({ dictations: 1, words: 40, seconds: 20 }, 40), timeSaved({ dictations: 1, words: 1, seconds: 20 }, 40)]).toEqual([12, undefined, 40, 0]);
});

test('the hour that the clocks skip is not counted twice', () => {
  vi.stubEnv('TZ', 'Europe/Madrid');
  try {
    const { bars } = figures([], 'day', new Date(2026, 2, 29, 12, 30));
    expect(new Set(bars.map(({ at }) => at.getTime())).size).toBe(24);
    expect(bars.at(-1)!.at).toEqual(new Date(2026, 2, 29, 12));
  } finally {
    vi.unstubAllEnvs();
  }
});

test('a record is of the first day it was reached, and a day with none ends a streak', () => {
  const counts = [count('2026-12-25', 1, 5), count('2026-12-23', 1, 9), count('2026-12-22', 1, 9, { longest: 60 }), count('2026-12-21', 1, 2)];
  expect(records(counts)).toEqual({ dictations: { value: 1, day: new Date(2026, 11, 21) }, words: { value: 9, day: new Date(2026, 11, 22) }, longest: { value: 60, day: new Date(2026, 11, 22) }, streak: 3 });
  expect(records([])).toEqual({ dictations: undefined, words: undefined, longest: undefined, streak: 0 });
});

test('the history is found by its words and its outcome, by day', () => {
  const entry = (id: string, day: number, more: Partial<DictationEntry> = {}): DictationEntry => ({ id, started: new Date(2026, 11, day, 10).toISOString(), text: 'eh hola', model: 'm', audio: 1, transcription: 0, outcome: 'pasted', hasAudio: false, ...more });
  const entries = [entry('a', 25), entry('b', 25, { outcome: 'failed' }), entry('c', 24, { cleaned: 'Buenas' })];
  expect(dictationHistory(entries, {}).days.map(({ day, entries: own }) => [day, own.length])).toEqual([['2026-12-25', 2], ['2026-12-24', 1]]);
  expect(dictationHistory(entries, { query: ' BUENAS ' })).toMatchObject({ matched: 1, days: [{ day: '2026-12-24' }] });
  expect(dictationHistory(entries, { outcome: 'pasted', limit: 1 })).toMatchObject({ matched: 2, days: [{ entries: [{ id: 'a' }] }] });
});
