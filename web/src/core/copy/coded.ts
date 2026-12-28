import type { TextParams } from '../../connection/protocol.ts';
import { languageOf } from './copy.generated.ts';
import { texts } from './texts.generated.ts';

/** What a person reads for words that came with a code: the copy of the code, or the words, in English, with no code, with one this page does not know or whose params are not the ones it takes. */
export function codedWords(locale: string, words: string, code: string | null | undefined, params: TextParams | null | undefined = {}): string {
  const text = code && Object.hasOwn(texts, code) ? texts[code] : undefined;
  if (text === undefined) return words;
  const branch = text.select === undefined ? '' : String(params?.[text.select]);
  const variant = Object.hasOwn(text.variants, branch) ? text.variants[branch] : text.variants.other;
  if (variant === undefined || Object.entries(variant.takes).some(([name, kind]) => typeof params?.[name] !== kind)) return words;
  return variant[languageOf(locale)](locale, params);
}
