import { SparklesIcon } from '@/components/icons';
import { useState } from 'react';
import { FoldCard } from '@/components/FoldCard';
import type { Glow } from '@/components/GlowEdge';
import { KindChip } from '@/components/KindChip';
import { LineCounts } from '@/components/LineCounts';
import { StepNode, StepNodes } from '@/components/StepNode';
import { Button } from '@/components/ui/button';
import { runStartsOpen } from '../../core/chat/look.ts';
import type { Row } from '../../core/chat/feed/rows.ts';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import type { Preferences } from '../../../../src/client/preferences/preferences.generated.ts';
import { CallStep, stepIcons, type OtherSessions } from './CallStep.tsx';
import { durationWords } from './figures.ts';
import { Timer } from './Timer.tsx';
import { chipOf, doingWords, failures, isWorking, runLines, runMs, runParts, runSummary, runTitle, startedAt, stepCount, stepsOf, type Step } from './tool-words.ts';

export { Timer };
const locale = navigator.language;
/** As many kinds of step as the line shows. */
const KINDS = 4;
/** While the agent works only its last steps show, so that the conversation is not pushed. */
const LATEST = 4;
type Props = { run: Row<'tools'>; /** The agent is still in it, thinking too, or waits for the person. */ live?: Glow; chosen: Preferences} & OtherSessions;

/** What the agent did between two messages, folded in a line. */
export function ToolRun({ run, live, chosen, titleOf, openSession }: Props) {
  const glow = live ?? (isWorking(run) ? 'working' : undefined);
  const [failed, ms, steps, { added, removed }] = [failures(run), runMs(run), stepsOf(run), runLines(run)];
  const isStopped = run.calls.some(({ status }) => status === 'stopped');
  return (
    <FoldCard
      status={glow ? 'running' : run.erred ? 'failed' : isStopped ? 'stopped' : 'done'} glow={glow}
      title={glow ? <Doing run={run} isWaiting={glow === 'waiting'} titleOf={titleOf} /> : runTitle(run)} label={glow ? undefined : `${runTitle(run)}, ${runSummary(run)}`}
      accessory={glow === undefined && <Kinds run={run} />}
      summary={glow ? copy.chatToolStep(locale, { count: Math.max(1, steps.length) }) : copy.chatSummarySteps(locale, { count: stepCount(run) })} alert={failed > 0 && copy.chatToolFailedCount(locale, { count: failed })}
      time={glow ? <Timer since={startedAt(run)} /> : <>{added + removed > 0 && <LineCounts added={added} removed={removed} />}{ms !== undefined && durationWords(ms)}</>} startsOpen={runStartsOpen(run, chosen)}
      >
      {steps.length > 0 && <Steps steps={steps} isLive={glow !== undefined} {...{ chosen, titleOf, openSession }} />}
    </FoldCard>
  );
}

function Doing({ run, isWaiting, titleOf }: { run: Row<'tools'>; isWaiting: boolean } & Pick<OtherSessions, 'titleOf'>) {
  const chip = chipOf(run, isWaiting);
  const Icon = chip?.kind && stepIcons[chip.kind];
  const words = isWaiting ? copy.chatToolWaitingForAnswer(locale) : isWorking(run) ? copy.chatToolDoingLive(locale, { doing: doingWords(run, titleOf) }) : undefined; // the chip already says that it thinks
  return <span className="flex min-w-0 items-center gap-2">{chip && <KindChip color={chip.color} icon={Icon && <Icon />}>{chip.words}</KindChip>}{words && <span className="truncate">{words}</span>}</span>;
}

const Kinds = ({ run }: { run: Row<'tools'> }) => (
  <StepNodes>
    {runParts(run).slice(0, KINDS).map(({ kind, words }) => { const Icon = stepIcons[kind]; return <StepNode key={kind} label={words} tone={kind === 'thought' ? 'thought' : undefined}><Icon /></StepNode>; })}
  </StepNodes>
);

function Steps({ steps, isLive, ...rest }: { steps: Step[]; isLive: boolean; chosen: Preferences } & OtherSessions) {
  const [isWhole, setWhole] = useState(false);
  const earlier = isLive ? Math.max(0, steps.length - LATEST) : 0;
  return (
    <>
      {earlier > 0 && <Button variant="ghost" size="xs" className="ml-5 self-start text-muted-foreground" onClick={() => setWhole(isWhole === false)}>{isWhole ? copy.chatToolHideEarlier(locale) : copy.chatToolEarlierSteps(locale, { count: earlier })}</Button>}
      {steps.slice(isWhole ? 0 : earlier).map((step) => ('call' in step ? <CallStep key={step.call.id} call={step.call} {...rest} /> : <ThoughtStep key={step.thought.id} text={step.thought.text} />))}
    </>
  );
}

/** Two lines of what it thought, and all of it when it is pressed. */
function ThoughtStep({ text }: { text: string }) {
  const [isOpen, setOpen] = useState(false);
  return (
    <Button variant="ghost" aria-expanded={isOpen} className="h-auto w-full shrink items-start justify-start gap-2.5 rounded-md px-0 py-1.5 text-left text-xs leading-relaxed font-normal whitespace-normal text-muted-foreground select-text hover:bg-transparent aria-expanded:bg-transparent aria-expanded:text-muted-foreground" onClick={() => getSelection()?.isCollapsed !== false && setOpen(isOpen === false)}>
      <StepNode tone="thought"><SparklesIcon /></StepNode>
      <span className={isOpen ? 'min-w-0 wrap-anywhere whitespace-pre-wrap' : 'line-clamp-2 min-w-0 wrap-anywhere'}>{text}</span>
    </Button>
  );
}
