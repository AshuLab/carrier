import * as copy from '../../../../src/client/copy/copy.generated.ts';

const locale = navigator.language;
const HOUR = 60 * 60_000;

/** When a repository was last pushed to; empty for one that never was. */
export function pushedWords(iso: string | null, now: number): string {
  if (iso === null) return '';
  const hours = Math.floor(Math.max(0, now - Date.parse(iso)) / HOUR);
  const days = Math.floor(hours / 24);
  if (hours < 1) return copy.projectsPushedNow(locale);
  if (days < 1) return copy.projectsPushedHours(locale, { count: hours });
  if (days === 1) return copy.projectsPushedYesterday(locale);
  if (days < 14) return copy.projectsPushedDays(locale, { count: days });
  if (days < 60) return copy.projectsPushedWeeks(locale, { count: Math.floor(days / 7) });
  if (days < 365) return copy.projectsPushedMonths(locale, { count: Math.floor(days / 30) });
  const [years, months] = [Math.floor(days / 365), Math.min(11, Math.floor((days % 365) / 30))];
  return months > 0 ? copy.projectsPushedYearsMonths(locale, { years, months }) : copy.projectsPushedYears(locale, { years });
}
