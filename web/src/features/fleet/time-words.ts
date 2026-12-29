import * as copy from '../../../../src/client/copy/copy.generated.ts';
import type { ActiveEpic } from '../../core/fleet/epics/rows.ts';
import { dayOf, goesOnWords as goesOn, type Times } from '../../core/fleet/epics/words.ts';
import { clockWords, timeAgoWords } from '../../core/preferences/time.ts';

const locale = navigator.language;
export type { Times };

export const agoWords = (at: number | null | undefined, { now, chosen }: Times) => (at == null ? copy.epicsAgoUnknown(locale) : timeAgoWords(at, now, chosen, locale));

/** English tells its ordinals apart by the last digits. */
function ordinal(place: number): { kind: 'one' | 'two' | 'few' | 'other'; place: string } {
  const isTeen = place % 100 >= 11 && place % 100 <= 13;
  return { kind: (isTeen ? undefined : ({ 1: 'one', 2: 'two', 3: 'few' } as const)[place % 10]) ?? 'other', place: String(place) };
}
/** "2nd in queue". */
export const queuePlaceWords = (place: number) => copy.epicsQueuePlace(locale, ordinal(place));
/** "2nd". */
export const placeWords = (place: number) => copy.sidebarQueuePlace(locale, ordinal(place));

/** "18:40", "tomorrow at 09:00". */
export const untilWords = (at: number, { now, chosen }: Times) => copy.epicsQuotaUntil(locale, { ...dayOf(locale, at, now), time: clockWords(at, chosen, locale) });

export const goesOnWords = (epic: ActiveEpic, times: Times) => goesOn(locale, epic, times);
