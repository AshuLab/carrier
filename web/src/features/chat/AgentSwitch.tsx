import { AccountMark } from '@/components/AccountMark';
import { ArrowRightIcon } from '@/components/icons';
import type { Row } from '../../core/chat/feed/rows.ts';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import type { AgentAccount } from '../../core/host/accounts.ts';
import { modelWords } from '../fleet/epic/timeline-agents.ts';
import { CutLine } from './Cut.tsx';

const locale = navigator.language;
type Switched = NonNullable<Row<'notice'>['event']['switched']>;

/** Where the session went on with another agent: the one it was and the one it is, with their models. */
export function AgentSwitch({ switched: { from, to, fromModel, toModel }, accountOf }: { switched: Switched; accountOf(agent: string): AgentAccount }) {
  const side = (agent: string, model?: string) => <span className="flex items-center gap-1.5"><AccountMark account={accountOf(agent)} className="size-3!" />{accountOf(agent).label}{model && <span className="font-normal text-muted-foreground">{modelWords(model)}</span>}</span>;
  return <CutLine detail={copy.chatHandoffDetail(locale, { agent: accountOf(to).label })}>{side(from, fromModel)}<ArrowRightIcon className="text-muted-foreground" />{side(to, toModel)}</CutLine>;
}
