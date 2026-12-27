import { useMemo, useState } from 'react';
import { EmptyLine } from '@/components/EmptyState';
import { CodeText } from '@/components/CodeText';
import { FoldCard } from '@/components/FoldCard';
import { Problem } from '@/components/Notice';
import { Badge } from '@/components/ui/badge';
import { CodeBlock, CodeBlockLine } from '@/components/ui/code-block';
import * as copy from '../../../core/copy/copy.generated.ts';
import { countsOf, outputRows } from '../../../core/fleet/epics/output.ts';
import { findingsOf } from '../../../core/fleet/epics/findings.ts';
import type { EpicDetail } from '../../../core/fleet/epics/pipeline.ts';
import { executionOutput } from '../../../core/fleet/epics/readings.ts';
import type { EpicSession } from '../../../core/fleet/epics/sessions.ts';
import type { Fleet } from '../../../core/fleet/fleet.ts';
import type { Preferences } from '../../../core/preferences/preferences.ts';
import { clockWords } from '../../../core/preferences/time.ts';
import { durationWords } from '../../chat/figures.ts';
import { useResource } from '../../useResource.ts';
import { agentName } from '../home-words.ts';
import { FindingsCard } from './FindingsCard.tsx';
import { OutputRows } from './OutputRows.tsx';
import { ciWords, countWords, howOf, outcomes, placeOf, roleOf } from './execution-words.ts';

const locale = navigator.language;
type Props = { fleet: Fleet; one: EpicSession; detail?: EpicDetail; chosen: Preferences; /** No later agent worked in the same round, which begins again when the epic is resumed. */ isLastOfRound: boolean };

/** One agent that worked on the epic: who it was, how it ran and how it ended; opened, what it did. */
export function Execution({ fleet, one, detail, chosen, isLastOfRound }: Props) {
  const { session, state, bot, startsOpen } = one;
  const [chose, setOpen] = useState<boolean>();
  const { result, failure } = session;
  const findings = isLastOfRound ? findingsOf(detail, session.stage, session.round) : undefined;
  const foot = (
    <div className="flex flex-col gap-1.5 text-sm">
      <p className="text-xs text-muted-foreground">{howOf(one)}</p>
      {state === 'stopped' && <p className="flex items-center gap-2"><Badge variant="warning">{copy.sessionStopped(locale)}</Badge><span className="min-w-0 wrap-anywhere text-muted-foreground">{[failure?.kind, failure?.detail].filter(Boolean).join(': ')}</span></p>}
      {result && <p className="flex flex-wrap items-center gap-2"><span className="font-medium">{outcomes[result.outcome]}</span>{result.verification && <Badge variant={result.verification.ci === 'passed' ? 'success' : 'secondary'}>{ciWords[result.verification.ci]}</Badge>}</p>}
      {result?.outcome === 'needs_human' && result.reason && <Problem>{result.reason}</Problem>}
    </div>
  );
  return (
    <FoldCard
      status={state === 'running' ? 'running' : state === 'stopped' ? 'failed' : 'done'} open={chose ?? startsOpen} setOpen={setOpen}
      title={<><span className="font-medium">{bot ?? agentName(session.agent.harness)}</span> {[roleOf(session), placeOf(session)].filter(Boolean).join(' · ')}</>}
      time={session.finishedAt === null ? copy.sessionSince(locale, { time: clockWords(session.startedAt, chosen, locale) }) : durationWords(session.finishedAt - session.startedAt)}
      footer={foot}
    >
      <Output {...{ fleet, chosen }} executionId={session.executionId} slices={detail?.slices} />
      {findings && <FindingsCard findings={findings} />}
      {result?.verification?.evidence && <FoldCard title={copy.epicsVerified(locale, { verdict: ciWords[result.verification.ci] })}><p className="font-mono text-xs wrap-anywhere whitespace-pre-wrap text-muted-foreground">{result.verification.evidence}</p></FoldCard>}
    </FoldCard>
  );
}

function Output({ fleet, executionId, slices, chosen }: { fleet: Fleet; executionId: string; slices?: EpicDetail['slices']; chosen: Preferences }) {
  const output = useMemo(() => executionOutput(fleet, executionId), [fleet, executionId]);
  const { events, running, structured, tail, loaded, refused } = useResource(output);
  if (refused) return <Problem>{refused.message}</Problem>;
  if (loaded === false) return <EmptyLine isLoading>{copy.epicsLoadingTitle(locale)}</EmptyLine>;
  if (structured === false) return <CodeBlock size="sm"><CodeText>{tail.map((line, at) => <CodeBlockLine key={at}>{line}</CodeBlockLine>)}</CodeText></CodeBlock>;
  if (events.length === 0) return <EmptyLine>{copy.emptyNoActivityTitle(locale)}</EmptyLine>;
  return (
    <>
      <p className="text-xs text-muted-foreground">{countWords(countsOf(events)).join(' · ')}</p>
      <OutputRows rows={outputRows(events, { slices, running })} chosen={chosen} />
    </>
  );
}
