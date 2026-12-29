import { useMemo } from 'react';
import { EmptyLine } from '@/components/EmptyState';
import { CodeText } from '@/components/CodeText';
import { FoldCard } from '@/components/FoldCard';
import { Problem } from '@/components/Notice';
import { Badge } from '@/components/ui/badge';
import { CodeBlock, CodeBlockLine } from '@/components/ui/code-block';
import * as copy from '../../../../../src/client/copy/copy.generated.ts';
import { findingsOf } from '../../../core/fleet/epics/findings.ts';
import type { EpicDetail, Run } from '../../../core/fleet/epics/history.ts';
import { countsOf, outputRows } from '../../../core/fleet/epics/output.ts';
import { executionOutput } from '../../../core/fleet/epics/readings.ts';
import type { Fleet } from '../../../core/fleet/fleet.ts';
import type { Preferences } from '../../../../../src/client/preferences/preferences.ts';
import { useResource } from '../../useResource.ts';
import { FindingsCard } from './FindingsCard.tsx';
import { OutputRows } from './OutputRows.tsx';
import { ciWords, countWords, outcomes } from './execution-words.ts';

const locale = navigator.language;
type Props = { fleet: Fleet; run: Run; history: Run[]; detail?: EpicDetail; chosen: Preferences; /** It begins with what the review it answers left. */ answers: boolean; isLast: boolean; isOff: boolean };

/** One of the runs of an agent: what it did, what it found and how it ended. */
export function Execution({ fleet, run, history, detail, chosen, answers, isLast, isOff }: Props) {
  const { executionId, stage, round, result } = run;
  // the numbers of the rounds start over when an epic is resumed: only the last review of one shows what it found
  const isLastOfRound = history.findLast((one) => one.stage === stage && one.round === round) === run;
  const asked = answers ? findingsOf(detail, stage, round) : undefined;
  const found = stage === 'review' && isLastOfRound ? findingsOf(detail, stage, round) : undefined;
  return (
    <div className="flex min-w-0 flex-col gap-3">
      {asked && <FindingsCard findings={asked} />}
      <Output {...{ fleet, chosen, executionId, isOff, isLast }} slices={detail?.slices} />
      {found && <FindingsCard findings={found} />}
      {result && <Ending result={result} />}
    </div>
  );
}

const Ending = ({ result: { outcome, reason, verification } }: { result: NonNullable<Run['result']> }) => (
  <FoldCard
    title={outcomes[outcome]} accessory={verification && <Badge variant={verification.ci === 'passed' ? 'success' : 'secondary'}>{ciWords[verification.ci]}</Badge>}
    footer={outcome === 'needs_human' && reason && <p className="wrap-anywhere whitespace-pre-wrap">{reason}</p>}
  >
    {verification?.evidence && <p className="font-mono text-xs wrap-anywhere whitespace-pre-wrap text-muted-foreground">{verification.evidence}</p>}
  </FoldCard>
);

function Output({ fleet, executionId, slices, chosen, isOff, isLast }: { executionId: string; slices?: EpicDetail['slices'] } & Pick<Props, 'fleet' | 'chosen' | 'isOff' | 'isLast'>) {
  const output = useMemo(() => executionOutput(fleet, executionId), [fleet, executionId]);
  const { events, running, structured, tail, loaded, refused } = useResource(output);
  if (loaded === false && isOff) return isLast ? <EmptyLine>{copy.epicsSessionFleetOff(locale)}</EmptyLine> : null;
  if (refused) return <Problem>{copy.epicsSessionUnreadable(locale)}</Problem>;
  if (loaded === false) return <EmptyLine isLoading>{copy.chatLoading(locale)}</EmptyLine>;
  if (structured === false && tail.length > 0) return <CodeBlock size="sm"><CodeText>{tail.map((line, at) => <CodeBlockLine key={at}>{line}</CodeBlockLine>)}</CodeText></CodeBlock>;
  if (events.length === 0) return <EmptyLine>{running ? copy.epicsWorking(locale) : copy.epicsSessionNoTranscript(locale)}</EmptyLine>;
  return (
    <>
      <p className="text-xs text-muted-foreground">{countWords(countsOf(events)).join(' · ')}</p>
      <OutputRows rows={outputRows(events, { slices, running })} chosen={chosen} />
    </>
  );
}
