import { attempts } from '../attempts.ts';
import type { Run } from './run.ts';

/** Keeps Carrier running: one that ends by itself is started again, and `failed` hears of the one that cannot be. */
export function keepCarrier(start: () => Promise<Run>, failed: (error: Error) => void, mayTry = attempts()) {
  let run: Promise<Run> | undefined;
  let stopping = false;
  const begin = () => {
    const started = start();
    run = started;
    void started.then(async ({ ended }) => {
      await ended;
      if (stopping || run !== started) return;
      run = undefined;
      if (mayTry()) begin().catch(failed);
      else failed(new Error('Carrier keeps ending by itself.'));
    }, () => {
      if (run === started) run = undefined;
    });
    return started;
  };
  return {
    /** The one that runs, or a new one. */
    start: () => run ?? begin(),
    stop: async () => {
      stopping = true;
      await run?.then((one) => one.stop(), () => {});
    },
  };
}
