import * as copy from '../../../../src/client/copy/copy.generated.ts';
import { clockWords } from '../preferences/time.ts';
import type { Preferences } from '../../../../src/client/preferences/preferences.ts';

const numbers = (version: string) => (/^v?\d+(\.\d+)*$/.test(version) ? version.replace('v', '').split('.').map(Number) : undefined);
/** How the version of the server stands against this app's: over zero when it is newer. None when one of them cannot be read. */
function compared(server: string, app: string): number | undefined {
  const [one, other] = [numbers(server), numbers(app)];
  if (one === undefined || other === undefined) return undefined;
  return Array.from({ length: Math.max(one.length, other.length) }, (_, at) => (one[at] ?? 0) - (other[at] ?? 0)).find((left) => left !== 0) ?? 0;
}

export function versionWords(server: string, app: string, locale: string): string {
  const stands = compared(server, app) ?? 0;
  return (stands < 0 ? copy.serverVersionOlder : stands > 0 ? copy.serverVersionNewer : copy.serverVersionOnly)(locale, { version: server });
}

/** "Running for 2d 3h, since Dec 26 9:05 AM": the two biggest units of how long. */
export function uptimeWords(startedAt: number, now: number, chosen: Pick<Preferences, 'display.timeStyle' | 'display.clock'>, locale: string): string {
  const minutes = Math.max(0, Math.floor((now - startedAt) / 60_000));
  const parts = ([['day', Math.floor(minutes / 1440)], ['hour', Math.floor(minutes / 60) % 24], ['minute', minutes % 60]] as const).filter(([, amount]) => amount > 0).slice(0, 2);
  const duration = parts.length === 0 ? copy.serverUptimeJustNow(locale) : parts.map(([unit, amount]) => new Intl.NumberFormat(locale, { style: 'unit', unit, unitDisplay: 'narrow' }).format(amount)).join(' ');
  const time = clockWords(startedAt, chosen, locale);
  const isToday = new Date(startedAt).toDateString() === new Date(now).toDateString();
  return copy.serverUptime(locale, { duration, time: isToday ? time : copy.timeDayAndTime(locale, { day: new Intl.DateTimeFormat(locale, { month: 'short', day: 'numeric' }).format(startedAt), time }) });
}
