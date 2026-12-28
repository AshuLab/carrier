import type { Fleet } from '../fleet/fleet.ts';
import type { Host } from '../app/hosts.ts';
import { pendingWork } from '../../../../src/client/sessions/activity.ts';

/** Tells whether something works on this machine: its epics and its sessions, never another host's. One that does not answer has no work going on now. */
export function watchWork({ connection, sessions }: Pick<Host, 'connection' | 'sessions'>, fleet: Pick<Fleet, 'state' | 'subscribe' | 'snapshot'>, tell: (working: boolean) => void): void {
  const look = () => {
    const ofSessions = connection.state().status === 'connected' && sessions.state().sessions.some((session) => ['working', 'background'].includes(pendingWork(session) ?? ''));
    const ofEpics = fleet.state().status === 'connected' && fleet.snapshot.state().value?.epics.some(({ status }) => status === 'running') === true;
    tell(ofSessions || ofEpics);
  };
  for (const one of [connection, sessions, fleet, fleet.snapshot]) one.subscribe(look);
  look();
}
