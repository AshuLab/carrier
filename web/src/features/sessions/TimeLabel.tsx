import type { ReactNode } from 'react';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import type { Preferences } from '../../../../src/client/preferences/preferences.generated.ts';
import { timeWords } from '../../core/preferences/time.ts';
import type { SessionRow } from '../../core/sessions/rows.ts';
import { Timer } from '../chat/Timer.tsx';
import { comesBackWords, turningOf } from './session-words.ts';

const locale = navigator.language;

/** What a session asks of the person, or that it is done, in words; nothing in any other state. */
export function CallingWords({ status }: Pick<SessionRow, 'status'>): ReactNode {
  if (status === 'needsYou') return <span className="font-medium text-amber-700 dark:text-amber-400">{copy.sessionStatusNeedsYou(locale)}</span>;
  if (status === 'unread') return <span className="font-medium text-green-700 dark:text-green-500">{copy.sessionDone(locale)}</span>;
  return null;
}

/** The end of a session's row: when it comes back, what it asks for, how long it works, or its age. */
export function TimeLabel({ row, chosen, now }: { row: SessionRow; chosen: Preferences; now: number }) {
  const { session, status, snoozed, sortedAt, answers } = row;
  if (snoozed) return comesBackWords(session.snoozedUntil!, now, chosen);
  if (status === 'needsYou') return <CallingWords status={status} />;
  if (status === 'working' && answers) return <span className={turningOf(row) === 'working' ? 'text-violet-700 dark:text-violet-300' : 'text-sky-700 dark:text-sky-300'}><Timer since={sortedAt} /></span>;
  return <span className="flex gap-1"><CallingWords status={status} />{timeWords(session.lastActiveAt, now, chosen, locale)}</span>;
}
