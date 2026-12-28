import type { EventsReply } from '../../connection/protocol.ts';
import type { ListedSession } from './sessions.ts';

type Facts = NonNullable<EventsReply['session']>;

/** What the session is doing. `background` is work that goes on with no turn open: a message starts a turn at once. */
export function activityOf(session: Pick<Facts, 'state' | 'turn'> | undefined): 'idle' | 'preparing' | 'working' | 'waiting' | 'background' {
  if (session === undefined || session.state === 'idle') return 'idle';
  if (session.state === 'preparing') return 'preparing';
  if (session.state === 'waiting_approval') return 'waiting';
  return session.turn ? 'working' : 'background';
}

/** What a session still has to do, for which it is not put away: its turn, an answer it waits for or an agent of its own in the background. A process left running is none. */
export function pendingWork(session: Pick<ListedSession, 'state' | 'turn' | 'live' | 'background'>): 'working' | 'waiting' | 'background' | undefined {
  const activity = session.state === 'preparing' || session.live ? activityOf(session) : 'idle';
  if (activity === 'waiting') return 'waiting';
  if (activity === 'working' || activity === 'preparing') return 'working';
  if (session.background.some(({ agentWork }) => agentWork)) return 'background';
  return activity === 'background' ? 'working' : undefined; // the turn that follows its last agent is about to begin
}
