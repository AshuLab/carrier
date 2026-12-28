import { expect, test } from 'vitest';
import { dictation } from '../src/core/dictation/dictation.ts';
import { preferencesStore } from '../../src/client/preferences/preferences.ts';
import { carrier, eventually } from './carrier.fixture.ts';

test('a dictation in the page is cleaned and kept by carrier web, and deleted with its counters left', async () => {
  const { ask } = await carrier();
  let kept: string | null = null;
  const preferences = preferencesStore({ getItem: () => kept, setItem: (_, value) => void (kept = value) });
  let text = '';
  const one = dictation({ ask, preferences, recognizer: { noModel: () => false, subscribe: () => () => {}, start: () => {}, listen: (on) => {
    queueMicrotask(() => {
      on.heard(1);
      on.ready();
      on.text({ final: 'hola mundo' });
      on.ended();
    });
    return { stop: () => {}, cancel: () => {}, model: () => 'voz' };
  } } });
  one.chooseServer('lmStudio');
  expect(await one.cleanupModels()).toEqual(['small']);
  preferences.set('dictation.cleanup.model', 'small');
  preferences.set('dictation.cleanup.enabled', true);
  one.dictate({ owner: 'box', text: () => text, caret: () => text.length, put: (next) => void (text = next) });
  await eventually(() => expect(one.kept.state().value?.entries).toMatchObject([{ text: 'hola mundo', cleaned: 'HOLA MUNDO', cleanupModel: 'small' }]));
  expect(text).toBe('HOLA MUNDO');

  await one.remove(one.kept.state().value!.entries[0]!.id);
  expect(one.kept.state().value).toMatchObject({ entries: [], counts: [{ words: 2, dictations: 1 }] });
  await one.resetStatistics();
  expect(one.kept.state().value?.counts).toEqual([]);
});
