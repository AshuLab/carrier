import { fold } from '../base/fold.ts';
import * as copy from '../copy/copy.generated.ts';
import type { ListedSession, SessionsStore } from '../sessions/sessions.ts';

/** One call of the history: a call is a session of its own, so its conversation is that session's (ADR 0115). */
export type CallEntry = {
  id: string;
  agent: string;
  started: number;
  /** How long it lasted; undefined while it goes on, and for one whose client was closed before it could say. */
  seconds?: number;
  /** The first thing the person said; undefined when nobody spoke. */
  said?: string;
  /** The last thing its agent said. */
  answered?: string;
};

/** The title a call has until it ends. */
const unnamed = () => [copy.callsOperator('en'), copy.callsOperator('es')];

/** The calls this machine keeps, newest first. */
export const callLog = ({ calls }: Pick<ReturnType<SessionsStore['state']>, 'calls'>): CallEntry[] =>
  calls
    .toSorted((one, other) => other.createdAt - one.createdAt)
    .map(({ id, agent, createdAt, callSeconds, title, lastMessage }: ListedSession) => ({
      id,
      agent,
      started: createdAt,
      seconds: callSeconds ?? undefined,
      said: title === null || unnamed().includes(title) ? undefined : title,
      answered: lastMessage ?? undefined,
    }));

/** The call before one of the history and the one after it. */
export function callsBeside(id: string, log: CallEntry[]): { older?: CallEntry; newer?: CallEntry } {
  const at = log.findIndex((call) => call.id === id);
  return at < 0 ? {} : { older: log[at + 1], newer: log[at - 1] };
}

/** The calls that match a search, by day, the newest first. */
export function callDays(log: CallEntry[], query: string): { day: number; calls: CallEntry[] }[] {
  const wanted = fold(query.trim());
  const found = log.filter(({ said, answered, agent }) => [said, answered, agent].some((text) => text !== undefined && fold(text).includes(wanted)));
  const days: { day: number; calls: CallEntry[] }[] = [];
  for (const call of found) {
    const day = new Date(call.started).setHours(0, 0, 0, 0);
    if (days.at(-1)?.day === day) days.at(-1)!.calls.push(call);
    else days.push({ day, calls: [call] });
  }
  return days;
}

/** What a call is listed by: the first sentence the person said with something in it, else the first word they said. */
export const callName = (said: string[]) => said.find((words) => words.split(' ').filter(Boolean).length > 2) ?? said[0];

/** "3m 12s", or "1h 05m". */
export function callLength(seconds: number): string {
  const [hours, minutes] = [Math.floor(seconds / 3600), Math.floor((seconds % 3600) / 60)];
  if (hours > 0) return `${hours}h ${String(minutes).padStart(2, '0')}m`;
  return minutes > 0 ? `${minutes}m ${seconds % 60}s` : `${seconds}s`;
}

/** "Friday, December 25 at 5:44 PM · 3m 12s", with the year when it is not this one. */
export function callTitle({ started, seconds }: CallEntry, now: number, locale: string): string {
  const year = new Date(started).getFullYear() === new Date(now).getFullYear() ? undefined : 'numeric';
  const day = new Intl.DateTimeFormat(locale, { weekday: 'long', month: 'long', day: 'numeric', year, hour: 'numeric', minute: '2-digit' }).format(started);
  return [day.slice(0, 1).toLocaleUpperCase(locale) + day.slice(1), ...(seconds === undefined ? [] : [callLength(seconds)])].join(' · ');
}
