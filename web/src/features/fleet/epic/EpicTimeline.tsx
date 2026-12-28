import { cn } from 'cn';
import { GitPullRequestIcon } from '@/components/icons';
import { Fragment } from 'react';
import { AccountMark } from '@/components/AccountMark';
import { FoldCard } from '@/components/FoldCard';
import { webAddress } from '@/components/WebLink';
import { Button } from '@/components/ui/button';
import { Separator } from '@/components/ui/separator';
import * as copy from '../../../../../src/client/copy/copy.generated.ts';
import type { EpicActions } from '../../../core/fleet/epics/actions.ts';
import type { EpicAnswers } from '../../../core/fleet/epics/answers.ts';
import type { EpicRow } from '../../../core/fleet/epics/rows.ts';
import type { HostConnection } from '../../../../../src/client/host/host.ts';
import type { Preferences } from '../../../../../src/client/preferences/preferences.ts';
import { AgentRow, GivenAnswer } from './AgentRow.tsx';
import { AnswerPiece } from './AnswerPiece.tsx';
import { pullRequestOf } from './panel-words.ts';
import { QuotaPiece } from './QuotaPiece.tsx';
import { ResumeNotice } from './ResumeNotice.tsx';
import { StartingSteps } from './StartingSteps.tsx';
import { TimelineMark } from './TimelineMark.tsx';
import { rowsOf, type TimelineStep } from './timeline.ts';
import type { ShownEpic } from './useEpic.ts';

const locale = navigator.language;
type Props = { row: EpicRow; shown: ShownEpic; actions: EpicActions; answers: EpicAnswers; host: HostConnection; chosen: Preferences; /** The session of an agent is over it, and may have its box. */ isCovered: boolean; open(agent: string): void };
const isFolded = ({ state }: TimelineStep) => state === 'done' || state === 'cancelled';

/** An epic from what is to come, on top, to its first step: the one of now large, the ones that are over in a line each. */
export const EpicTimeline = (props: Props) => (
  <ol className="flex flex-col">
    {props.shown.steps.map((step, at, all) => {
      const before = all[at - 1];
      const Shown = isFolded(step) ? Over : step.state === 'toCome' ? ToCome : Now;
      return (
        <li key={`${at} ${step.kind}`} className="relative flex gap-4 pb-4">
          {before && <span aria-hidden className={cn('absolute top-5 left-2.5 -translate-x-1/2 border-l-2', isFolded(before) ? '-bottom-2' : 'bottom-0', step.state === 'toCome' ? 'border-dashed border-muted-foreground/60' : 'border-green-600')} />}
          <TimelineMark step={step} className={cn(isFolded(step) && 'mt-2')} />
          <div className="min-w-0 flex-1"><Shown {...props} step={step} /></div>
        </li>
      );
    }).reverse()}
  </ol>
);
type StepProps = Props & { step: TimelineStep };

const ToCome = ({ step: { title, line } }: StepProps) => <div className="text-sm text-muted-foreground"><p className="font-medium">{title}</p>{line && <p>{line}</p>}</div>;

function Over({ step, open }: StepProps) {
  const { title, line, time, agents } = step;
  const harnesses = [...new Set(agents.map(({ harness }) => harness))];
  return (
    <FoldCard title={<span className="font-medium">{title}</span>} summary={line} time={<>{harnesses.map((harness) => <AccountMark key={harness} account={{ name: harness, harness }} />)}{time}</>}>
      {rowsOf(step).length > 0 && <Agents step={step} open={open} />}
    </FoldCard>
  );
}

function Agents({ step, open }: Pick<StepProps, 'step' | 'open'>) {
  return rowsOf(step).map((row, at) => (
    <Fragment key={'agent' in row ? row.agent.id : `answer ${row.answer.at}`}>
      {at > 0 && <Separator />}
      {'agent' in row ? <AgentRow agent={row.agent} open={() => open(row.agent.id)} /> : <GivenAnswer answer={row.answer} />}
    </Fragment>
  ));
}

function Now(props: StepProps) {
  const { step, row, shown: { epic, detail, isRead, isStopping, isOff }, actions, chosen, open } = props;
  const { state, title, detail: beside, line, note } = step;
  const hasRows = rowsOf(step).length > 0;
  const pullRequest = state === 'ready' ? webAddress(pullRequestOf(row, detail)?.url) : undefined;
  const isStarting = state === 'current' && isRead && hasRows === false && epic?.status === 'running' && epic.preparing === undefined && (epic.stage ?? 'ship') === 'ship';
  return (
    <div className="flex flex-col gap-2.5">
      <div className="flex flex-wrap items-baseline gap-x-2.5"><h3 className="text-[1.0625rem] leading-5 font-semibold">{title}</h3>{beside && <span className="text-sm text-muted-foreground tabular-nums">{beside}</span>}</div>
      {line && <p className="text-sm">{line}</p>}
      {note && <p role="status" className="text-xs text-muted-foreground">{note}</p>}
      {pullRequest && <Button className="self-start" nativeButton={false} render={<a href={pullRequest} target="_blank" rel="noreferrer noopener" />}><GitPullRequestIcon />{copy.epicsTimelineOpenPr(locale)}</Button>}
      {hasRows && <div className="flex flex-col"><Agents step={step} open={open} /></div>}
      {isStarting && <StartingSteps epic={epic} detail={detail} chosen={chosen} />}
      {epic && state === 'stopped' && <Stop {...props} epic={epic} />}
      {epic && state === 'waiting' && <ResumeNotice {...{ epic, actions, isStopping, isOff }} quiet={copy.epicsQuotaWaitingLine(locale)} />}
    </div>
  );
}

/** A step that stopped ends in the question and its box, in the ways to go on with no quota, or in why and Resume. */
function Stop({ step: { agents: [asker] }, epic, shown: { question, box, quota, isStopping, isOff, times }, actions, answers, host, chosen, isCovered }: StepProps & { epic: NonNullable<ShownEpic['epic']> }) {
  const resume = { epic, actions, isStopping, isOff };
  if (question && box) return isCovered ? null : <AnswerPiece key={box.stop} {...{ question, box, answers, asker, host, chosen }} {...resume} />;
  return quota ? <QuotaPiece stop={quota} asker={asker} times={times} {...resume} /> : <ResumeNotice {...resume} />;
}
