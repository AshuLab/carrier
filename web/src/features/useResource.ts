import { useEffect, useSyncExternalStore } from 'react';
type Shown<State> = { state(): State; subscribe(listener: () => void): () => void; start(): void; stop(): void };

/** What a store holds, read while this is on screen. The store must be the same one at each render (`useMemo`). */
export function useResource<State>(reading: Shown<State>) {
  useEffect(() => {
    reading.start();
    return reading.stop;
  }, [reading]);
  return useSyncExternalStore(reading.subscribe, reading.state);
}
