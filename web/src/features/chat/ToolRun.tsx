import { BotIcon, BrainIcon, CheckIcon, CircleSlashIcon, FileTextIcon, PencilIcon, PlugIcon, SearchIcon, TerminalIcon, WrenchIcon, XIcon } from 'lucide-react';
import { useEffect, useState } from 'react';
import { CodeText } from '@/components/CodeText';
import { CodeBlock, CodeBlockCopyButton, CodeBlockActions, CodeBlockLine } from '@/components/ui/code-block';
import { Spinner } from '@/components/ui/spinner';
import { Trace, TraceCollapsible, TraceCollapsibleContent, TraceCollapsibleTrigger, TraceDescription, TraceIcon, TraceLine, TraceTitle } from '@/components/ui/trace';
import { Button } from '@/components/ui/button';
import { callStartsOpen, runStartsOpen } from '../../core/chat/look.ts';
import type { Call, Row, Subagent, ToolKind } from '../../core/chat/feed/rows.ts';
import * as copy from '../../core/copy/copy.generated.ts';
import type { Preferences } from '../../core/preferences/preferences.generated.ts';
import { durationWords } from './figures.ts';
import { callLabel, callSubject, doingWords, failures, isWorking, runMs, runSummary, runTitle, startedAt, stepCount, stepsOf } from './tool-words.ts';

const locale = navigator.language;
const icons: Record<ToolKind, typeof WrenchIcon> = { read: FileTextIcon, search: SearchIcon, edit: PencilIcon, shell: TerminalIcon, mcp: PlugIcon, other: WrenchIcon };

/** The time that passed, counted while it is on screen. */
export function Timer({ since }: { since: number }) {
  const [now, setNow] = useState(Date.now);
  useEffect(() => {
    const timer = setInterval(() => setNow(Date.now()), 1000);
    return () => clearInterval(timer);
  }, []);
  return durationWords(Math.max(0, now - since));
}

/** What the agent did between two messages, folded in a line. */
export function ToolRun({ run, chosen, openSubagent }: { run: Row<'tools'>; chosen: Preferences; openSubagent(callId: string): void }) {
  const working = isWorking(run);
  const [failed, ms] = [failures(run), runMs(run)];
  return (
    <Trace>
      <TraceCollapsible defaultOpen={runStartsOpen(run, chosen)}>
        <TraceCollapsibleTrigger title={runSummary(run)}>
          <TraceLine status={working ? 'running' : run.erred ? 'error' : undefined}>
            <TraceIcon>{working ? <Spinner /> : run.erred ? <XIcon /> : <CheckIcon />}</TraceIcon>
            <TraceTitle>{working ? doingWords(run) : `${runTitle(run)} · ${copy.chatSummarySteps(locale, { count: stepCount(run) })}`}</TraceTitle>
            {failed > 0 && <TraceDescription className="text-destructive">{copy.chatToolFailedCount(locale, { count: failed })}</TraceDescription>}
            <TraceDescription>{working ? <Timer since={startedAt(run)} /> : ms !== undefined && durationWords(ms)}</TraceDescription>
          </TraceLine>
        </TraceCollapsibleTrigger>
        <TraceCollapsibleContent className="flex flex-col gap-2">
          {stepsOf(run).map((step) => ('call' in step ? <CallStep key={step.call.id} call={step.call} chosen={chosen} /> : <ThoughtStep key={step.thought.id} text={step.thought.text} />))}
        </TraceCollapsibleContent>
      </TraceCollapsible>
      {run.subagents.map((one) => <SubagentLine key={one.id} subagent={one} open={() => openSubagent(one.id)} />)}
    </Trace>
  );
}

const ThoughtStep = ({ text }: { text: string }) => (
  <div className="flex gap-2 text-sm">
    <TraceIcon className="mt-0.5"><BrainIcon /></TraceIcon>
    <p className="min-w-0 whitespace-pre-wrap">{text}</p>
  </div>
);

function CallStep({ call, chosen }: { call: Call; chosen: Preferences }) {
  const Icon = icons[call.kind];
  const { status, startedAt: from, endedAt } = call;
  return (
    <TraceCollapsible defaultOpen={callStartsOpen(call, chosen)}>
      <TraceCollapsibleTrigger>
        <TraceLine status={status === 'running' ? 'running' : status === 'failed' ? 'error' : undefined}>
          <TraceIcon>{status === 'running' ? <Spinner /> : status === 'failed' ? <XIcon /> : status === 'stopped' ? <CircleSlashIcon /> : <Icon />}</TraceIcon>
          <TraceTitle>{callLabel(call)} <span className="font-mono text-xs opacity-80">{callSubject(call)}</span></TraceTitle>
          <TraceDescription>{status === 'running' ? <Timer since={from} /> : status === 'stopped' ? copy.chatResultStopped(locale) : endedAt !== undefined && endedAt - from >= 1000 && durationWords(endedAt - from)}</TraceDescription>
        </TraceLine>
      </TraceCollapsibleTrigger>
      <TraceCollapsibleContent><CallOutput call={call} most={chosen['chat.outputLength']} /></TraceCollapsibleContent>
    </TraceCollapsible>
  );
}

/** What was called and what it answered. */
function CallOutput({ call: { arg, output, status }, most }: { call: Call; most: number }) {
  const [isWhole, setWhole] = useState(false);
  const shown = isWhole ? output : output.slice(0, most);
  return (
    <CodeBlock size="sm">
      <CodeBlockActions><CodeBlockCopyButton value={[arg, ...output].join('\n')} aria-label={copy.chatCopyCommandHelp(locale)} /></CodeBlockActions>
      <CodeText>
        {arg !== '' && arg.split('\n').map((line, at) => <CodeBlockLine key={`a${at}`} className="font-medium">{line}</CodeBlockLine>)}
        {shown.map((line, at) => <CodeBlockLine key={at}>{line}</CodeBlockLine>)}
        {output.length === 0 && status !== 'running' && <CodeBlockLine className="opacity-60">{copy.chatCallNoOutput(locale)}</CodeBlockLine>}
      </CodeText>
      {output.length > shown.length && <Button variant="ghost" size="xs" onClick={() => setWhole(true)}>{copy.chatSubagentResultShowMore(locale)}</Button>}
    </CodeBlock>
  );
}

const ends = { completed: copy.chatSubagentFinished(locale), failed: copy.chatFailed(locale), stopped: copy.chatSubagentStopped(locale) };
function SubagentLine({ subagent: { title, type, status, steps, startedAt: from, endedAt }, open }: { subagent: Subagent; open(): void }) {
  return (
    <button className="flex w-full items-center rounded-lg border px-3 py-2 text-left outline-none hover:bg-muted/50 focus-visible:ring-3 focus-visible:ring-ring/50" onClick={open}>
      <TraceLine status={status === 'running' ? 'running' : status === 'failed' ? 'error' : undefined}>
        <TraceIcon>{status === 'running' ? <Spinner /> : <BotIcon />}</TraceIcon>
        <TraceTitle>{title || type || copy.chatSubagentTypeDefault(locale)}</TraceTitle>
        <TraceDescription>
          {status === 'running' ? <Timer since={from} /> : [ends[status], endedAt !== undefined && durationWords(endedAt - from)].filter(Boolean).join(' · ')} · {copy.chatSummarySteps(locale, { count: steps })}
        </TraceDescription>
      </TraceLine>
    </button>
  );
}
