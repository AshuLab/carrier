import { TerminalIcon } from '@/components/icons';
import { Badge } from '@/components/ui/badge';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import type { ListedSession } from '../../../../src/client/sessions/sessions.ts';

const MOST = 2;

/** A session left commands running beside its agent: how many, and in a page their names too. */
export function ProcessMark({ session: { background }, hasNames }: { session: ListedSession; hasNames?: boolean }) {
  const names = background.filter(({ agentWork }) => agentWork === false).map(({ description }) => description);
  if (names.length === 0) return null;
  const rest = names.length - MOST;
  const says = hasNames ? names.slice(0, MOST).join(', ') + (rest > 0 ? ` +${rest}` : '') : names.length;
  return <Badge variant="secondary" className="h-4 max-w-56 gap-1 px-1.5 text-[0.625rem] text-foreground/70 tabular-nums" title={names.join('\n')}><TerminalIcon aria-hidden /><span aria-hidden className={hasNames ? 'truncate font-mono' : undefined}>{says}</span><span className="sr-only">{copy.sessionProcessesSpoken(navigator.language, { count: names.length })}</span></Badge>;
}
