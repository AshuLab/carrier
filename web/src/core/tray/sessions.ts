import * as copy from '../../../../src/client/copy/copy.generated.ts';
import { isListed, keyOf, needsPerson, type SessionRow } from '../sessions/rows.ts';
import type { TrayActions, TrayFacts } from './facts.ts';
import type { TrayIcon, TrayItem, TrayLine } from './item.ts';

const FIRST_SESSIONS = 4;
const MORE_SESSIONS = 12;
const icons: Record<SessionRow['status'], TrayIcon> = { needsYou: 'needsYou', working: 'working', unread: 'unread', idle: 'quiet', asleep: 'quiet' };

/** How many sessions wait for the person. */
export const waiting = ({ rows, muted }: Pick<TrayFacts, 'rows' | 'muted'>) => rows.filter((row) => needsPerson(row) && muted.includes(row.hostId) === false).length;

export function sessionItems(facts: TrayFacts, { openSession, newSession, newScratch }: TrayActions): TrayItem[] {
  const { rows, hosts, offersScratch, locale } = facts;
  const shown = rows.filter(isListed).toSorted((one, other) => Number(needsPerson(other)) - Number(needsPerson(one)) || other.sortedAt - one.sortedAt);
  const itemOf = ({ hostId, session, project, status }: SessionRow): TrayLine => {
    const host = hostId === hosts[0]?.id ? undefined : hosts.find(({ id }) => id === hostId)?.name;
    return { label: session.title ?? copy.statusNewSession(locale), icon: icons[status], beside: [project, host].filter(Boolean).join(' · ') || undefined, key: keyOf({ hostId, session }), run: () => openSession(hostId, session.id) };
  };
  const more = shown.slice(FIRST_SESSIONS, FIRST_SESSIONS + MORE_SESSIONS).map(itemOf);
  return [
    { heading: copy.statusSessionsHeader(locale, { waiting: waiting(facts) }) },
    ...(shown.length === 0 ? [{ label: copy.statusNoSessions(locale) }] : shown.slice(0, FIRST_SESSIONS).map(itemOf)),
    ...(more.length > 0 ? [{ label: copy.statusMoreSessions(locale), items: more }] : []),
    { label: copy.statusNewSession(locale), icon: 'new', key: 'newSession', run: newSession },
    ...(offersScratch ? [{ label: copy.statusNewScratch(locale), icon: 'scratch', run: newScratch } as const] : []),
  ];
}
