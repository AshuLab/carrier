import { cn } from 'cn';
import { HourglassIcon, TerminalIcon } from '@/components/icons';
import { EmptyState } from '@/components/EmptyState';
import { FoldCard } from '@/components/FoldCard';
import { Problem } from '@/components/Notice';
import * as copy from '../../../core/copy/copy.generated.ts';
import type { EpicActions } from '../../../core/fleet/epics/actions.ts';
import type { EpicDetail } from '../../../core/fleet/epics/pipeline.ts';
import type { EpicRow, Snapshot } from '../../../core/fleet/epics/rows.ts';
import type { EpicSession } from '../../../core/fleet/epics/sessions.ts';
import type { Fleet } from '../../../core/fleet/fleet.ts';
import type { Preferences } from '../../../core/preferences/preferences.ts';
import { durationWords } from '../../chat/figures.ts';
import { widthOf } from '../../chat/Feed.tsx';
import { Execution } from './Execution.tsx';
import { QueuedPlan } from './QueuedPlan.tsx';
import { StartingSteps } from './StartingSteps.tsx';
import { StoppedNotice } from './StoppedNotice.tsx';
import { earlierWords, SHOWN } from './execution-words.ts';

const locale = navigator.language;
type Props = { fleet: Fleet; actions: EpicActions; row: EpicRow; snapshot: Snapshot; detail?: EpicDetail; chosen: Preferences; /** The oldest first; absent while they are read. */ sessions?: EpicSession[]; refused?: string };

/** The agents that worked on an epic, one under the other as in a chat, and at the end why it stopped. */
export function AgentOutput(props: Props) {
  const { row, actions } = props;
  return (
    <div className={cn(widthOf(props.chosen), 'flex flex-col gap-4')}>
      <Agents {...props} />
      {row.state === 'needsYou' && <StoppedNotice row={row} actions={actions} />}
    </div>
  );
}

function Agents({ fleet, row, snapshot, detail, chosen, sessions, refused }: Props) {
  if (row.state === 'waiting') return <><EmptyState icon={<HourglassIcon />} title={copy.emptyWaitingForSlotTitle(locale)} line={copy.emptyWaitingForSlotLine(locale)} /><QueuedPlan row={row} snapshot={snapshot} /></>;
  if (sessions === undefined) return refused ? <Problem>{refused}</Problem> : <EmptyState isLoading title={copy.epicsLoadingTitle(locale)} line={copy.epicsLoadingLine(locale)} />;
  if (sessions.length === 0 && row.state === 'running' && (row.epic.stage ?? 'ship') === 'ship') return <StartingSteps epic={row.epic} detail={detail} chosen={chosen} />;
  if (sessions.length === 0) return <EmptyState icon={<TerminalIcon />} title={copy.emptyNoActivityTitle(locale)} line={copy.emptyNoActivityLine(locale)} />;
  const [earlier, recent] = [sessions.slice(0, -SHOWN), sessions.slice(-SHOWN)];
  const draw = (one: EpicSession) => {
    const { executionId, stage, round } = one.session;
    const last = sessions.findLast(({ session }) => session.stage === stage && session.round === round);
    return <Execution key={executionId} {...{ fleet, one, detail, chosen }} isLastOfRound={last === one} />;
  };
  return (
    <>
      {earlier.length > 0 && <FoldCard title={copy.sessionEarlierTitle(locale, { count: earlier.length })} summary={earlierWords(earlier, durationWords)}>{earlier.map(draw)}</FoldCard>}
      {recent.map(draw)}
    </>
  );
}
