// What was heard in a call, read as a person would: the rules of the Mac app's (`CarrierCore/Call/CallTurn.swift` and `CallWords.swift`).

import type { CallLanguage } from './language.ts';

const plainWords = (heard: string) => heard.toLowerCase().normalize('NFD').replace(/\p{M}/gu, '').match(/\p{L}+/gu) ?? [];
const setOf = (words: string) => new Set(plainWords(words));

const fillers = 'mm mmm mhm hm hmm uh huh ah eh oh um';
const assents = 'ok okay yes yeah yep right sure aha';
type Lists = { attention: string; murmurs: string; cuts: string; joins: string; stops: string[] };
type Words = { attention: Set<string>; murmurs: Set<string>; cuts: Set<string>; joins: Set<string>; stops: Set<string> };
const wordsOf = ({ attention, murmurs, cuts, joins, stops }: Lists): Words => ({
  attention: setOf(attention), murmurs: setOf(murmurs), cuts: setOf(cuts), joins: setOf(joins), stops: new Set(stops.map((order) => plainWords(order).join(' '))),
});
/** With the English words people drop into any language. */
const withEnglish = ({ attention, murmurs, cuts, joins, stops }: Lists) =>
  wordsOf({ attention: `${attention} ${assents} ${fillers}`, murmurs: `${murmurs} ${fillers}`, cuts: `${cuts} stop wait listen sorry hold carrier`, joins, stops: [...stops, 'stop', 'cancel'] });

// people mix the two, and the recognizer takes one for the other
const spanishAndEnglish = wordsOf({
  // the first ones are how a recognizer writes "ajá" and "okey, dale" when it takes them for another language
  attention: `ach ja okej okey dalej da aja dale bien claro si ya ${assents} ${fillers}`,
  murmurs: fillers,
  cuts: 'no pero espera esperar esperame para stop basta escucha escuchame perdon disculpa momento carrier wait but listen sorry hold',
  // "si" is not here: without its accent it is also "sí"
  joins: 'y o pero que porque de del la el los las un una con en al cuando por and or but that because of the an with if to',
  stops: ['para', 'para para', 'stop', 'basta', 'frena', 'cancela', 'cancelar', 'detente', 'cancel'],
});
const portuguese = withEnglish({
  attention: 'sim tá certo isso beleza entendi',
  murmurs: 'hã',
  cuts: 'não mas espera pera para pare escuta desculpa',
  joins: 'e ou mas que porque de um uma com quando para em os',
  stops: ['para', 'pare', 'parar', 'chega', 'cancela'],
});
// "um" is "one"
portuguese.attention.delete('um');
portuguese.murmurs.delete('um');

const lists: Record<CallLanguage, Words> = {
  es: spanishAndEnglish,
  en: spanishAndEnglish,
  fr: withEnglish({
    attention: "oui ouais d'accord super voilà",
    murmurs: 'euh hein',
    cuts: 'non mais attends attendez arrête écoute pardon désolé moment',
    joins: 'et ou mais que parce de du la le les un une avec dans quand pour',
    stops: ['arrête', 'arrête toi', 'annule'],
  }),
  de: withEnglish({
    attention: 'ja genau gut klar stimmt achso',
    murmurs: 'äh ähm',
    cuts: 'nein aber warte warten stopp halt entschuldigung moment',
    joins: 'und oder aber dass weil eine mit wenn',
    stops: ['stopp', 'halt', 'hör auf', 'abbrechen'],
  }),
  it: withEnglish({
    attention: 'sì certo esatto bene va capito',
    murmurs: 'ehm',
    cuts: 'no ma aspetta fermo ferma senti ascolta scusa momento',
    joins: 'e o ma che perché di del il lo la le gli un uno una con quando per',
    stops: ['ferma', 'fermati', 'basta', 'annulla'],
  }),
  pt: portuguese,
  ru: withEnglish({
    attention: 'да ага угу хорошо ладно понятно ясно так',
    murmurs: 'э эм мм хм',
    cuts: 'нет но подожди погоди стой стоп слушай извини',
    joins: 'и или но что потому в на с если когда чтобы для',
    stops: ['стоп', 'стой', 'хватит', 'отмена'],
  }),
};

/** Only an order to stop the agent; anything longer is a message. */
export const isStopOrder = (heard: string, language: CallLanguage) => lists[language].stops.has(plainWords(heard).join(' '));
/** It only says "I am following", which does not take the word from the voice. */
export const isAttention = (heard: string, language: CallLanguage) => plainWords(heard).length > 0 && plainWords(heard).every((word) => lists[language].attention.has(word));
/** No word at all: what a cough or a chair is written as. */
export const isMurmur = (heard: string, language: CallLanguage) => plainWords(heard).every((word) => lists[language].murmurs.has(word));
/** It stops in the middle of a sentence: the person is thinking, and the rest is worth a wait. */
export const isUnfinished = (heard: string, language: CallLanguage) => /[?!]$/.test(heard) === false && lists[language].joins.has(plainWords(heard).at(-1) ?? '');

/** What was heard over the voice takes the word from it: two words that say something, or one used to cut in. A noise is written as nothing or as a lone word, and the voice's own echo as words it is saying. */
export function takesTheWord(heard: string, saying: string[], language: CallLanguage): boolean {
  if (isStopOrder(heard, language)) return true;
  const { attention, cuts } = lists[language];
  const words = plainWords(heard);
  const said = new Set(saying.flatMap(plainWords));
  const own = words.filter((word) => attention.has(word) === false && said.has(word) === false);
  if (own.length === 0 || (words.length > 2 && own.length * 3 < words.length)) return false;
  return words.length >= 2 || cuts.has(words[0]!);
}

/** Follows what is understood of the person while they talk over the voice. Half a second of sound is often written wrong, so it takes two readings in a row that share a word; a word used to cut in is enough by itself. */
export function cuttingIn(language: CallLanguage) {
  let before = new Set<string>();
  return (heard: string, saying: string[]): boolean => {
    const words = plainWords(heard);
    const isSame = words.some((word) => before.has(word));
    before = new Set(words);
    return takesTheWord(heard, saying, language) && (isStopOrder(heard, language) || lists[language].cuts.has(words[0]!) || isSame);
  };
}
