import * as copy from '../../../core/copy/copy.generated.ts';
import { epicFigures, type EpicDetail } from '../../../core/fleet/epics/pipeline.ts';
import { pullRequestUrl, type EpicRow } from '../../../core/fleet/epics/rows.ts';
import type { EpicSession } from '../../../core/fleet/epics/sessions.ts';
import type { Preferences } from '../../../core/preferences/preferences.ts';
import { timeAgoWords, timeWords } from '../../../core/preferences/time.ts';
import { spanWords } from '../../span-words.ts';
import { agentName, queueLine } from '../home-words.ts';

const locale = navigator.language;
/** With no `value` it is not known, and a dash says so. */
export type DetailRow = { label: string; note?: string; value?: string; tone?: 'success' | 'warning' | 'destructive'; url?: string };
export type DetailGroup = { title: string; rows: DetailRow[] };
type Known = { row: EpicRow; detail?: EpicDetail; sessions?: EpicSession[]; now: number; chosen: Preferences };
type Figures = ReturnType<typeof epicFigures>;
const activeOf = (row: EpicRow) => (row.state === 'running' || row.state === 'needsYou' ? row.epic : undefined);

function timing({ row, now, chosen }: Known, { startedAt, ms }: Figures): DetailRow[] {
  const active = activeOf(row);
  const ago = (at: number) => timeAgoWords(at, now, chosen, locale);
  const stage = (): DetailRow => {
    const label = copy.epicsDetailsLabelStage(locale);
    if (active) {
      const name = copy.epicsDetailsStage(locale, { stage: active.stage ?? 'ship' });
      return { label, note: row.state === 'needsYou' ? copy.epicsDetailsNeedsYou(locale, { stage: name }) : name, value: spanWords(now - active.stageSince) };
    }
    if (row.state === 'waiting') return { label, note: queueLine(row.place, undefined), value: row.since === undefined ? undefined : spanWords(now - row.since) };
    return { label, note: row.state === 'cancelled' ? copy.epicsStateCancelled(locale) : copy.epicsDetailsFinished(locale), value: row.since === undefined ? undefined : ago(row.since) };
  };
  return [
    stage(),
    ...(active ? [{ label: copy.epicsDetailsLabelLastActivity(locale), note: row.state === 'needsYou' ? copy.epicsDetailsNoMovement(locale) : copy.epicsDetailsAgentOutput(locale), value: active.lastActivityAt === null ? copy.epicsDetailsNoActivity(locale) : ago(active.lastActivityAt) }] : []),
    { label: copy.epicsDetailsLabelStarted(locale), value: startedAt == null ? undefined : timeWords(startedAt, now, { ...chosen, 'display.timeStyle': 'clock' }, locale) },
    { label: copy.epicsDetailsLabelTotalTime(locale), value: ms === undefined ? undefined : spanWords(ms) },
  ];
}

const isShipping = (row: EpicRow) => row.state === 'waiting' || (activeOf(row) !== undefined && (activeOf(row)!.stage ?? 'ship') === 'ship');

function progress({ row }: Known, { slices, round, blockers }: Figures): DetailRow[] {
  const active = activeOf(row);
  const reviewRound = (): DetailRow => {
    const label = copy.epicsDetailsLabelReviewRound(locale);
    if (isShipping(row)) return { label, note: copy.epicsDetailsRoundAfterShip(locale) };
    if (active) {
      const isLimit = active.needsHumanKind === 'review_limit';
      return { label, note: isLimit ? copy.epicsDetailsRoundLimit(locale) : copy.epicsDetailsInProgress(locale), value: round === undefined ? undefined : copy.epicsDetailsOf(locale, { done: round, total: active.maxReviews }), tone: isLimit ? 'warning' : undefined };
    }
    const isCancelled = row.state === 'cancelled';
    return { label, note: isCancelled ? copy.epicsDetailsRoundCancelled(locale) : copy.epicsDetailsRoundApproved(locale), value: round === undefined ? undefined : String(round), tone: isCancelled ? undefined : 'success' };
  };
  return [
    { label: copy.epicsDetailsLabelSlices(locale), note: slices && (slices.done === slices.total ? copy.epicsSlicesAllMerged(locale) : copy.epicsDetailsLeft(locale, { count: slices.total - slices.done })), value: slices && copy.epicsDetailsOf(locale, slices) },
    reviewRound(),
    {
      label: copy.epicsDetailsLabelBlockers(locale), note: blockers === undefined ? undefined : blockers === 0 ? copy.epicsDetailsNoneOpen(locale) : copy.epicsDetailsBlockersOpen(locale, { count: blockers }),
      value: blockers === undefined ? undefined : blockers === 0 ? copy.epicsDetailsNone(locale) : String(blockers), tone: blockers === undefined ? undefined : blockers === 0 ? 'success' : 'destructive',
    },
  ];
}

