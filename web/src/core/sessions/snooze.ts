import { pendingWork } from '../../../../src/client/sessions/activity.ts';
import type { ListedSession } from '../../../../src/client/sessions/sessions.ts';

type Facts = Pick<ListedSession, 'state' | 'turn' | 'live' | 'archived' | 'snoozedUntil' | 'background'>;

/** Whether it is asleep now. The host keeps the mark after its time, and one that works or waits for the person is awake whatever the mark says. */
export const isSnoozed = (session: Facts, now: number) => session.snoozedUntil !== null && session.snoozedUntil > now && session.archived === false && pendingWork(session) === undefined;

/** A moment as a field of day and hour writes it, in the time of this machine. */
export function momentText(at: number): string {
  const date = new Date(at);
  return new Date(at - date.getTimezoneOffset() * 60_000).toISOString().slice(0, 16);
}

export type SnoozeOption = 'thisEvening' | 'inOneHour' | 'inThreeHours' | 'tomorrow' | 'nextWeek';
const MORNING = 9;
const EVENING = 18;
const HOUR = 3_600_000;

/** When each option brings a session back, in order. The first Monday that is not today is next week. */
export function snoozeOffers(now: number): { option: SnoozeOption; until: number }[] {
  const at = (days: number, hour: number) => {
    const date = new Date(now);
    date.setDate(date.getDate() + days);
    return date.setHours(hour, 0, 0, 0);
  };
  const toMonday = (8 - new Date(now).getDay()) % 7 || 7;
  const evening = at(0, EVENING);
  return [
    ...(evening > now ? [{ option: 'thisEvening' as const, until: evening }] : []),
    { option: 'inOneHour', until: now + HOUR },
    { option: 'inThreeHours', until: now + 3 * HOUR },
    { option: 'tomorrow', until: at(1, MORNING) },
    { option: 'nextWeek', until: at(toMonday, MORNING) },
  ];
}
