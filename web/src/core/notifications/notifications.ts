import type { Fleet } from '../fleet/fleet.ts';
import { chosenHosts } from '../app/host-choices.ts';
import { shownHosts, type Hosts } from '../app/hosts.ts';
import type { PreferencesStore } from '../../../../src/client/preferences/preferences.ts';
import { fleetSource } from './fleet-source.ts';
import { noticeHub } from './hub.ts';
import type { Notice } from './notices.ts';
import { grouped, sessionsSource } from './sessions-source.ts';

const REMIND_MS = 60_000;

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
    const muted = chosenHosts(preferences.state()['notify.mutedHosts']);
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
