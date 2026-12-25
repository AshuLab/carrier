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

/** Runs `read` one at a time: asked again while it runs, it runs once more at the end, so the last change is always read. */
export function oneAtATime(read: () => Promise<void>): () => void {
  let running = false;
  let again = false;
  return () => {
    again = true;
    if (running) return;
    running = true;
    void (async () => {
      while (again) {
        again = false;
        await read();
      }
      running = false;
    })();
  };
}
