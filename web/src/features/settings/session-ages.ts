import * as copy from '../../../../src/client/copy/copy.generated.ts';

type Days = number | 'never';

/** What the ages do to a session left alone from `today`, in dates; the year only when it is another one. */
export function agesLine(archive: Days, remove: Days, today: Date, locale: string): string {
  if (archive === 'never') return copy.sessionAgeNever(locale);
  const date = (days: number) => {
    const day = new Date(today.getFullYear(), today.getMonth(), today.getDate() + days);
    return new Intl.DateTimeFormat(locale, { month: 'short', day: 'numeric', ...(day.getFullYear() !== today.getFullYear() && { year: 'numeric' }) }).format(day);
  };
  return remove === 'never' ? copy.sessionAgeArchivedNeverDeleted(locale, { archive: date(archive) }) : copy.sessionAgeArchivedAndDeleted(locale, { archive: date(archive), delete: date(remove) });
}

/** The host's own (`src/sessions/config.ts`): what an age that was never goes back to. */
export const usualAges = { archiveAfterDays: 15, deleteAfterDays: 30, scratchArchiveAfterDays: 3, scratchDeleteAfterDays: 7 };

/** Why an age cannot be saved as it was typed. */
export function ageProblem(typed: string, archived: Days | undefined, locale: string): string | undefined {
  if (/^\d+$/.test(typed.trim()) === false) return copy.sessionAgeMustBeNumber(locale);
  if (Number(typed) < 1) return copy.sessionAgeWholeNumber(locale);
  return typeof archived === 'number' && Number(typed) <= archived ? copy.sessionAgeGreaterThanArchive(locale, { days: archived }) : undefined;
}
