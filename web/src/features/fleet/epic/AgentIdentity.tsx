import { AccountMark } from '@/components/AccountMark';
import { BotIcon } from '@/components/icons';
import { labelOf } from '../../message/option-words.ts';
import { useAccounts } from '../accounts.ts';
import { modelWords, type TimelineAgent } from './timeline-agents.ts';

/** What an agent ran on: its account, its model, how hard it thought and the bot it acted as. */
export function AgentIdentity({ agent: { account, harness, model, effort, bot } }: { agent: TimelineAgent }) {
  const { find, nameOf } = useAccounts();
  const parts = [model && modelWords(model), effort && labelOf('effort', { id: effort, label: effort }).toLowerCase()].filter(Boolean);
  return (
    <span className="flex min-w-0 items-center gap-1.5 text-xs text-muted-foreground">
      <AccountMark account={find(account, harness)} className="text-foreground" />
      <span className="truncate"><span className="font-medium text-foreground">{nameOf(account, harness)}</span>{parts.map((part) => ` · ${part}`)}</span>
      {bot && <><span>·</span><BotIcon className="size-3.5 shrink-0" /><span className="truncate">{bot}</span></>}
    </span>
  );
}
