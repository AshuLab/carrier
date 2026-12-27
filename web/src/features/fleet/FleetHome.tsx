import { CheckIcon, CircleCheckIcon, CircleDashedIcon, CircleIcon, FolderGit2Icon, PlusIcon, TriangleAlertIcon, WorkflowIcon } from '@/components/icons';
import { EmptyState } from '@/components/EmptyState';
import { Row, RowGroup } from '@/components/Rows';
import { LinkRow } from '@/components/LinkRow';
import { Slots } from '@/components/Slots';
import { WebLink } from '@/components/WebLink';
import { Badge } from '@/components/ui/badge';
import { Spinner } from '@/components/ui/spinner';
import * as copy from '../../core/copy/copy.generated.ts';
import { epicName } from '../../core/fleet/epics/actions.ts';
import { yourTurn } from '../../core/fleet/epics/groups.ts';
import { epicRows, pullRequestUrl, type EpicKey, type EpicRow, type Snapshot } from '../../core/fleet/epics/rows.ts';
import type { Preferences } from '../../core/preferences/preferences.ts';
import { clockWords, timeAgoWords } from '../../core/preferences/time.ts';
import { epicTitle } from './epic-words.ts';
import { agentName, issueUrl, progressLine, progressOf, queueLine, roomWords, shortName, stageRole, stopLine } from './home-words.ts';

const locale = navigator.language;
type Props = { snapshot: Snapshot; chosen: Preferences; openEpic(epic: EpicKey): void };
const Count = ({ children }: { children: string | number }) => <span className="text-xs text-muted-foreground tabular-nums">{children}</span>;

/** What Fleet does now: what waits for the person, what runs, what is next and where it looks. */
export function FleetHome({ snapshot, chosen, openEpic }: Props) {
  const { now, problem, slots, watched, paused } = snapshot;
  const rows = epicRows(snapshot);
  const turn = yourTurn(rows);
  const running = rows.filter((row) => row.state === 'running');
  const waiting = rows.filter((row) => row.state === 'waiting');
  const room = roomWords(snapshot);
  const ago = (at: number | null | undefined) => (at == null ? undefined : timeAgoWords(at, now, chosen, locale));
  const turnRow = (row: EpicRow) => {
    if (row.state !== 'needsYou' && row.state !== 'ready') return null;
    const isReady = row.state === 'ready';
    const pr = row.state === 'ready' ? row.epic.prNumber : null;
    return (
      <LinkRow
        key={epicName(row)} open={() => openEpic(row)}
        icon={isReady ? <CheckIcon className="text-blue-500" /> : <TriangleAlertIcon className={row.attention === 'error' ? 'text-destructive' : 'text-amber-500'} />}
        title={epicTitle(row)}
        detail={[shortName(row), isReady ? copy.sidebarReadyForTest(locale) : stopLine(row.epic), isReady && pr !== null && copy.sidebarPr(locale, { number: String(pr) }), ago(row.since)].filter(Boolean).join(' · ')}
        action={isReady ? pr !== null && <WebLink to={pullRequestUrl(row.repo, pr)}>{copy.epicsOpenPr(locale)}</WebLink> : <WebLink to={issueUrl(row)}>{copy.epicsOpenIssue(locale)}</WebLink>}
      />
    );
  };
  return (
    <div className="mx-auto flex w-full max-w-4xl flex-col gap-6 p-6">
      <RowGroup title={copy.epicsYourTurn(locale)} action={turn.length > 0 && <Count>{copy.epicsItems(locale, { count: turn.length + (problem === null ? 0 : 1) })}</Count>}>
        {problem !== null && <Row icon={<TriangleAlertIcon className="text-destructive" />} title={copy.fleetName(locale)} detail={problem} />}
        {turn.map(turnRow)}
        {turn.length === 0 && problem === null && <EmptyState icon={<CircleCheckIcon />} title={copy.emptyNothingNeedsYouTitle(locale)} line={copy.emptyNothingNeedsYouLine(locale)} />}
      </RowGroup>
      <section className="flex flex-col gap-2">
        <div className="flex min-h-7 items-center gap-2 px-1"><h2 className="flex-1 text-sm font-medium">{copy.lifecycleRunning(locale)}</h2><Count>{copy.lifecycleSlotsInUse(locale, slots)}</Count></div>
        {running.map((row) => <Running key={epicName(row)} row={row} snapshot={snapshot} chosen={chosen} open={() => openEpic(row)} />)}
        {running.length === 0 ? <RowGroup><EmptyState icon={<WorkflowIcon />} title={copy.emptyIdleTitle(locale)} line={copy.emptyIdleLine(locale)} /></RowGroup> : (
          <RowGroup className="border-dashed bg-transparent"><Row icon={room.isFull ? <CircleDashedIcon /> : <PlusIcon />} title={room.title} detail={room.line} /></RowGroup>
        )}
      </section>
      {waiting.length > 0 && (
        <RowGroup title={copy.epicsStateUpNext(locale)} action={<Count>{waiting.length}</Count>}>
          {waiting.map((row) => <LinkRow key={epicName(row)} icon={<CircleIcon />} title={epicTitle(row)} detail={[shortName(row), queueLine(row.place, row.since === undefined ? undefined : now - row.since)].join(' · ')} open={() => openEpic(row)} />)}
        </RowGroup>
      )}
      {watched.length > 0 && (
        <RowGroup title={copy.watchingWatchedRepos(locale)} action={<Count>{watched.length}</Count>}>
          {watched.map(({ repo, ok, error, lastCheckedAt }) => (
            <Row key={repo} icon={<FolderGit2Icon />} title={repo} problem={ok ? undefined : (error ?? copy.lifecycleBoxCheckFailed(locale))}>
              <Badge variant={ok === false ? 'destructive' : paused ? 'secondary' : 'success'}>{copy.watchingPill(locale, { which: ok === false ? 'failing' : paused ? 'paused' : 'watching' })}</Badge>
              <Count>{ago(lastCheckedAt) ?? copy.lifecycleBoxNotChecked(locale)}</Count>
              <WebLink to={`https://github.com/${repo}`}>GitHub</WebLink>
            </Row>
          ))}
        </RowGroup>
      )}
    </div>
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
        <Row key={executionId} icon={<span className="text-xs font-semibold">{agentName(harness)[0]}</span>} title={[agentName(harness), stageRole[stage], round !== null && copy.epicsRoundLine(locale, { round, max: epic.maxReviews })].filter(Boolean).join(' · ')} detail={<span className="block truncate font-mono">{last?.text.trim() || copy.epicsWorking(locale)}</span>}>
          <Count>{copy.epicsSince(locale, { time: clockWords(startedAt, chosen, locale) })}</Count>
        </Row>
      ))}
    </RowGroup>
  );
}
