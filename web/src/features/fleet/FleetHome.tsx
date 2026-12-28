import { CheckIcon, CircleAlertIcon, CircleDashedIcon, CircleIcon, FolderGit2Icon, PlusIcon, WorkflowIcon } from '@/components/icons';
import type { ReactNode } from 'react';
import { AccountMark } from '@/components/AccountMark';
import { EmptyState } from '@/components/EmptyState';
import { Row, RowGroup } from '@/components/Rows';
import { LinkRow } from '@/components/LinkRow';
import { Slots } from '@/components/Slots';
import { WebLink } from '@/components/WebLink';
import { Badge } from '@/components/ui/badge';
import { Spinner } from '@/components/ui/spinner';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import { epicName, type EpicActions } from '../../core/fleet/epics/actions.ts';
import type { EpicAnswers } from '../../core/fleet/epics/answers.ts';
import { epicRows, type EpicKey, type EpicRow, type Snapshot } from '../../core/fleet/epics/rows.ts';
import type { Shown } from '../../core/fleet/kept.ts';
import type { Preferences } from '../../../../src/client/preferences/preferences.ts';
import { clockWords } from '../../core/preferences/time.ts';
import { ControlBlock } from './ControlBlock.tsx';
import { Count, Counted } from './Count.tsx';
import { startSteps, type StartStep } from './control-words.ts';
import { agentName, epicTitle, runningWords, shortName } from './epic-words.ts';
import { progressLine, progressOf, roomWords, stageRole } from './home-words.ts';
import { agoWords, goesOnWords, queuePlaceWords, type Times } from './time-words.ts';
import type { FleetControls } from './useFleetControl.ts';
import { YourTurn } from './YourTurn.tsx';

const locale = navigator.language;
type Props = { controls: FleetControls; actions: EpicActions; answers: EpicAnswers; chosen: Preferences; openEpic(epic: EpicKey): void };

/** Fleet's controls and, under them, what goes with how it is: what it does now, the steps of its start or what it left. */
export function FleetHome({ controls, ...props }: Props) {
  const { control, shown, failure } = controls;
  return (
    <div className="flex w-full flex-col gap-6 p-4.5">
      <ControlBlock {...controls} />
      {shown?.isOff === false ? <Working snapshot={shown.snapshot} {...props} /> : control.is === 'starting' || control.is === 'failed' ? <Starting failure={control.is === 'failed' ? failure : undefined} shown={shown} /> : shown && <Left snapshot={shown.snapshot} {...props} />}
    </div>
  );
}
type Parts = Omit<Props, 'controls'> & { snapshot: Snapshot };

const stepMarks: Record<StartStep['state'], ReactNode> = {
  done: <CheckIcon role="img" aria-label={copy.epicsStepSpokenDone(locale)} className="text-green-600" />, current: <Spinner aria-label={copy.epicsStepSpokenCurrent(locale)} />,
  error: <CircleAlertIcon role="img" aria-label={copy.epicsStepSpokenError(locale)} className="text-destructive" />, waiting: <CircleIcon role="img" aria-label={copy.epicsStepSpokenWaiting(locale)} />,
};
const Starting = ({ failure, shown }: { failure?: string; shown?: Shown }) => (
  <>
    <RowGroup title={copy.fleetControlSteps(locale)}>{startSteps(failure, shown).map(({ title, state, detail }) => <Row key={title} icon={stepMarks[state]} title={title} detail={detail} />)}</RowGroup>
    {failure?.trim().includes('\n') && <pre className="overflow-x-auto px-1 font-mono text-xs whitespace-pre-wrap text-muted-foreground">{failure}</pre>}
  </>
);

/** What Fleet was at when it stopped, and what waits for the person. */
function Left({ snapshot, ...parts }: Parts) {
  const rows = epicRows(snapshot);
  const halfway = rows.filter((row) => row.state === 'running' || row.state === 'resting');
  return (
    <>
      {halfway.length > 0 && (
        <RowGroup title={<Counted title={copy.fleetOffHalfway(locale)} count={halfway.length} />}>
          {halfway.map((row) => <LinkRow key={epicName(row)} icon={<CircleIcon />} title={epicTitle(row)} detail={`${shortName(row)} · ${copy.fleetOffStoppedAt(locale, { stage: runningWords(row.epic) })}`} open={() => parts.openEpic(row)} />)}
        </RowGroup>
      )}
      <YourTurn {...parts} rows={rows} snapshot={snapshot} times={{ now: snapshot.now, chosen: parts.chosen }} isOff />
    </>
  );
}

