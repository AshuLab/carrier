import type { MachineReplies } from '../../../../src/client/connection/protocol.ts';

// The figures of what was dictated, from its counters, which are of a day and an hour of the person's.

export type DictationCount = MachineReplies['dictations']['counts'][number];
/** The last 24 hours, the last days with today, or everything. */
export type StatisticsRange = 'day' | 7 | 30 | 90 | 'all';
export type Totals = { dictations: number; words: number; seconds: number };
export type Bar = Totals & { at: Date };

const two = (number: number) => String(number).padStart(2, '0');
export const dayKey = (at: Date) => `${at.getFullYear()}-${two(at.getMonth() + 1)}-${two(at.getDate())}`;
const dayOf = (key: string) => new Date(`${key}T00:00:00`);
const daysBefore = (at: Date, days: number) => new Date(at.getFullYear(), at.getMonth(), at.getDate() - days);
const hourKey = (at: Date) => `${dayKey(at)} ${at.getHours()}`;

function totalsBy(counts: DictationCount[], keyOf: (count: DictationCount) => string): Map<string, Totals> {
  const all = new Map<string, Totals>();
  for (const count of counts) all.set(keyOf(count), sum([all.get(keyOf(count)) ?? nothing, count]));
  return all;
}
const nothing: Totals = { dictations: 0, words: 0, seconds: 0 };
const sum = (all: Totals[]): Totals => all.reduce((one, { dictations, words, seconds }) => ({ dictations: one.dictations + dictations, words: one.words + words, seconds: one.seconds + seconds }), nothing);

/** The hours or the days of a range, the oldest first, and the same number before them. */
function placesOf(range: StatisticsRange, counts: DictationCount[], now: Date): { now: Date[]; before?: Date[] } {
  const hour = (back: number) => new Date(now.getTime() - now.getMinutes() * 60_000 - back * 3_600_000); // by elapsed time: a clock that changes would repeat one
  const back = (from: number, count: number, at: (index: number) => Date) => Array.from({ length: count }, (_, index) => at(from + count - 1 - index));
  if (range === 'day') return { now: back(0, 24, hour), before: back(24, 24, hour) };
  const day = (index: number) => daysBefore(now, index);
  if (range !== 'all') return { now: back(0, range, day), before: back(range, range, day) };
  const first = counts.map((count) => count.day).sort()[0] ?? dayKey(now);
  return { now: back(0, Math.max(1, Math.round((daysBefore(now, 0).getTime() - dayOf(first).getTime()) / 86_400_000) + 1), day) };
}

/** What was dictated in a range, a bar for each day of it (or hour), and the total of the same time before it, which everything has not. */
export function figures(counts: DictationCount[], range: StatisticsRange, now: Date): { total: Totals; before?: Totals; bars: Bar[] } {
  const keyOf = range === 'day' ? hourKey : dayKey;
  const all = totalsBy(counts, ({ day, hour }) => (range === 'day' ? `${day} ${hour}` : day));
  const places = placesOf(range, counts, now);
  const read = (at: Date) => all.get(keyOf(at)) ?? nothing;
  const bars = places.now.map((at) => ({ at, ...read(at) }));
  return { total: sum(bars), bars, ...(places.before && { before: sum(places.before.map(read)) }) };
}

/** The dictations of each hour of the day in a range, and the hour with the most, the earliest of two. */
export function hoursOfDay(counts: DictationCount[], range: StatisticsRange, now: Date): { dictations: number[]; busiest?: number } {
  const keys = new Set(placesOf(range, counts, now).now.map(range === 'day' ? hourKey : dayKey));
  const inside = totalsBy(counts.filter(({ day, hour }) => keys.has(range === 'day' ? `${day} ${hour}` : day)), ({ hour }) => String(hour));
  const dictations = Array.from({ length: 24 }, (_, hour) => inside.get(String(hour))?.dictations ?? 0);
  const most = Math.max(...dictations);
  return { dictations, ...(most > 0 && { busiest: dictations.indexOf(most) }) };
}

/** The bar with the most words, the earliest of two. */
export const busiest = (bars: Bar[]): Bar | undefined => bars.reduce<Bar | undefined>((most, bar) => (bar.words > (most?.words ?? 0) ? bar : most), undefined);
/** In percent; undefined with nothing before to compare with. */
export const changeFrom = (before: number | undefined, now: number) => (before === undefined || before <= 0 ? undefined : Math.round(((now - before) / before) * 100));
/** The seconds that typing the words would have taken over saying them. */
export const timeSaved = ({ words, seconds }: Totals, wordsPerMinute: number) => (wordsPerMinute > 0 ? Math.max(0, (words / wordsPerMinute) * 60 - seconds) : 0);

export type Best = { value: number; day: Date };
/** The best of all the counters, each with the first day it was reached, and the most days in a row. */
export function records(counts: DictationCount[]): { dictations?: Best; words?: Best; longest?: Best; streak: number } {
  const days = [...totalsBy(counts, ({ day }) => day)].sort(([a], [b]) => (a < b ? -1 : 1)).filter(([, { dictations }]) => dictations > 0);
  const longest = (day: string) => Math.max(...counts.filter((count) => count.day === day).map((count) => count.longest));
  const best = (valueOf: (day: string, totals: Totals) => number) =>
    days.reduce<Best | undefined>((most, [day, totals]) => (valueOf(day, totals) > (most?.value ?? 0) ? { value: valueOf(day, totals), day: dayOf(day) } : most), undefined);
  let [streak, run, previous] = [0, 0, ''];
  for (const [day] of days) {
    run = dayKey(daysBefore(dayOf(day), 1)) === previous ? run + 1 : 1;
    [streak, previous] = [Math.max(streak, run), day];
  }
  return { dictations: best((_, totals) => totals.dictations), words: best((_, totals) => totals.words), longest: best(longest), streak };
}
