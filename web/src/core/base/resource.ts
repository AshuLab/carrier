import { Refused } from '../../../../src/client/connection/service.ts';
import { oneAtATime, store } from '../../../../src/client/base/store.ts';

/** Something a service answers whole. What was read stays when a later read is refused, and `refused` says why. */
export type ResourceState<Value> = { value?: Value; refused?: Refused };

/** Keeps the answer of `ask`, read again each time `follow` says so: a host's topic, the turns of Fleet. */
export function resource<Value>(follow: (read: () => void) => () => void, ask: () => Promise<Value>) {
  const { state, set, subscribe } = store<ResourceState<Value>>({});
  let unfollow: (() => void) | undefined;
  const refresh = oneAtATime(async () => {
    try {
      set({ value: await ask(), refused: undefined });
    } catch (error) {
      if (error instanceof Refused) set({ refused: error }); // without a connection the connection says it, and this reads again when it is back
    }
  });
  return {
    state,
    subscribe,
    refresh,
    start: () => void (unfollow ??= follow(refresh)),
    stop: () => {
      unfollow?.();
      unfollow = undefined;
    },
  };
}
export type Resource<Value> = ReturnType<typeof resource<Value>>;
