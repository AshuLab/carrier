import { expect, test } from 'vitest';
import { failureAfter } from './operator.ts';
import { spokenText } from './spoken-text.ts';
import { callLanguage, cuttingIn, isAttention, isMurmur, isStopOrder, isUnfinished, takesTheWord } from './words.ts';

// The cases of the Mac app's tests (`apple/Tests/CarrierCoreTests/Call`).

test('a word of attention, a noise and an order are told from an interruption', () => {
  expect(['Ajá.', 'Sí', 'Ok', 'Uh-huh.'].every(isAttention)).toBe(true);
  expect(['No', 'Sí, pero mandalo a la otra', 'Pará', ''].some(isAttention)).toBe(false);
  expect([isMurmur('Mm.'), isMurmur(''), isMurmur('Sí')]).toEqual([true, true, false]);
  expect(['¡Pará!', 'Stop.', 'Para la sesión de docs, decile que siga', ''].map(isStopOrder)).toEqual([true, true, false, false]);

  const saying = ['Hay dos sesiones trabajando en el release.'];
  expect(['Esperá.', 'Pará', 'No', 'Contame de la otra', 'Wait', 'sí, pero la otra'].filter((heard) => takesTheWord(heard, saying) === false)).toEqual([]);
  expect(['', 'Mm.', 'Ajá, claro', 'Yeah.', 'Tos', 'dos sesiones trabajando', 'sesiones trabajando en el release y'].filter((heard) => takesTheWord(heard, saying))).toEqual([]);
});

test('a first reading is not trusted unless it is a word to cut in, and a sentence left in the middle waits', () => {
  const readings = (heard: string[]) => heard.map(((takes) => (one: string) => takes(one, []))(cuttingIn()));
  expect(readings(['Aha.', 'I had', 'Ajá.'])).toEqual([false, false, false]);
  expect(readings(['Y cuándo', '¿Y cuánto falta?'])).toEqual([false, true]);
  expect(readings(['Esperá'])).toEqual([true]);
  expect(['Decile a la sesión de', 'Mirá el build y', 'Tell it that.'].every(isUnfinished)).toBe(true);
  expect(['Sí', '¿Cómo va?', 'Mandale el mensaje a la sesión del release.', ''].some(isUnfinished)).toBe(false);
  expect([callLanguage('en', 'es-AR'), callLanguage('', 'es-AR'), callLanguage('', 'fr-FR')]).toEqual(['en', 'es', 'en']);
});

test('an answer is said sentence by sentence as it is written, with no code nor marks', () => {
  const take = spokenText();
  const whole = 'Listo. El PR 2194 está en la versión 0.41 ya';
  expect([take('Listo. El PR 21', false), take(whole, false), take(whole, true), take(whole, true)]).toEqual([['Listo.'], [], ['El PR 2194 está en la versión 0.41 ya'], []]);
  const code = spokenText();
  expect(code('Corré esto:\n```sh\nls. foo\n', false)).toEqual(['Corré esto:']);
  expect(code('Corré esto:\n```sh\nls. foo\n```\n- Mirá **el** [PR](https://x.y/z).\n', true)).toEqual(['Mirá el PR.']);
});

test('a failed turn is told once', () => {
  const [asked, error, end] = [{ id: 1, at: 0, kind: 'user' as const, text: 'a' }, { id: 2, at: 0, kind: 'error' as const, text: 'no quota' }, { id: 3, at: 0, kind: 'turn_end' as const, outcome: 'error' as const }];
  expect([failureAfter([asked, error, end], 1), failureAfter([asked, error, end], 2), failureAfter([asked, end], 1), failureAfter([asked, error, end], 3)]).toEqual(['no quota', undefined, '', undefined]);
});
