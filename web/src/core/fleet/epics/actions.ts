import type { EngineRequest } from '../../../connection/protocol.ts';
import { saver } from '../../base/saver.ts';
import { store } from '../../base/store.ts';
import type { Fleet } from '../fleet.ts';
import type { EpicKey, Snapshot } from './rows.ts';

type ResumeOptions = Omit<Extract<EngineRequest, { cmd: 'resumeEpic' }>, 'id' | 'cmd' | 'repo' | 'issue'>;
/** What a resume is saved under, apart from the rest: why it was refused means nothing once the epic is not stopped. */
const RESUME = 'resume ';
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
    can: (request: 'resumeEpic' | 'resumeFromStage' | 'resumeReviewerOptions' | 'recoverEpic' | 'dismissEpic') => fleet.state().answers.includes(request),
    /** Puts a stopped epic back in motion. */
    resume: async (epic: EpicKey, options: ResumeOptions = {}) => {
      const name = epicName(epic);
      if (name in state().resuming) return;
      set({ resuming: { ...state().resuming, [name]: undefined } });
      const isDone = await changes.save(RESUME + name, async () => {
        await fleet.ask('resumeEpic', { ...options, repo: epic.repo, issue: epic.issue });
        return true;
      });
      if (isDone) return set({ resuming: { ...state().resuming, [name]: Date.now() } });
      forget(name);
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
