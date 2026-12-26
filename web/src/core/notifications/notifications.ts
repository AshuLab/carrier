import type { Fleet } from '../fleet/fleet.ts';
import { LOCAL, shownHosts, type Host, type Hosts } from '../app/hosts.ts';
import type { PreferencesStore } from '../preferences/preferences.ts';
import { fleetSource } from './fleet-source.ts';
import { noticeHub } from './hub.ts';
import type { Notice } from './notices.ts';
import { grouped, sessionsSource } from './sessions-source.ts';

const REMIND_MS = 60_000;

/** The hosts the person silenced: their ids with a comma between, as the preference keeps them. */
export const mutedHosts = (kept: string) => kept.split(',').filter((id) => id !== '');

/** Silences a host or not. This machine cannot be, and the ids of hosts that are gone leave with the change. */
export function setMuted(preferences: PreferencesStore, hosts: Pick<Host, 'id'>[], id: string, muted: boolean): void {
  const now = new Set(mutedHosts(preferences.state()['notify.mutedHosts']));
  if (muted) now.add(id);
  else now.delete(id);
  preferences.set('notify.mutedHosts', hosts.map((host) => host.id).filter((one) => one !== LOCAL && now.has(one)).sort().join(','));
}

type Parts = {
  hosts: Hosts;
  fleet: Fleet;
  preferences: PreferencesStore;
  inFront: () => boolean;
  show: (notice: Notice, how: { sound: boolean }) => void;
  badge: (count: number) => void;
};

/** Watches every host and Fleet, and tells the person. */
export function notifications({ hosts, fleet, preferences, ...outside }: Parts) {
  const hub = noticeHub({ preferences: preferences.state, grouped, ...outside });
  const ofSessions = sessionsSource();
  const ofFleet = fleetSource();
  let leave: (() => void)[] = [];
  let leaveHosts: (() => void)[] = [];

  const readSessions = () => {
    const muted = mutedHosts(preferences.state()['notify.mutedHosts']);
    hub.take(
      'sessions',
      ofSessions(shownHosts(hosts.state().hosts).map(({ id, connection, sessions }) => {
        const { loaded, sessions: list } = sessions.state();
        return { hostId: id, answers: connection.state().status === 'connected', muted: muted.includes(id), ...(loaded && { sessions: list }) };
      })),
    );
  };
  const readFleet = () => hub.take('fleet', // what was read before the connection was lost says nothing of now
    ofFleet({ snapshot: fleet.state().status === 'connected' ? fleet.snapshot.state().value : undefined, stopped: fleet.state().status === 'noService', asked: fleet.stopAsked() }));
  const watchHosts = () => {
    for (const end of leaveHosts) end();
    leaveHosts = hosts.state().hosts.flatMap(({ sessions, connection }) => [sessions.subscribe(readSessions), connection.subscribe(readSessions)]);
    readSessions();
  };
  return {
    start: () => {
      if (leave.length > 0) return;
      const every = setInterval(() => {
        readSessions(); // a snooze ends by the clock
        hub.remind();
      }, REMIND_MS);
      leave = [
        hosts.subscribe(watchHosts), fleet.subscribe(readFleet), fleet.snapshot.subscribe(readFleet), () => clearInterval(every),
        preferences.subscribe(() => {
          hub.refresh();
          readSessions();
        }),
      ];
      watchHosts();
      readFleet();
    },
    stop: () => {
      for (const end of [...leave, ...leaveHosts]) end();
      [leave, leaveHosts] = [[], []];
    },
  };
}
