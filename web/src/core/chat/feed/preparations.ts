import type { SessionSummary, TranscriptEvent } from '../../../../../src/client/connection/protocol.ts';
import type { Of } from './rows.ts';

export type PreparationStep = Pick<Of<'step'>, 'step' | 'status' | 'action' | 'when' | 'detail' | 'code' | 'params' | 'at'>;
export type Preparation = { id: number; kind: 'start' | 'fork' | 'restore'; /** The message it goes under; the top with none. */ after?: string; steps: PreparationStep[]; live: boolean; ms?: number };

const forkNotices = new Set(['forked', 'forkedWithoutFiles', 'forkedByHandoff', 'forkLeftOut'].map((what) => `session.notice.${what}`));

/** The last state of each step; `ended` turns one that never finished into a failure. */
function stepsOf(run: Of<'step'>[], ended: boolean): PreparationStep[] {
  const steps = new Map<string, PreparationStep>();
  for (const event of run) steps.set([event.step, event.when, event.action].join(':'), ended && event.status === 'running' ? { ...event, status: 'failed' } : event);
  return [...steps.values()];
}
/** How long the last try took. */
function attemptMs(run: Of<'step'>[]): number | undefined {
  const attempt = run.slice(run.slice(0, -1).findLastIndex(({ status }) => status === 'failed') + 1);
  return attempt.length > 1 ? attempt.at(-1)!.at - attempt[0]!.at : undefined;
}

/** The preparations of a session: the first one, and each time that its worktree was brought back. `complete` says that the events begin at the first one, `restoring` that the one that runs is of a session that had worked. */
export function preparations(events: TranscriptEvent[], { preparation, complete, restoring = false }: { preparation: SessionSummary['preparation']; complete: boolean; restoring?: boolean }): Preparation[] {
  const runs: Of<'step'>[][] = [];
  let answered = false;
  let awaitsAnswer = false;
  for (const event of events) {
    if (event.kind === 'step') {
      if (answered || runs.length === 0) runs.push([]);
      answered = false;
      if (event.step === 'message') awaitsAnswer = event.status === 'running';
      runs.at(-1)!.push(event);
    } else if ((event.kind === 'assistant' && event.parentCallId === undefined) || (event.kind === 'turn_end' && (event.outcome === 'error' && awaitsAnswer) === false)) {
      answered = true;
      awaitsAnswer = false;
    }
  }
  const fork = events.some((event) => event.kind === 'notice' && forkNotices.has(event.code ?? ''));
  const users = events.filter((event) => event.kind === 'user');
  return runs.flatMap((run, at): Preparation[] => {
    const live = preparation !== null && at === runs.length - 1 && answered === false;
    const first = run[0]!;
    const base = { id: first.id, live, ms: attemptMs(run) };
    const cut = complete === false && live === false; // the first one held can be a restore whose start is older
    if (at > 0 || (live && restoring) || (cut && run.every(({ step }) => step === 'worktree' || step === 'action'))) {
      const after = rowId(users.findLast(({ id }) => id < first.id) ?? users.at(-1));
      return [{ ...base, kind: 'restore', after, steps: stepsOf(run, live === false) }];
    }
    if (cut) return [];
    return [{ ...base, kind: fork ? 'fork' : 'start', after: fork ? undefined : rowId(users[0]), steps: stepsOf(run, live === false) }];
  });
}
const rowId = (event: { id: number } | undefined) => (event === undefined ? undefined : `e${event.id}`);
