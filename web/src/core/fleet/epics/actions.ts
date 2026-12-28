import type { EngineRequest } from '../../../../../src/client/connection/protocol.ts';
import { Refused } from '../../../../../src/client/connection/service.ts';
import { saver } from '../../../../../src/client/base/saver.ts';
import { store } from '../../../../../src/client/base/store.ts';
import type { Fleet } from '../fleet.ts';
import type { QuotaMove } from './quota.ts';
import type { EpicKey, Snapshot } from './rows.ts';

type Request = 'resumeEpic' | 'resumeFromStage' | 'resumeReviewerOptions' | 'resumeWithAnswer' | 'waitForQuota' | 'stopWhenFinished' | 'refreshEpic' | 'recoverEpic' | 'dismissEpic';
/** What a resume is saved under, apart from the rest: why it was refused means nothing once the epic is not stopped. */
export const RESUME = 'resume ';
export const epicName = ({ repo, issue }: EpicKey) => `${repo}#${issue}`;

/** What the person does with Fleet and its epics. `changes` says how each goes and why it was refused, by the epic's name (`resume ` before it for a resume) or, for all of them, `intake` and `check`. */
export function epicActions(fleet: Fleet) {
  const changes = saver(fleet.readAll);
  /** The epics on their way back, with when Fleet said that they had started. */
  const { state, set, subscribe } = store<{ resuming: Record<string, number | undefined> }>({ resuming: {} });
  let unwatch: (() => void) | undefined;

  const isStopped = (snapshot: Snapshot, name: string) => snapshot.epics.some((epic) => epic.status === 'needs_human' && epicName(epic) === name);
  /** One is back once the snapshot does not have it stopped, or has it stopped again after it started. */
  const settle = () => {
    const snapshot = fleet.snapshot.state().value;
    if (snapshot === undefined) return;
    const before = Object.entries(state().resuming);
    const still = before.filter(([name, startedAt]) => isStopped(snapshot, name) && (startedAt === undefined || snapshot.now <= startedAt));
    if (still.length < before.length) set({ resuming: Object.fromEntries(still) });
    for (const epic of Object.keys(changes.state().problems)) {
      if (epic.startsWith(RESUME) && isStopped(snapshot, epic.slice(RESUME.length)) === false) changes.clearProblem(epic);
    }
  };
  const forget = (name: string) => {
    const { [name]: _, ...resuming } = state().resuming;
    set({ resuming });
  };

  return {
    state,
    subscribe,
    changes,
    start: () => void (unwatch ??= fleet.snapshot.subscribe(settle)),
    stop: () => {
      unwatch?.();
      unwatch = undefined;
    },
    /** Whether this Fleet takes the request: it can be older than the page. */
    can: (request: Request) => fleet.state().answers.includes(request),
    /** Puts a stopped epic back in motion, on another account when it ran out of quota. */
    resume: async ({ repo, issue }: EpicKey, move: QuotaMove = {}) => {
      const epic = { repo, issue };
      const name = epicName(epic);
      if (name in state().resuming) return;
      set({ resuming: { ...state().resuming, [name]: undefined } });
      const isDone = await changes.save(RESUME + name, async () => {
        try {
          await fleet.ask('resumeEpic', { ...move, ...epic });
        } catch (error) {
          // an author that ran out after pushing moved the head, which is taken only at review: the reviewer then looks at what was pushed
          if (move.from !== 'fix' || !(error instanceof Refused) || error.code !== 'resume.pullRequestHeadChanged') throw error;
          await fleet.ask('resumeEpic', { ...move, ...epic, from: 'review' });
        }
        return true;
      });
      if (isDone) return set({ resuming: { ...state().resuming, [name]: Date.now() } });
      forget(name);
    },
    /** Lets one that ran out of quota go on by itself when it is back. */
    waitForQuota: ({ repo, issue }: EpicKey) => changes.save(RESUME + epicName({ repo, issue }), () => fleet.ask('waitForQuota', { repo, issue })),
    /** Fleet reads it again from GitHub, for who looks at it. */
    refresh: ({ repo, issue }: EpicKey) => {
      if (fleet.state().answers.includes('refreshEpic')) fleet.ask('refreshEpic', { repo, issue }).catch(() => {}); // it is read later all the same
    },
    /** Goes on with a running epic whose agent died. */
    recover: ({ repo, issue }: EpicKey) => changes.save(epicName({ repo, issue }), () => fleet.ask('recoverEpic', { repo, issue })),
    /** Takes one that is over out of the list, for good. */
    dismiss: ({ repo, issue }: EpicKey) => changes.save(epicName({ repo, issue }), () => fleet.ask('dismissEpic', { repo, issue })),
    /** Paused, Fleet goes on with what it has and takes nothing new. */
    setPaused: (paused: boolean) => changes.save('intake', () => fleet.ask(paused ? 'pause' : 'resume', {})),
    checkNow: () => changes.save('check', () => fleet.ask('checkNow', {})),
  };
}
export type EpicActions = ReturnType<typeof epicActions>;
