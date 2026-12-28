import { ChevronDownIcon, ChevronUpIcon } from '@/components/icons';
import type { ReactNode } from 'react';
import { Capsule } from '@/components/Capsule';
import { Button } from '@/components/ui/button';
import type { Navigation } from '../../core/app/navigation.ts';
import { callLog, callsBeside, callTitle, type CallEntry } from '../../../../src/client/call/log.ts';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import type { ListedSession } from '../../../../src/client/sessions/sessions.ts';
import { PageHeader } from '../shell/PageHeader.tsx';

const locale = navigator.language;
type Props = { where: Navigation; sessionId: string; calls: ListedSession[]; open(sessionId: string): void; children?: ReactNode };

/** The top of a call's conversation: when it was, what it was about, and the calls before and after it. */
export function CallHeader({ where, sessionId, calls, open, children }: Props) {
  const log = callLog({ calls });
  const entry = log.find(({ id }) => id === sessionId);
  const { older, newer } = callsBeside(sessionId, log);
  const go = (to: CallEntry | undefined, words: string, icon: ReactNode) => <Button variant="ghost" size="icon-sm" aria-label={words} title={words} disabled={to === undefined} onClick={() => to && open(to.id)}>{icon}</Button>;
  return (
    <PageHeader where={where} title={entry ? callTitle(entry, Date.now(), locale) : copy.callsOperator(locale)} subtitle={entry?.said ?? copy.callsNothingSaid(locale)}>
      {children}
      <Capsule>
        {go(older, copy.callsOlder(locale), <ChevronDownIcon />)}
        {go(newer, copy.callsNewer(locale), <ChevronUpIcon />)}
      </Capsule>
    </PageHeader>
  );
}
