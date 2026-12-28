import * as copy from '../../../src/client/copy/copy.generated.ts';

const locale = navigator.language;
/** Today, Yesterday, or the day, with its year when it is not this one. */
export function dayWords(day: Date, now = new Date()): string {
  if (day.toDateString() === now.toDateString()) return copy.dictationDayToday(locale);
  if (day.toDateString() === new Date(now.getFullYear(), now.getMonth(), now.getDate() - 1).toDateString()) return copy.dictationDayYesterday(locale);
  const words = new Intl.DateTimeFormat(locale, { weekday: 'long', month: 'long', day: 'numeric', ...(day.getFullYear() !== now.getFullYear() && { year: 'numeric' }) }).format(day);
  return words.charAt(0).toLocaleUpperCase(locale) + words.slice(1);
}
