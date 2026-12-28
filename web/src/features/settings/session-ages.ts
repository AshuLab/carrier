import * as copy from '../../core/copy/copy.generated.ts';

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