function Working({ snapshot, ...parts }: Parts) {
  const { now, slots, watched, paused, stopping } = snapshot;
  const { chosen, openEpic } = parts;
  const times: Times = { now, chosen, isHeld: paused || stopping === true };
  const rows = epicRows(snapshot);
  const running = rows.filter((row) => row.state === 'running');
  const next = rows.filter((row) => row.state === 'waiting' || row.state === 'resting');
  const room = roomWords(snapshot);
  return (
    <>
      <YourTurn {...parts} rows={rows} snapshot={snapshot} times={times} />
      <section className="flex flex-col gap-2">
        <div className="flex min-h-7 items-center gap-2 px-1"><h2 className="text-sm font-medium"><Counted title={copy.lifecycleRunning(locale)} count={copy.lifecycleSlotsInUse(locale, slots)} /></h2></div>
        {running.map((row) => <Running key={epicName(row)} row={row} snapshot={snapshot} chosen={chosen} open={() => openEpic(row)} />)}
        {running.length === 0 ? <RowGroup><EmptyState icon={<WorkflowIcon />} title={copy.emptyIdleTitle(locale)} line={copy.emptyIdleLine(locale)} /></RowGroup> : (
          <RowGroup className="border-dashed bg-transparent"><Row icon={room.isFull ? <CircleDashedIcon /> : <PlusIcon />} title={room.title} detail={room.line} /></RowGroup>
        )}
      </section>
      {next.length > 0 && (
        <RowGroup title={<Counted title={copy.epicsStateUpNext(locale)} count={next.length} />}>
          {next.map((row) => <LinkRow key={epicName(row)} icon={<CircleIcon />} title={epicTitle(row)} detail={[shortName(row), row.state === 'waiting' ? queuePlaceWords(row.place) : goesOnWords(row.epic, times)].filter(Boolean).join(' · ')} open={() => openEpic(row)} />)}
        </RowGroup>
      )}
      {watched.length > 0 && (
        <RowGroup title={<Counted title={copy.watchingWatchedRepos(locale)} count={watched.length} />}>
          {watched.map(({ repo, ok, error, lastCheckedAt }) => (
            <Row key={repo} icon={<FolderGit2Icon />} title={repo} problem={ok ? undefined : (error ?? copy.lifecycleBoxCheckFailed(locale))}>
              <Badge variant={ok === false ? 'destructive' : paused ? 'secondary' : 'success'}>{copy.watchingPill(locale, { which: ok === false ? 'failing' : paused ? 'paused' : 'watching' })}</Badge>
              <Count>{lastCheckedAt == null ? copy.lifecycleBoxNotChecked(locale) : agoWords(lastCheckedAt, times)}</Count>
              <WebLink to={`https://github.com/${repo}`}>GitHub</WebLink>
            </Row>
          ))}
        </RowGroup>
      )}
    </>
  );
}

/** An epic that runs, and a row for each of its agents. */
function Running({ row, snapshot, chosen, open }: { row: Extract<EpicRow, { state: 'running' }>; snapshot: Snapshot; chosen: Preferences; open(): void }) {
  const { epic } = row;
  const steps = progressOf(epic);
  const agents = snapshot.sessions.filter(({ repo, issue }) => repo === row.repo && issue === row.issue);
  return (
    <RowGroup>
      <LinkRow
        icon={<Spinner role="presentation" />} title={epicTitle(row)} detail={`${shortName(row)} · ${progressLine(epic)}`} open={open}
        value={steps && <><span className="tabular-nums">{copy.lifecycleProgressPercent(locale, { percent: Math.round((steps.done / steps.total) * 100) })}</span><span className="flex w-28"><Slots busy={steps.done} total={steps.total} /></span></>}
      />
      {agents.map(({ executionId, harness, stage, round, last, startedAt }) => (
        <Row key={executionId} icon={<AccountMark account={{ name: harness, harness }} className="size-4!" />} title={[agentName(harness), stageRole[stage], round !== null && copy.epicsRoundLine(locale, { round, max: epic.maxReviews })].filter(Boolean).join(' · ')} detail={<span className="block truncate font-mono">{last?.text.trim() || copy.epicsWorking(locale)}</span>}>
          <Count>{copy.epicsSince(locale, { time: clockWords(startedAt, chosen, locale) })}</Count>
        </Row>
      ))}
    </RowGroup>
  );
}
