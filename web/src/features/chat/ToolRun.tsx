import { BotIcon, BrainIcon, CircleSlashIcon, FileTextIcon, PencilIcon, PlugIcon, SearchIcon, TerminalIcon, WrenchIcon } from '@/components/icons';
import { useEffect, useState } from 'react';
import { CodeText } from '@/components/CodeText';
import { CodeBlock, CodeBlockCopyButton, CodeBlockActions, CodeBlockLine } from '@/components/ui/code-block';
import { FoldCard, FoldRow } from '@/components/FoldCard';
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

const foldStatus = { running: 'running', failed: 'failed', ok: undefined, stopped: undefined } as const;

/** What the agent did between two messages, folded in a line. */
export function ToolRun({ run, chosen, openSubagent }: { run: Row<'tools'>; chosen: Preferences; openSubagent(callId: string): void }) {
  const working = isWorking(run);
  const [failed, ms, steps] = [failures(run), runMs(run), stepsOf(run)];
  const kinds = [...new Set(steps.flatMap((step) => ('call' in step ? [step.call.kind] : [])))];
  return (
    <div className="flex flex-col gap-2">
      <FoldCard
        status={working ? 'running' : run.erred ? 'failed' : 'done'} title={working ? doingWords(run) : runTitle(run)} label={working ? undefined : runSummary(run)}
        accessory={kinds.map((kind) => { const Icon = icons[kind]; return <Icon key={kind} aria-hidden />; })}
        summary={copy.chatSummarySteps(locale, { count: stepCount(run) })} alert={failed > 0 && copy.chatToolFailedCount(locale, { count: failed })}
        time={working ? <Timer since={startedAt(run)} /> : ms !== undefined && durationWords(ms)} startsOpen={runStartsOpen(run, chosen)}
      >
        {steps.length > 0 && steps.map((step) => ('call' in step ? <CallStep key={step.call.id} call={step.call} chosen={chosen} /> : <ThoughtStep key={step.thought.id} text={step.thought.text} />))}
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

function CallStep({ call, chosen }: { call: Call; chosen: Preferences }) {
  const Icon = icons[call.kind];
  const { status, startedAt: from, endedAt } = call;
  return (
    <FoldRow
      status={foldStatus[status]} icon={status === 'stopped' ? <CircleSlashIcon /> : <Icon />} title={<>{callLabel(call)} <span className="font-mono text-xs text-muted-foreground">{callSubject(call)}</span></>}
      time={status === 'running' ? <Timer since={from} /> : status === 'stopped' ? copy.chatResultStopped(locale) : endedAt !== undefined && endedAt - from >= 1000 && durationWords(endedAt - from)}
      startsOpen={callStartsOpen(call, chosen)}
    >
      <CallOutput call={call} most={chosen['chat.outputLength']} />
    </FoldRow>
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
    <FoldCard
      status={status === 'running' ? 'running' : status === 'failed' ? 'failed' : 'done'} icon={<BotIcon />} title={title || type || copy.chatSubagentTypeDefault(locale)} summary={copy.chatSummarySteps(locale, { count: steps })}
      time={status === 'running' ? <Timer since={from} /> : [ends[status], endedAt !== undefined && durationWords(endedAt - from)].filter(Boolean).join(' · ')} go={open}
    />
  );
}
