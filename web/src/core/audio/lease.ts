import type { AudioClient } from './client.ts';

/** Keeps the core, with the models it loaded, for some minutes after a use; 0 keeps it for ever. */
export function lease(client: AudioClient, minutes: () => number) {
  let release: (() => void) | undefined;
  let timer: ReturnType<typeof setTimeout> | undefined;
  let used = 0;
  const drop = () => {
    clearTimeout(timer);
    release?.();
    release = undefined;
  };
  /** Counts again from the last use: the minutes changed. */
  const arm = () => {
    clearTimeout(timer);
    if (release !== undefined && minutes() > 0) timer = setTimeout(drop, Math.max(0, used + minutes() * 60_000 - Date.now()));
  };
  return {
    drop,
    arm,
    renew: () => {
      release ??= client.hold();
      used = Date.now();
      arm();
    },
  };
}
