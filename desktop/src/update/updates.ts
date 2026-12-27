import type { DesktopUpdate } from '../../../web/src/platform/desktop-bridge.ts';
import type { Installer } from './install.ts';
import { isOurs, sha512Of } from './signature.ts';

export type Release = { version: string; date?: string; sha512: string; signature: string };
/** Where releases come from. */
export type Feed = {
  /** The newer release there is, if any. */
  check(): Promise<Release | undefined>;
  /** Gives the file of the one that was found. */
  download(percent: (percent: number) => void): Promise<string>;
};
type Parts = { feed: Feed; installer: Installer; /** The public half of the update key. */ key: string; changed: () => void; /** Ends this app and opens the new one. */ restart: () => void; log: (words: string) => void };

/** One update at a time, a step for each thing the person asks. Nothing that the update key did not sign is downloaded or installed. */
export function appUpdates({ feed, installer, key, changed, restart, log }: Parts) {
  let state: DesktopUpdate = { is: 'none' };
  let release: Release | undefined;
  let file: string | undefined;
  let isBusy = false;
  const set = (next: DesktopUpdate) => {
    state = next;
    changed();
  };
  const step = async (run: () => Promise<void>, failed: () => DesktopUpdate) => {
    if (isBusy) return;
    isBusy = true;
    try {
      await run();
    } catch (error) {
      log(error instanceof Error ? error.message : String(error));
      set(failed());
    } finally {
      isBusy = false;
    }
  };
  const lost = (): DesktopUpdate => {
    file = undefined;
    return { is: 'failed', version: release!.version };
  };
  const put = async () => {
    if (release === undefined || file === undefined) throw new Error('there is no update to install');
    if ((await sha512Of(file)) !== release.sha512) throw new Error('the downloaded file changed'); // anyone can write where it is
    return installer.install(file);
  };

  return {
    state: () => state,
    check: () => {
      if (state.is === 'ready') return Promise.resolve(); // it waits for a restart
      return step(async () => {
        release = undefined;
        const found = await feed.check();
        if (found !== undefined && isOurs(found, key) === false) throw new Error(`the release ${found.version} is not signed with the update key`);
        release = found;
        set(found ? { is: 'available', version: found.version, ...(found.date && { date: found.date }), checkedAt: Date.now() } : { is: 'none', checkedAt: Date.now() });
      }, () => ({ is: 'none', checkedAt: Date.now(), isUnchecked: true }));
    },
    download: () => {
      if (state.is !== 'available' && state.is !== 'failed') return Promise.resolve();
      return step(async () => {
        const { version } = release!;
        set({ is: 'downloading', version, percent: 0 });
        file = await feed.download((percent) => {
          const whole = Math.min(99, Math.floor(percent)); // it is still to be checked
          if (state.is === 'downloading' && whole > state.percent) set({ is: 'downloading', version, percent: whole });
        });
        set({ is: 'ready', version });
      }, lost);
    },
    install: () => {
      if (state.is !== 'ready') return Promise.resolve();
      const ready = state;
      return step(async () => {
        set({ is: 'installing', version: ready.version });
        if (await put()) restart();
        else set(ready);
      }, lost);
    },
    /** The app is quitting: one that was downloaded is the one that opens next, when nobody has to be asked. */
    atQuit: async () => {
      if (state.is === 'ready' && installer.isSilent) await put().catch((error: Error) => log(error.message));
    },
  };
}
export type AppUpdates = ReturnType<typeof appUpdates>;
