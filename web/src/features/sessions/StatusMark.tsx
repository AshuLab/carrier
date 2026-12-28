import { Dot, type Tone } from '@/components/Dot';
import { Spinner } from '@/components/ui/spinner';
import type { SessionStatus } from '../../core/sessions/rows.ts';
import { statusWords } from './session-words.ts';

const tones: Record<Exclude<SessionStatus, 'working'>, Tone> = { needsYou: 'attention', unread: 'news', idle: 'quiet', asleep: 'asleep' };

export function StatusMark({ status }: { status: SessionStatus }) {
  const place = 'flex size-3.5 shrink-0 items-center justify-center';
  if (status === 'working') return <span className={place}><Spinner className="text-muted-foreground" aria-label={statusWords.working} /></span>;
  return <span className={place}><Dot tone={tones[status]} label={statusWords[status]} /></span>;
}
