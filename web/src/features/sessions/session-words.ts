import type { Tone } from '@/components/Dot';
import type { Turning } from '@/components/WorkingRing';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import type { Preferences } from '../../../../src/client/preferences/preferences.generated.ts';
import { clockWords } from '../../core/preferences/time.ts';
import type { Losses } from '../../core/sessions/actions.ts';
import type { SessionGroup, SessionSort } from '../../core/sessions/groups.ts';
import type { SessionRow, SessionStatus } from '../../core/sessions/rows.ts';
import type { SnoozeOption } from '../../core/sessions/snooze.ts';
import { pendingWork } from '../../../../src/client/sessions/activity.ts';
import type { ListedSession } from '../../../../src/client/sessions/sessions.ts';

const locale = navigator.language;

export const titleOf = ({ title }: Pick<ListedSession, 'title'>) => title ?? copy.chatSessionUntitled(locale);

/** What was written in a session and not sent, in a line; undefined when there is nothing. */
export function draftWords({ draft }: Pick<ListedSession, 'draft'>): string | undefined {
  const words = draft?.text.split('\n').find((line) => line.trim() !== '');
  const count = draft?.files?.length ?? 0;
  return words?.trim() ?? (count > 0 ? copy.sessionDraftAttachments(locale, { count }) : undefined);
}

export const statusWords: Record<SessionStatus, string> = {
  needsYou: copy.sessionStatusNeedsYou(locale), working: copy.sessionStatusWorking(locale), unread: copy.sessionStatusUnread(locale), idle: copy.sessionStatusIdle(locale), asleep: copy.sessionStatusAsleep(locale),
};
const groupWords: Record<Exclude<SessionGroup['of'], 'project' | 'host'>, string> = {
  ...statusWords, pinned: copy.sessionGroupPinned(locale), scratch: copy.sessionScratch(locale), today: copy.sessionGroupToday(locale), yesterday: copy.sessionGroupYesterday(locale),
  lastWeek: copy.sessionGroupLast7Days(locale), lastMonth: copy.archiveGroupLast30Days(locale), older: copy.sessionGroupOlder(locale), tomorrow: copy.snoozedGroupTomorrow(locale), later: copy.snoozedGroupLater(locale), results: copy.sessionGroupResults(locale),
};
export const groupTitle = ({ of, title }: SessionGroup) => title ?? (of === 'project' || of === 'host' ? '' : groupWords[of]);
export const sortWords: Record<SessionSort, string> = { host: copy.sessionSortByHost(locale), workspace: copy.sessionSortByWorkspace(locale), age: copy.sessionSortByAge(locale), status: copy.sessionSortByState(locale) };
export const snoozeWords: Record<SnoozeOption, string> = {
  thisEvening: copy.snoozeThisEvening(locale), inOneHour: copy.snoozeInOneHour(locale), inThreeHours: copy.snoozeInThreeHours(locale), tomorrow: copy.snoozeTomorrow(locale), nextWeek: copy.snoozeNextWeek(locale),
};

/** When something put off comes back: the day by its name while it is near. */
export function comesBackWords(at: number, now: number, chosen: Preferences): string {
  const time = clockWords(at, chosen, locale);
  const days = Math.round((new Date(at).setHours(0, 0, 0, 0) - new Date(now).setHours(0, 0, 0, 0)) / 86_400_000);
  if (days < 1) return copy.snoozeToday(locale, { time });
  if (days === 1) return copy.snoozeTomorrowAt(locale, { time });
  return `${new Intl.DateTimeFormat(locale, days < 7 ? { weekday: 'short' } : { month: 'short', day: 'numeric' }).format(at)} ${time}`;
}

/** When an offer brings it back, short enough to stand beside its name. */
export function offerTime(until: number, now: number, chosen: Preferences): string {
  const time = clockWords(until, chosen, locale);
  return until - now < 36 * 3_600_000 ? time : `${new Intl.DateTimeFormat(locale, { weekday: 'short' }).format(until)} ${time}`;
}

/** What it does now, in a line. */
export function stateWords(session: ListedSession, status: SessionStatus): string {
  const pending = pendingWork(session);
  if (pending === 'waiting') return copy.sessionWaitingForYou(locale);
  if (pending === 'working') return copy.sessionWorking(locale);
  if (pending === 'background') return copy.chatPeekWaitingBackground(locale);
  return status === 'unread' ? copy.sessionDone(locale) : statusWords[status];
}

