import { ChevronRightIcon, FileIcon } from '@/components/icons';
import { FoldCard } from '@/components/FoldCard';
import { Badge } from '@/components/ui/badge';
import { Button } from '@/components/ui/button';
import * as copy from '../../../core/copy/copy.generated.ts';
import { stepIcons } from '../../chat/CallStep.tsx';
import { durationWords } from '../../chat/figures.ts';
import { AgentIdentity } from './AgentIdentity.tsx';
import type { TimelineAgent } from './timeline-agents.ts';
import type { TimelineAnswer } from './timeline.ts';

const locale = navigator.language;

/** An agent of a step and what it said, all of it what opens its session; while it works, under it, what it does now. */
export function AgentRow({ agent, open }: { agent: TimelineAgent; open(): void }) {
  const { role, attempt, mark, time, says, isWorking, action } = agent;
  const Icon = action?.kind && stepIcons[action.kind];
  return (
    <div className="flex flex-col gap-2 py-2">
      <Button variant="ghost" title={copy.sessionHintOpen(locale)} className="-mx-2 h-auto shrink flex-col items-stretch gap-1 px-2 py-1.5 text-left font-normal whitespace-normal" onClick={open}>
        <span className="flex items-center gap-2">
          <span className="truncate font-semibold">{role}</span>
          {attempt && <Badge variant="secondary">{attempt}</Badge>}
          <span className="ml-auto flex shrink-0 items-center gap-2 pl-2 text-xs text-muted-foreground tabular-nums">{mark && <Badge variant={mark.tone}>{mark.text}</Badge>}{time}<ChevronRightIcon aria-hidden /></span>
        </span>
        <AgentIdentity agent={agent} />
        {says && <span title={says} className="line-clamp-2 wrap-anywhere">{says}</span>}
      </Button>
      {isWorking && <FoldCard go={open} icon={Icon && <Icon />} title={<span className={Icon && 'font-mono text-xs'}>{action?.text || copy.epicsWorking(locale)}</span>} time={action && durationWords(action.ms)} />}
    </div>
  );
}

/** What the person answered, among the agents of its step. */
export const GivenAnswer = ({ answer: { side, option, text, files } }: { answer: TimelineAnswer }) => (
  <div className="flex flex-col gap-1 py-3 text-sm wrap-anywhere">
    <p className="font-semibold">{copy.epicsAnswerYou(locale)}</p>
    {side && <p className="font-medium">{side}</p>}
    {option && <p className="font-medium">{option}</p>}
    {text && <p className="whitespace-pre-wrap">{text}</p>}
    {files.length > 0 && <p className="flex items-center gap-1.5 text-xs text-muted-foreground"><FileIcon className="size-3.5 shrink-0" />{files.join(', ')}</p>}
  </div>
);
