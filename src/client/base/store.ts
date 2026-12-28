/** A value a screen reads and hears about; each change is a new object, so what did not change can be told apart. */
export function store<State extends object>(first: State) {
  let state = first;
  const listeners = new Set<() => void>();
  return {
    state: () => state,
    set: (next: Partial<State>) => {
      state = { ...state, ...next };
      for (const tell of [...listeners]) tell();
    },
    subscribe: (listener: () => void) => {
      listeners.add(listener);
      return () => void listeners.delete(listener);
    },
  };
}

/** Runs `read` one at a time: asked again while it runs, it runs once more at the end, so the last change is always read. What it answers ends with a read that began after the call. */
export function oneAtATime(read: () => Promise<void>): () => Promise<void> {
  let running: Promise<void> | undefined;
  let next: Promise<void> | undefined;
  const begin = () => {
    running = read().finally(() => (running = undefined));
    return running;
  };
  return () => {
    if (next !== undefined) return next;
    if (running === undefined) return begin();
    next = running.then(() => {
      next = undefined;
      return begin();
    });
    return next;
  };
}
