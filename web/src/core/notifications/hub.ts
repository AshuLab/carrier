import type { Preferences } from '../../../../src/client/preferences/preferences.ts';
import { noticeKinds, type Notice, type Reading, type Waiting } from './notices.ts';

/** Whether the time is inside the quiet hours; the start is in and the end is out. */
export function isQuiet({ 'notify.quiet': on, 'notify.quietStart': start, 'notify.quietEnd': end }: Preferences, now: Date): boolean {
  if (on === false || start === end) return false;
  const minute = now.getHours() * 60 + now.getMinutes();
  return start < end ? start <= minute && minute < end : minute >= start || minute < end;
}

type Outside = {
  preferences: () => Preferences;
  /** Whether the person is looking at the client. */
  inFront: () => boolean;
  show: (notice: Notice, how: { sound: boolean }) => void;
  /** How many things wait for the person. */
  badge: (count: number) => void;
  /** Puts together what is said again at once. */
  grouped: (notices: Notice[]) => Notice[];
  now?: () => Date;
};

/** The one door of the notices: it says the ones that are on when the person wants them, counts what waits and says it again. It knows nothing of where one came from. */
export function noticeHub({ preferences, inFront, show, badge, grouped, now = () => new Date() }: Outside) {
  const readings = new Map<string, Reading>();
  /** When each thing that waits was last said, or began to wait. */
  let said = new Map<string, number>();

  const isOn = ({ kind }: Notice) => preferences()[noticeKinds[kind].switch] as boolean;
  const waiting = (): Waiting[] => [...readings.values()].flatMap((reading) => reading.waiting);
  const reminding = () => new Map(waiting().flatMap(({ key, notice }) => (notice !== undefined && noticeKinds[notice.kind].reminds && isOn(notice) ? [[key, notice] as const] : [])));
  const tell = (notices: Notice[]) => {
    const chosen = preferences();
    // a page has no way to leave a notice without showing it, so in the quiet hours there is none; the count goes on
    if (isQuiet(chosen, now()) || (chosen['notify.onlyWhenAway'] && inFront())) return;
    for (const notice of notices.filter(isOn)) show(notice, { sound: chosen['notify.sound'] });
  };
  const count = () => badge(preferences()['notify.dockBadge'] ? waiting().reduce((sum, { weight }) => sum + weight, 0) : 0);
  /** Forgets what no longer waits and starts the clock of what began to. */
  const track = () => {
    const keeping = [...readings.values()].flatMap((reading) => reading.keeping ?? []);
    const now_ = now().getTime();
    const waits = reminding();
    said = new Map([...[...said].filter(([key]) => waits.has(key) || keeping.some((start) => key.startsWith(start))), ...[...waits.keys()].filter((key) => said.has(key) === false).map((key) => [key, now_] as const)]);
  };

  return {
    /** Takes what a source made of its last input, in the place of what it said before. */
    take: (source: string, reading: Reading) => {
      readings.set(source, reading);
      count();
      tell(reading.news);
      track();
    },
    /** A switch changed. */
    refresh: () => {
      count();
      track();
    },
    /** Says again what has waited for as long as the person chose. A clock calls it. */
    remind: () => {
      track();
      const every = preferences()['notify.reminder'] * 1000;
      if (every <= 0) return;
      const at = now().getTime();
      const due = [...reminding()].filter(([key]) => at - said.get(key)! >= every);
      for (const [key] of due) said.set(key, at);
      tell(grouped(due.map(([, notice]) => notice)));
    },
  };
}
