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
