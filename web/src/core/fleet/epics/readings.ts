import type { ExecEvent } from '../../../connection/protocol.ts';
import { Refused } from '../../../connection/service.ts';
import { resource } from '../../base/resource.ts';
import { oneAtATime, store } from '../../base/store.ts';
import type { Fleet } from '../fleet.ts';
import type { EpicKey } from './rows.ts';

const TAIL_LINES = 200;

/** What is read of one epic while it is on screen: its stages and rounds, its agents' sessions and the files they changed. */
export const epicReadings = (fleet: Fleet, epic: EpicKey) => ({
  detail: resource(fleet.follow, () => fleet.ask('epic', epic)),
  sessions: resource(fleet.follow, () => fleet.ask('sessions', epic)),
  files: resource(fleet.follow, () => fleet.ask('files', epic)),
});

/** What changed in one of its files: of an agent that still works, as it goes. */
export const fileChange = (fleet: Fleet, { repo, issue }: EpicKey, section: string, path: string) => resource(fleet.follow, () => fleet.ask('fileDiff', { repo, issue, section, path }));

export type OutputState = { events: ExecEvent[]; running: boolean; /** False when Fleet reads no events of this agent: `tail` has its last lines. */ structured: boolean; tail: string[]; loaded: boolean; refused?: Refused };

/** What the agent of one execution does, as it does it. It stops being read when the execution ended. */
export function executionOutput(fleet: Fleet, executionId: string) {
  const { state, set, subscribe } = store<OutputState>({ events: [], running: true, structured: true, tail: [], loaded: false });
  let next = 0;
  let unfollow: (() => void) | undefined;
  const stop = () => {
    unfollow?.();
    unfollow = undefined;
  };
  const read = oneAtATime(async () => {
    try {
      for (let more = true; more && unfollow !== undefined; ) {
        const reply = await fleet.ask('events', { executionId, after: next, limit: 200 });
        next = reply.next;
        more = reply.events.length > 0;
        set({ events: more ? [...state().events, ...reply.events] : state().events, running: reply.running, structured: reply.structured, loaded: true, refused: undefined });
      }
      if (state().structured === false) set({ tail: await fleet.ask('tail', { executionId, lines: TAIL_LINES }) });
      if (state().running === false) stop();
    } catch (error) {
      if (error instanceof Refused) set({ refused: error });
    }
  });
  return {
    state,
    subscribe,
    start: () => {
      if (unfollow !== undefined) return;
      unfollow = () => {}; // `read` runs inside `follow` and asks whether this is followed
      unfollow = fleet.follow(read);
    },
    stop,
  };
}
