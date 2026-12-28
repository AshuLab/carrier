import { BotIcon, BrainIcon } from '@/components/icons';
import { FoldCard } from '@/components/FoldCard';
import { stepKind } from '../../core/chat/call-steps.ts';
import { runStartsOpen } from '../../core/chat/look.ts';
import type { Row, Subagent } from '../../core/chat/feed/rows.ts';
import * as copy from '../../core/copy/copy.generated.ts';
import type { Preferences } from '../../core/preferences/preferences.generated.ts';
import { CallStep, stepIcons, type OtherSessions } from './CallStep.tsx';
import { durationWords } from './figures.ts';
import { Timer } from './Timer.tsx';
import { doingWords, failures, isWorking, runMs, runSummary, runTitle, startedAt, stepCount, stepsOf } from './tool-words.ts';

export { Timer };
const locale = navigator.language;

/** What the agent did between two messages, folded in a line. */
export function ToolRun({ run, chosen, openSubagent, titleOf, openSession }: { run: Row<'tools'>; chosen: Preferences; openSubagent(callId: string): void } & OtherSessions) {
  const working = isWorking(run);
  const [failed, ms, steps] = [failures(run), runMs(run), stepsOf(run)];
  const kinds = [...new Set(steps.flatMap((step) => ('call' in step ? [stepKind(step.call)] : [])))];
  return (
    <div className="flex flex-col gap-2">
      <FoldCard
        status={working ? 'running' : run.erred ? 'failed' : 'done'} title={working ? doingWords(run, titleOf) : runTitle(run)} label={working ? undefined : runSummary(run)}
        accessory={kinds.map((kind) => { const Icon = stepIcons[kind]; return <Icon key={kind} aria-hidden />; })}
        summary={copy.chatSummarySteps(locale, { count: stepCount(run) })} alert={failed > 0 && copy.chatToolFailedCount(locale, { count: failed })}
        time={working ? <Timer since={startedAt(run)} /> : ms !== undefined && durationWords(ms)} startsOpen={runStartsOpen(run, chosen)}
      >
        {steps.length > 0 && steps.map((step) => ('call' in step ? <CallStep key={step.call.id} call={step.call} {...{ chosen, titleOf, openSession }} /> : <ThoughtStep key={step.thought.id} text={step.thought.text} />))}
      </FoldCard>
      {run.subagents.map((one) => <SubagentLine key={one.id} subagent={one} open={() => openSubagent(one.id)} />)}
    </div>
  );
}

const ThoughtStep = ({ text }: { text: string }) => (
  <div className="flex gap-2 px-1 py-1 text-muted-foreground">
    <BrainIcon aria-hidden className="mt-0.5 size-4 shrink-0" />
    <p className="min-w-0 whitespace-pre-wrap">{text}</p>
  </div>
);

const ends = { completed: copy.chatSubagentFinished(locale), failed: copy.chatFailed(locale), stopped: copy.chatSubagentStopped(locale) };
function SubagentLine({ subagent: { title, type, status, steps, startedAt: from, endedAt }, open }: { subagent: Subagent; open(): void }) {
  return (
    <FoldCard
      status={status === 'running' ? 'running' : status === 'failed' ? 'failed' : 'done'} icon={<BotIcon />} title={title || type || copy.chatSubagentTypeDefault(locale)} summary={copy.chatSummarySteps(locale, { count: steps })}
      time={status === 'running' ? <Timer since={from} /> : [ends[status], endedAt !== undefined && durationWords(endedAt - from)].filter(Boolean).join(' · ')} go={open}
    />
  );
}
