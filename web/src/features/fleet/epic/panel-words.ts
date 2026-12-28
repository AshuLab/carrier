import * as copy from '../../../../../src/client/copy/copy.generated.ts';
import type { EpicDetail } from '../../../core/fleet/epics/history.ts';
import { activeOf, pullRequestUrl, type EpicRow } from '../../../core/fleet/epics/rows.ts';
import { agoWords, type Times } from '../time-words.ts';

// How the pull request of an epic, the comments left on it and its slices are on GitHub now. The same as `apple/Sources/CarrierCore/Epics/EpicPanel.swift`.

const locale = navigator.language;
export type PanelRow = { mark?: 'good' | 'bad' | 'running' | 'waiting'; title: string; detail?: string; value?: string; /** The whole row opens it. */ url?: string };
export type EpicPanel = {
  /** Undefined while it is not known. */
  state?: string;
  pullRequest: PanelRow[];
  /** Instead of the rows of a pull request that is not open yet or was not read. */
  line?: string;
  comments: PanelRow[];
  /** It has more comments than Fleet reads. */
  isPartial: boolean;
  slices?: { done: number; total: number; /** The ones under way. */ rows: PanelRow[] };
  readAt?: string;
};
type Pull = NonNullable<EpicDetail['pr']>;

export function pullRequestOf(row: EpicRow, detail?: EpicDetail): { number: number; url: string } | undefined {
  const number = detail?.pr?.number ?? (row.state === 'ready' || row.state === 'done' || row.state === 'cancelled' ? row.epic.prNumber : undefined);
  const listed = activeOf(row)?.prUrl ?? undefined;
  if (number != null) return { number, url: detail?.pr?.url ?? listed ?? pullRequestUrl(row.repo, number) };
  const last = Number(listed?.split('/').at(-1));
  return listed !== undefined && last > 0 ? { number: last, url: listed } : undefined;
}

function checksRow({ checks, failing = [] }: Pull, url: string | undefined, isLive: boolean): PanelRow {
  if (checks === null || checks.passing + checks.failing + checks.pending === 0) return { mark: 'waiting', title: copy.epicsPanelChecksNone(locale) };
  const link = url && `${url}/checks`;
  if (checks.failing > 0) {
    const names = failing.slice(0, 2).join(', ');
    const detail = failing.length > 2 ? copy.epicsPanelMoreNames(locale, { names, count: failing.length - 2 }) : names;
    return { mark: 'bad', title: copy.epicsPanelChecksFail(locale, { count: checks.failing }), detail: detail || undefined, url: link };
  }
  if (checks.pending > 0) return { mark: isLive ? 'running' : 'waiting', title: copy.epicsPanelChecksRun(locale, { count: checks.pending }), url: link };
  return { mark: 'good', title: copy.epicsPanelChecksPass(locale, { count: checks.passing }), url: link };
}
const conflicts: Record<string, PanelRow> = { DIRTY: { mark: 'bad', title: copy.epicsPanelConflicts(locale) }, UNKNOWN: { mark: 'waiting', title: copy.epicsPanelConflictsUnknown(locale) } };

/** The words of a comment with no Markdown marks around them. */
const plain = (markdown: string) => markdown.replace(/^\s{0,3}(#{1,6}\s+|[-*+]\s+|\d+[.)]\s+|>\s?)/, '').replace(/!?\[([^\]]*)\]\([^)]*\)/g, '$1').replace(/(\*\*|__|`|~~)(.+?)\1/g, '$2').replace(/(^|\W)[*_](\S.*?)[*_](?=\W|$)/g, '$1$2');

function slicesOf(row: EpicRow, detail: EpicDetail | undefined, isWorking: boolean): EpicPanel['slices'] {
  const known = (detail?.slices ?? []).filter(({ state }) => state !== 'skipped').toSorted((one, other) => one.number - other.number);
  const counted = known.length > 0 ? { done: known.filter(({ state }) => state === 'closed').length, total: known.length } : activeOf(row)?.slices;
  if (!counted || counted.total === 0) return undefined;
  const isOver = row.state === 'done' || row.state === 'cancelled';
  const rows = isOver ? [] : known.filter(({ state }) => state === 'in_progress').map(({ number, title, activity, prNumber }): PanelRow => ({
    mark: isWorking ? 'running' : 'waiting', title, detail: isWorking ? `#${number} · ${activity ?? copy.epicsWorking(locale)}` : `#${number}`, url: `https://github.com/${row.repo}/${prNumber === null ? `issues/${number}` : `pull/${prNumber}`}`,
  }));
  return { ...counted, rows };
}

export function epicPanel(row: EpicRow, detail: EpicDetail | undefined, times: Times, isOff = false): EpicPanel {
  const isEnded = row.state === 'done' || row.state === 'cancelled';
  const slices = slicesOf(row, detail, row.state === 'running' && isOff === false);
  const pull = detail?.pr ?? undefined;
  const url = pullRequestOf(row, detail)?.url;
  const comments = (detail?.threads ?? []).filter(({ resolved }) => resolved === false).map(({ path, line, author, bot, firstLine, url: link }): PanelRow => {
    const place = line == null ? path : `${path}:${line}`;
    const name = author ?? copy.epicsThreadUnknown(locale);
    const who = bot ? copy.epicsThreadBot(locale, { name }) : name;
    return firstLine === '' ? { mark: 'waiting', title: place, detail: who, url: link ?? undefined } : { mark: 'waiting', title: plain(firstLine), detail: `${place} · ${who}`, url: link ?? undefined };
  });
  const readAt = pull ? pull.readAt : Math.max(0, ...(detail?.slices ?? []).map((slice) => slice.readAt)) || undefined;
  const panel = { comments, isPartial: detail?.threadsTruncated === true, slices, readAt: readAt === undefined ? undefined : copy.epicsPanelRead(locale, { when: agoWords(readAt, times) }) };
  if (pull === undefined) {
    if (url !== undefined) return { ...panel, pullRequest: [], line: copy.epicsPanelPrUnread(locale) };
    const line = isEnded || row.state === 'ready' ? copy.epicsPanelPrNone(locale) : slices ? copy.epicsPanelPrAfterSlices(locale, { count: slices.total }) : copy.epicsPanelPrAfterBuild(locale);
    return { ...panel, state: copy.epicsPanelPrState(locale, { state: 'none' }), pullRequest: [], line };
  }
  const state = pull.state === 'merged' || pull.state === 'closed' ? pull.state : row.state === 'done' ? 'merged' : pull.draft ? 'draft' : 'open';
  const rows = [checksRow(pull, url, isOff === false && isEnded === false)];
  // GitHub says nothing of the conflicts of one that is not open
  if (state === 'open' || state === 'draft') rows.push(conflicts[pull.mergeState.toUpperCase()] ?? { mark: 'good', title: copy.epicsPanelNoConflicts(locale) });
  if (pull.files !== undefined) rows.push({ title: copy.epicsPanelFiles(locale), value: String(pull.files), url: url && `${url}/files` });
  return { ...panel, state: copy.epicsPanelPrState(locale, { state }), pullRequest: rows };
}