/** The number of its pull request: the detail knows it first. */
export const pullRequestOf = (row: EpicRow, detail?: EpicDetail): number | undefined => detail?.pr?.number ?? (row.state === 'ready' || row.state === 'done' || row.state === 'cancelled' ? (row.epic.prNumber ?? undefined) : undefined);

function pullRequest({ row, detail }: Known, { branch }: Figures): DetailRow[] {
  const number = pullRequestOf(row, detail);
  const url = number === undefined ? undefined : pullRequestUrl(row.repo, number);
  const checks = detail?.pr?.checks;
  const said = checks ? [checks.passing > 0 && copy.epicsDetailsChecksPassing(locale, { count: checks.passing }), checks.failing > 0 && copy.epicsDetailsChecksFailing(locale, { count: checks.failing }), checks.pending > 0 && copy.epicsDetailsChecksPending(locale, { count: checks.pending })].filter(Boolean).join(' · ') : '';
  const label = copy.epicsDetailsLabelPullRequest(locale);
  return [
    number !== undefined ? { label, note: copy.epicsDetailsOpensOnGithub(locale), value: `#${number}`, url } : isShipping(row) ? { label, note: copy.epicsDetailsOpensWhenMerged(locale), value: copy.epicsDetailsNotYet(locale) } : { label },
    {
      label: copy.epicsDetailsLabelChecks(locale),
      ...(detail?.pr && { note: copy.epicsDetailsOnThePr(locale), value: said || copy.epicsDetailsNoChecks(locale), ...(checks && said && { tone: checks.failing > 0 ? 'destructive' : checks.pending > 0 ? 'warning' : 'success', url: `${url}/checks` } as const) }),
    },
    { label: copy.epicsDetailsLabelBranch(locale), value: branch, url: branch && `https://github.com/${row.repo}/tree/${branch.split('/').map(encodeURIComponent).join('/')}` },
  ];
}

function run({ row, detail, sessions = [] }: Known, { agent, lanes }: Figures): DetailRow[] {
  const repository = { label: copy.epicsDetailsLabelRepository(locale), value: row.repo, url: `https://github.com/${row.repo}` };
  if (activeOf(row)) return [{ label: copy.epicsDetailsLabelAgent(locale), note: agent?.model, value: agent && agentName(agent.harness) }, { label: copy.epicsDetailsLabelLanes(locale), value: detail && (lanes ? String(lanes) : copy.epicsDetailsNone(locale)) }, repository];
  if (row.state === 'waiting') return [repository];
  const who = [[copy.sessionRoleShip(locale), 'author'], [copy.sessionRoleReview(locale), 'reviewer']].flatMap(([label, role]): DetailRow[] => {
    const ran = sessions.findLast(({ session }) => session.role === role)?.session.agent;
    return ran ? [{ label: label!, note: ran.model, value: agentName(ran.harness) }] : [];
  });
  return [...who, repository];
}

/** What is known of an epic, in the groups the Mac app has. */
export function detailGroups(known: Known): DetailGroup[] {
  const figures = epicFigures(known.row, known.detail, known.now);
  return [
    { title: copy.epicsDetailsGroupTiming(locale), rows: timing(known, figures) }, { title: copy.epicsDetailsGroupProgress(locale), rows: progress(known, figures) },
    { title: copy.epicsDetailsLabelPullRequest(locale), rows: pullRequest(known, figures) }, { title: copy.epicsDetailsGroupRun(locale), rows: run(known, figures) },
  ];
}
