import * as copy from '../../../../src/client/copy/copy.generated.ts';
import type { Preferences } from '../../../../src/client/preferences/preferences.ts';

type Chosen = Pick<Preferences, 'display.timeStyle' | 'display.clock'>;
const MINUTE = 60_000;
const HOUR = 60 * MINUTE;
const DAY = 24 * HOUR;

/** The time of day, in the clock the person chose. */
export function clockWords(at: number, { 'display.clock': clock }: Chosen, locale: string): string {
  const cycle = clock === 'system' ? {} : clock === 'h24' ? ({ hour: '2-digit', hourCycle: 'h23' } as const) : ({ hourCycle: 'h12' } as const);
  return new Intl.DateTimeFormat(locale, { hour: 'numeric', minute: '2-digit', ...cycle }).format(at);
}

/** When something was: its age ("5m") or its time, with the day when it was not today, as the person chose in General. */
export function timeWords(at: number, now: number, chosen: Chosen, locale: string): string {
  if (chosen['display.timeStyle'] === 'relative') {
    const age = Math.max(0, now - at);
    if (age < MINUTE) return copy.timeNow(locale);
    if (age < HOUR) return copy.timeMinutes(locale, { count: Math.floor(age / MINUTE) });
    return age < DAY ? copy.timeHours(locale, { count: Math.floor(age / HOUR) }) : copy.timeDays(locale, { count: Math.floor(age / DAY) });
  }
  const time = clockWords(at, chosen, locale);
  const today = new Date(now);
  const isDay = (day: Date) => new Date(at).toDateString() === day.toDateString();
  if (isDay(today)) return time;
  if (isDay(new Date(today.getFullYear(), today.getMonth(), today.getDate() - 1))) return copy.timeYesterday(locale, { time });
  return copy.timeDayAndTime(locale, { day: new Intl.DateTimeFormat(locale, { month: 'short', day: 'numeric' }).format(at), time });
}

/** The same beside other figures: an age says "ago", so it is not read as how long something took. */
export function timeAgoWords(at: number, now: number, chosen: Chosen, locale: string): string {
  const words = timeWords(at, now, chosen, locale);
  return chosen['display.timeStyle'] === 'relative' && now - at >= MINUTE ? copy.timeAgo(locale, { duration: words }) : words;
}

const spans = [['day', 86_400_000], ['hour', 3_600_000], ['minute', 60_000]] as const;
/** How long ago it was, in whole words: "5 minutes ago". */
export function spokenAge(at: number, now: number, locale: string): string {
  const ago = Math.max(0, now - at);
  const [unit, ms] = spans.find(([, span]) => ago >= span) ?? ['second', 1000];
  return new Intl.RelativeTimeFormat(locale).format(-Math.floor(ago / ms), unit);
}
