import * as copy from '../../../../src/client/copy/copy.generated.ts';
import { busiest, changeFrom, timeSaved, type figures } from '../../core/dictation/statistics.ts';

const locale = navigator.language;
export const serverNames = { lmStudio: copy.choiceCleanupLmStudio(locale), ollama: copy.choiceCleanupOllama(locale) };

/** "42 s", "12 min" or "3 h 05 min". */
export function durationWords(seconds: number): string {
  if (seconds < 60) return copy.dictationDurationSeconds(locale, { seconds: Math.round(seconds) });
  const minutes = Math.round(seconds / 60);
  if (minutes < 60) return copy.dictationDurationMinutes(locale, { minutes });
  return copy.dictationDurationHours(locale, { hours: Math.floor(minutes / 60), minutes: String(minutes % 60).padStart(2, '0') });
}

export const weekday = (length: 'short' | 'long', day: Date) => new Intl.DateTimeFormat(locale, { weekday: length }).format(day);

/** The last 7 days against the 7 before, in a sentence. */
export function weekWords({ total, before, bars }: ReturnType<typeof figures>, pace: number): string {
  if (total.dictations === 0) return before?.dictations ? copy.dictationWeekNoneAgainst(locale, { before: before.dictations }) : copy.dictationWeekNone(locale);
  const percent = changeFrom(before?.words, total.words);
  const change = percent === undefined ? 'nothingBefore' : percent === 0 ? 'same' : percent > 0 ? 'more' : 'less';
  const sentence = copy.dictationWeekSummary(locale, { change, words: total.words, dictations: total.dictations, percent: Math.abs(percent ?? 0) });
  const day = busiest(bars);
  if (day === undefined) return sentence;
  const saved = timeSaved(total, pace);
  const name = weekday('long', day.at);
  return `${sentence} ${saved > 0 ? copy.dictationWeekBusiestSaved(locale, { weekday: name, saved: durationWords(saved) }) : copy.dictationWeekBusiest(locale, { weekday: name })}`;
}