/** What its agent does while nobody is asked: its turn, or what it started and waits for. */
export function turningOf({ session, status }: SessionRow): Turning | undefined {
  if (status !== 'working') return undefined;
  return pendingWork(session) === 'background' ? 'background' : 'working';
}

const looks = { working: 'font-medium text-violet-700 dark:text-violet-300', background: 'font-medium text-sky-700 dark:text-sky-300' };
/** The color of those words; none for what is at rest. */
export function stateLook(row: SessionRow): string | undefined {
  if (row.status === 'needsYou') return 'font-medium text-amber-700 dark:text-amber-400';
  if (row.status === 'unread') return 'font-medium text-green-700 dark:text-green-400';
  const turning = turningOf(row);
  return turning && turning !== 'finished' ? looks[turning] : undefined;
}

export type PullRequest = NonNullable<ListedSession['pr']>;
/** A pull request in a few words: its state, or how the checks of an open one go. */
export function pullRequestLook({ number: count, state, checks }: PullRequest): { tone: Tone; words: string; spoken: string } {
  const number = String(count);
  const spoken = copy.sessionPrSpoken(locale, { state, number });
  if (state !== 'open') {
    const said = { merged: copy.sessionPrMerged, closed: copy.sessionPrClosed, draft: copy.sessionPrDraft }[state];
    return { tone: state === 'merged' ? 'merged' : 'quiet', words: said(locale, { number }), spoken };
  }
  if (checks === null) return { tone: 'good', words: `#${number}`, spoken };
  const said = { passing: [copy.sessionPrPassing, copy.sessionPrChecksPassing], failing: [copy.sessionPrFailing, copy.sessionPrChecksFailing], pending: [copy.sessionPrPending, copy.sessionPrChecksPending] } as const;
  const [words, how] = said[checks];
  return { tone: checks === 'failing' ? 'bad' : 'good', words: words(locale, { number }), spoken: `${spoken}, ${how(locale)}` };
}

/** Where it works: its worktree's branch, or the project's own folder. */
export const placeWords = ({ session: { scratch, workspace } }: SessionRow) =>
  scratch ? copy.sessionScratchFolder(locale) : workspace.kind === 'worktree' ? workspace.branch : copy.sessionBaseFolder(locale);

/** Why it cannot be put away now. */
export function blockWords(session: ListedSession, put: 'archive' | 'snooze'): string | undefined {
  const pending = pendingWork(session);
  if (pending === undefined) return undefined;
  const count = session.background.filter(({ agentWork }) => agentWork).length;
  if (pending === 'background') return put === 'archive' ? copy.archiveBlockBackground(locale, { count }) : copy.snoozeBlockBackground(locale, { count });
  const words = { archive: { working: copy.archiveBlockWorking, waiting: copy.archiveBlockWaiting }, snooze: { working: copy.snoozeBlockWorking, waiting: copy.snoozeBlockWaiting } };
  return words[put][pending](locale);
}

const lostWords = ({ files, commits }: Pick<Losses, 'files' | 'commits'>) =>
  files > 0 && commits > 0 ? copy.archiveLostBoth(locale, { files, commits }) : files > 0 ? copy.archiveLostFiles(locale, { count: files }) : copy.archiveLostCommits(locale, { count: commits });
export const processNames = (losses: Losses) => losses.processes.map(({ description }) => description);

/** What deleting one session loses. */
export function deleteWords(losses: Losses): string {
  const what = losses.losing > 0 ? copy.archiveDeleteMessageLosing(locale, { lost: lostWords(losses) }) : losses.worktrees > 0 ? copy.archiveDeleteMessageWorktree(locale) : copy.archiveDeleteMessage(locale);
  return [...(losses.processes.length > 0 ? [copy.archiveStopsMessage(locale, { names: processNames(losses).join(', ') })] : []), what].join('\n');
}

/** What deleting every archived one loses, on all the hosts. */
export function clearWords(all: Losses[]): string {
  const sum = (of: 'losing' | 'files' | 'commits' | 'worktrees') => all.reduce((total, one) => total + one[of], 0);
  const [losing, worktrees] = [sum('losing'), sum('worktrees')];
  const lost = lostWords({ files: sum('files'), commits: sum('commits') });
  const names = all.flatMap(processNames);
  const what = losing > 0 ? copy.archiveClearMessageLosing(locale, { count: losing, lost }) : worktrees > 0 ? copy.archiveClearMessageWorktrees(locale, { count: worktrees }) : copy.archiveClearMessage(locale);
  return [...(names.length > 0 ? [copy.archiveStopsMessage(locale, { names: names.join(', ') })] : []), what].join('\n');
}
