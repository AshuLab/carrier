import { activityOf } from '../chat/conversation.ts';
import type { ListedSession } from './sessions.ts';

type Facts = Pick<ListedSession, 'state' | 'turn' | 'live' | 'archived' | 'snoozedUntil' | 'background'>;

/** What a session still has to do, for which it is not put away: its turn, an answer it waits for or an agent of its own in the background. A process left running is none. */
export function pendingWork(session: Pick<Facts, 'state' | 'turn' | 'live' | 'background'>): 'working' | 'waiting' | 'background' | undefined {
  const activity = session.state === 'preparing' || session.live ? activityOf(session) : 'idle';
  if (activity === 'waiting') return 'waiting';
  if (session.background.some(({ agentWork }) => agentWork)) return 'background';
  return activity === 'working' || activity === 'preparing' ? 'working' : undefined;
}

/** Whether it is asleep now. The host keeps the mark after its time, and one that works or waits for the person is awake whatever the mark says. */
export const isSnoozed = (session: Facts, now: number) => session.snoozedUntil !== null && session.snoozedUntil > now && session.archived === false && pendingWork(session) === undefined;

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
