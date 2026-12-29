import { store } from './store.ts';

/** What Fleet did with a file that was saved: it reads it now, will read it when it starts, or goes on with what it had, and why. */
export type FleetAnswer = { engine: 'applied' | 'notRunning' } | { engine: 'refused'; reason: { code?: string; params: Record<string, string | number>; error: string } };

/** The two shapes the host says it in, as one; undefined for a change that is not Fleet's. */
export function fleetAnswer(reply: unknown): FleetAnswer | undefined {
  const { engine, reason, engineReason } = (reply ?? {}) as { engine?: FleetAnswer['engine']; reason?: object; engineReason?: object };
  if (engine === undefined) return undefined;
  return (engine === 'refused' ? { engine, reason: reason ?? engineReason } : { engine }) as FleetAnswer;
}

export type SavingState = {
  /** The changes on their way, by the key the screen gave each: a field, a row. */
  saving: string[];
  /** Why the last change of each key was not saved. */
  problems: Record<string, Error>;
  /** What Fleet did with the last change that was its own. */
  fleet?: FleetAnswer;
};

/** The changes a screen asks the host for, each under a key, so that the row that made it shows how it goes. The host checks every value and writes nothing it refuses. */
export function saver(saved: () => void = () => {}) {
  const { state, set, subscribe } = store<SavingState>({ saving: [], problems: {} });
  return {
    state,
    subscribe,
    /** What the host answered; undefined when it did not save it, or while the same key is being saved. */
    save: async <Reply>(key: string, ask: () => Promise<Reply>): Promise<Reply | undefined> => {
      if (state().saving.includes(key)) return undefined;
      const { [key]: _, ...problems } = state().problems;
      set({ saving: [...state().saving, key], problems });
      try {
        const reply = await ask();
        const fleet = fleetAnswer(reply);
        if (fleet !== undefined) set({ fleet });
        return reply;
      } catch (error) {
        set({ problems: { ...state().problems, [key]: error as Error } });
        return undefined;
      } finally {
        set({ saving: state().saving.filter((other) => other !== key) });
        saved(); // after a problem too: it can be that what is on screen is old
      }
    },
    clearProblem: (key: string) => {
      const { [key]: _, ...problems } = state().problems;
      set({ problems });
    },
  };
}
export type Saver = ReturnType<typeof saver>;
