import * as copy from '../../core/copy/copy.generated.ts';

const locale = navigator.language;
export const serverNames = { lmStudio: copy.choiceCleanupLmStudio(locale), ollama: copy.choiceCleanupOllama(locale) };

/** "42 s", "12 min" or "3 h 05 min". */
export function durationWords(seconds: number): string {
  if (seconds < 60) return copy.dictationDurationSeconds(locale, { seconds: Math.round(seconds) });
  const minutes = Math.round(seconds / 60);
  if (minutes < 60) return copy.dictationDurationMinutes(locale, { minutes });
  return copy.dictationDurationHours(locale, { hours: Math.floor(minutes / 60), minutes: String(minutes % 60).padStart(2, '0') });
}
