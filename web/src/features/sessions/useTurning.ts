import { useEffect, useRef, useState } from 'react';
import type { Turning } from '@/components/WorkingRing';
import type { SessionRow } from '../../core/sessions/rows.ts';
import { turningOf } from './session-words.ts';

const LAP = 1200;

/** The light round a session's tile, with one lap more when its turn ends and nobody has seen it. */
export function useTurning(row: SessionRow): Turning | undefined {
  const { status, answers } = row;
  const before = useRef(status);
  const [isEnding, setEnding] = useState(false);
  useEffect(() => {
    const ended = before.current === 'working' && status === 'unread';
    before.current = status;
    setEnding(ended);
    if (ended === false) return;
    const over = setTimeout(() => setEnding(false), LAP);
    return () => clearTimeout(over);
  }, [status]);
  if (answers === false) return undefined;
  return turningOf(row) ?? (isEnding && status === 'unread' ? 'finished' : undefined);
}
