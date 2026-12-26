// What was heard in a call, read as a person would: the rules of the Mac app's (`CarrierCore/Call/CallTurn.swift`), for Spanish and English.

export const callLanguages = ['es', 'en'] as const;
export type CallLanguage = (typeof callLanguages)[number];
const isCallLanguage = (language: string): language is CallLanguage => callLanguages.some((one) => one === language);

/** The language of a call: the chosen one, or this client's when it is one of them, or English. */
export function callLanguage(saved: string, preferred: string): CallLanguage {
  const own = preferred.slice(0, 2);
  return isCallLanguage(saved) ? saved : isCallLanguage(own) ? own : 'en';
}

const plainWords = (heard: string) => heard.toLowerCase().normalize('NFD').replace(/\p{M}/gu, '').match(/\p{L}+/gu) ?? [];
const setOf = (words: string) => new Set(words.split(' '));
// the first ones are how a recognizer writes "ajá" and "okey, dale" when it takes them for another language
const attention = setOf('ach ja okej okey dalej da aja aha mm mmm mhm hm hmm uh huh ah eh oh um ok okay dale bien claro si ya yes yeah yep right sure');
const murmurs = setOf('mm mmm mhm hm hmm uh huh ah eh oh um');
const cuts = setOf('no pero espera esperar esperame para stop basta escucha escuchame perdon disculpa momento carrier wait but listen sorry hold');
const stops = new Set(['para', 'para para', 'stop', 'basta', 'frena', 'cancela', 'cancelar', 'detente', 'cancel']);
// "si" is not here: without its accent it is also "sí"
const joins = setOf('y o pero que porque de del la el los las un una con en al cuando por and or but that because of the an with if to');

/** Only an order to stop the agent; anything longer is a message. */
export const isStopOrder = (heard: string) => stops.has(plainWords(heard).join(' '));
/** It only says "I am following", which does not take the word from the voice. */
export const isAttention = (heard: string) => plainWords(heard).length > 0 && plainWords(heard).every((word) => attention.has(word));
/** No word at all: what a cough or a chair is written as. */
export const isMurmur = (heard: string) => plainWords(heard).every((word) => murmurs.has(word));
/** It stops in the middle of a sentence: the person is thinking, and the rest is worth a wait. */
export const isUnfinished = (heard: string) => /[?!]$/.test(heard) === false && joins.has(plainWords(heard).at(-1) ?? '');

/** What was heard over the voice takes the word from it: two words that say something, or one used to cut in. A noise is written as nothing or as a lone word, and the voice's own echo as words it is saying. */
export function takesTheWord(heard: string, saying: string[]): boolean {
  if (isStopOrder(heard)) return true;
  const words = plainWords(heard);
  const said = new Set(saying.flatMap(plainWords));
  const own = words.filter((word) => attention.has(word) === false && said.has(word) === false);
  if (own.length === 0 || (words.length > 2 && own.length * 3 < words.length)) return false;
  return words.length >= 2 || cuts.has(words[0]!);
}

/** Follows what is understood of the person while they talk over the voice. Half a second of sound is often written wrong, so it takes two readings in a row that share a word; a word used to cut in is enough by itself. */
export function cuttingIn() {
  let before = new Set<string>();
  return (heard: string, saying: string[]): boolean => {
    const words = plainWords(heard);
    const isSame = words.some((word) => before.has(word));
    before = new Set(words);
    return takesTheWord(heard, saying) && (isStopOrder(heard) || cuts.has(words[0]!) || isSame);
  };
}
