import { sizeWords } from '../../../../src/client/audio/size.ts';

const locale = navigator.language;
const names = new Intl.DisplayNames(locale, { type: 'language' });
export const languageName = (code: string) => {
  const name = names.of(code) ?? code;
  return name.charAt(0).toLocaleUpperCase(locale) + name.slice(1);
};
/** A size on the disk, in this client's language. */
export const megabytes = (bytes: number) => sizeWords(bytes, locale);
