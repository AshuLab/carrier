import type { EngineReplies } from '../../../../../src/client/connection/protocol.ts';

// The epics of a snapshot as rows of a list, each with where it is. Rows say what happened, never words: those are the page's.

export type Snapshot = EngineReplies['snapshot'];
export type EpicKey = { repo: string; issue: number };
export type ActiveEpic = Snapshot['epics'][number];
export type DoneEpic = Snapshot['done'][number];
export type FinishedEpic = Snapshot['finished'][number];

/** Whether a stopped epic waits for an answer, or something broke. */
export type Attention = 'input' | 'error';
const broken = new Set<string | null>(['retries_exhausted', 'timeout', 'auth', 'workspace', 'pr_invalid', 'skill_missing', 'engine_error', 'reviewers_failed']);
export const attentionOf = ({ needsHumanKind }: Pick<ActiveEpic, 'needsHumanKind'>): Attention => (broken.has(needsHumanKind) ? 'error' : 'input');

/** Stopped on its quota with a time to go on by itself: nothing is asked of the person. */
export const isResting = ({ status, needsHumanKind, resumeAt }: ActiveEpic) => status === 'needs_human' && needsHumanKind === 'usage_limit' && resumeAt !== undefined;

export type EpicRow = EpicKey & { title?: string; /** Since when it is so. */ since?: number; /** An issue Fleet prepared and builds on its own, with no tickets. */ single: boolean } & (
    | { state: 'needsYou'; epic: ActiveEpic; attention: Attention }
    | { state: 'running'; epic: ActiveEpic }
    | { state: 'resting'; epic: ActiveEpic }
    | { state: 'waiting'; /** Its place in the queue, from 1. */ place: number }
    | { state: 'ready'; epic: DoneEpic }
    | { state: 'done' | 'cancelled'; epic: FinishedEpic }
  );
export type EpicState = EpicRow['state'];

/** An epic that has started and is not over. */
export const activeOf = (row: EpicRow): ActiveEpic | undefined => (row.state === 'needsYou' || row.state === 'running' || row.state === 'resting' ? row.epic : undefined);

/** Its pull request on GitHub; the list knows it once Fleet opened it, the detail (`pr`) before. */
export const pullRequestUrl = (repo: string, number: number) => `https://github.com/${repo}/pull/${number}`;

export const isSameEpic = (one: EpicKey, other: EpicKey) => one.repo === other.repo && one.issue === other.issue;

/** Every epic Fleet knows, in the order it gives them. */
export function epicRows({ epics, queue, done, finished }: Snapshot): EpicRow[] {
  const base = ({ repo, issue, title, single }: EpicKey & { title?: string | null; single?: true }, since: number | null | undefined) => ({ repo, issue, title: title || undefined, since: since ?? undefined, single: single === true });
  return [
    ...epics.map((epic): EpicRow => {
      const row = base(epic, epic.stageSince);
      if (isResting(epic)) return { ...row, since: epic.finishedAt ?? undefined, state: 'resting', epic };
      if (epic.status === 'needs_human') return { ...row, state: 'needsYou', epic, attention: attentionOf(epic) };
      return { ...row, state: 'running', epic };
    }),
    ...queue.map((epic, at): EpicRow => ({ ...base(epic, epic.queuedAt), state: 'waiting', place: at + 1 })),
    ...done.map((epic): EpicRow => ({ ...base(epic, epic.finishedAt), state: 'ready', epic })),
    ...finished.map((epic): EpicRow => ({ ...base(epic, epic.finishedAt), state: epic.status === 'merged' ? 'done' : 'cancelled', epic })),
  ];
}
