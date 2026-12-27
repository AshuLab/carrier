import { cn } from 'cn';
import { Spinner } from '@/components/ui/spinner';
import type { SessionStatus } from '../../core/sessions/rows.ts';
import { statusWords } from './session-words.ts';

const colors: Record<Exclude<SessionStatus, 'working'>, string> = { needsYou: 'bg-amber-500', unread: 'bg-blue-500', idle: 'bg-muted-foreground/50', asleep: 'border border-muted-foreground/50' };

export function StatusMark({ status }: { status: SessionStatus }) {
  const place = 'flex size-3.5 shrink-0 items-center justify-center';
  if (status === 'working') return <span className={place}><Spinner className="text-muted-foreground" aria-label={statusWords.working} /></span>;
  return <span role="img" aria-label={statusWords[status]} className={place}><span className={cn('size-2 rounded-full', colors[status])} /></span>;
}
