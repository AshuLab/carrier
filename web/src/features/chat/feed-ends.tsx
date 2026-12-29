import { useEffect, useState } from 'react';
import { ArrowDownIcon } from '@/components/icons';
import { Button } from '@/components/ui/button';
import { MessageScrollerButton, useMessageScrollerScrollable } from '@/components/ui/message-scroller';
import { Spinner } from '@/components/ui/spinner';
import type { FeedRow } from '../../core/chat/feed/rows.ts';
import * as copy from '../../../../src/client/copy/copy.generated.ts';

const locale = navigator.language;

/** Reads what came before when the person gets to the top. What could not be read is asked again by hand. */
export function Older({ first, isReading, load }: { first?: number; isReading: boolean; load(): void }) {
  const { start } = useMessageScrollerScrollable();
  const [asked, setAsked] = useState<number>();
  useEffect(() => {
    if (start || isReading || first === undefined || asked === first) return;
    const timer = setTimeout(() => {
      setAsked(first);
      load();
    }, 200); // it opens at the top for a moment, before it goes to its end
    return () => clearTimeout(timer);
  }, [start, isReading, first, asked, load]);
  if (isReading) return <p role="status" className="flex items-center gap-2 self-center text-sm text-muted-foreground"><Spinner />{copy.chatOlderReading(locale)}</p>;
  if (asked === undefined || asked !== first) return null;
  return <p className="flex items-center gap-2 self-center text-sm text-muted-foreground">{copy.chatOlderFailed(locale)}<Button variant="outline" size="sm" onClick={load}>{copy.epicsTryAgain(locale)}</Button></p>;
}

/** Goes to the end, and says how many answers and outcomes came while the person was above. */
const news: ReadonlySet<FeedRow['row']> = new Set(['agent', 'error', 'stopped', 'handedBack', 'page'] as const);
export function ToEnd({ rows }: { rows: FeedRow[] }) {
  const { end } = useMessageScrollerScrollable();
  const last = rows.at(-1)?.id;
  const [seen, setSeen] = useState(last);
  useEffect(() => {
    if (end === false) setSeen(last);
  }, [end, last]);
  const from = rows.findIndex(({ id }) => id === seen);
  const count = from < 0 ? 0 : rows.slice(from + 1).filter(({ row }) => news.has(row)).length;
  if (count === 0) return <MessageScrollerButton aria-label={copy.phoneChatNewHint(locale)} title={copy.phoneChatNewHint(locale)} />;
  return <MessageScrollerButton size="sm" title={copy.phoneChatNewHint(locale)}><ArrowDownIcon />{copy.phoneChatNew(locale, { count })}</MessageScrollerButton>;
}
